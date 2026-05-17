import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../invoices/invoices_api.dart';
import '../print/print_models.dart';
import '../print/print_renderer.dart';
import '../shop_settings/shop_settings_api.dart';

/// One-stop helper for everything you can do with a saved invoice on
/// Windows + Android: render → preview / save / share / print / WhatsApp.
///
/// Used by both the New Bill success dialog and the Print Preview screen.
class BillActions {
  final Ref _ref;
  BillActions(this._ref);

  /// Resolves the shop bundle + the raw invoice JSON, then renders a PDF
  /// with the shop's saved size + template. Cached per-call (cheap to
  /// re-call — Flutter PDF rendering is fast).
  Future<_RenderedInvoice> _build(String invoiceId) async {
    final shopBundle = await _ref.read(myShopProvider.future);
    final raw = await _ref.read(invoicesApiProvider).getRaw(invoiceId);
    final data = InvoicePrintData.fromApi(
      shopJson: shopBundle.shop.toJson(),
      invoiceJson: raw,
    );
    final size = PrintSize.fromWire(shopBundle.shop.printSize);
    final template = PrintTemplate.fromWire(shopBundle.shop.printTemplate);
    final bytes = Uint8List.fromList(
      await renderInvoicePdf(data: data, size: size, template: template),
    );
    final invNo = (raw['invoiceNo'] as String?) ?? invoiceId;
    final customerPhone = (raw['customer']?['phone'] as String?) ??
        (raw['customerPhoneCache'] as String?);
    final customerName = (raw['customer']?['name'] as String?) ??
        (raw['customerNameCache'] as String?) ??
        '';
    // Resolve which Windows printer name (if any) the desktop client
    // should target — thermal sizes prefer the thermal printer.
    final isThermal =
        size == PrintSize.thermal58 || size == PrintSize.thermal80;
    final preferredPrinter = isThermal
        ? (shopBundle.shop.thermalPrinterName ??
            shopBundle.shop.defaultPrinterName)
        : shopBundle.shop.defaultPrinterName;
    return _RenderedInvoice(
      bytes: bytes,
      invoiceNo: invNo,
      customerPhone: customerPhone,
      customerName: customerName,
      shopName: shopBundle.shop.name,
      preferredPrinterName: preferredPrinter,
      pageFormat: size.toPageFormat(),
    );
  }

  /// Sends the invoice straight to the saved Windows printer when one
  /// matches the active paper size, skipping the OS chooser. Falls back
  /// to the standard layoutPdf dialog if no printer is saved or if the
  /// saved one isn't currently online.
  Future<void> print(BuildContext context, String invoiceId) async {
    try {
      final r = await _build(invoiceId);
      // Try to bind to the saved printer — only when it's currently
      // online + reachable.
      Printer? target;
      if (r.preferredPrinterName != null &&
          r.preferredPrinterName!.isNotEmpty) {
        try {
          final list = await Printing.listPrinters();
          for (final p in list) {
            if (p.name == r.preferredPrinterName) {
              target = p;
              break;
            }
          }
        } catch (_) {}
      }
      if (target != null) {
        await Printing.directPrintPdf(
          printer: target,
          onLayout: (_) async => r.bytes,
          name: 'Invoice ${r.invoiceNo}',
          format: r.pageFormat,
        );
      } else {
        // Fall back to the OS print chooser.
        await Printing.layoutPdf(
          onLayout: (_) async => r.bytes,
          name: 'Invoice ${r.invoiceNo}',
          format: r.pageFormat,
        );
      }
    } catch (e) {
      if (context.mounted) _err(context, 'Could not print: $e');
    }
  }

  /// Lets the user pick a folder / filename, then writes the PDF there.
  /// Returns the saved path, or null if the user cancelled.
  Future<String?> savePdf(BuildContext context, String invoiceId) async {
    try {
      final r = await _build(invoiceId);
      final filename = 'Invoice-${_safe(r.invoiceNo)}.pdf';
      String? path;
      if (Platform.isAndroid || Platform.isIOS) {
        // Mobile: file_picker writes to a system-chosen folder.
        path = await FilePicker.saveFile(
          dialogTitle: 'Save invoice',
          fileName: filename,
          bytes: r.bytes,
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        );
      } else {
        // Desktop: prompt for a destination, then write the file.
        path = await FilePicker.saveFile(
          dialogTitle: 'Save invoice',
          fileName: filename,
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        );
        if (path != null) {
          // file_picker on desktop returns the chosen path but doesn't
          // actually write — we do it ourselves.
          if (!path.toLowerCase().endsWith('.pdf')) {
            path = '$path.pdf';
          }
          await File(path).writeAsBytes(r.bytes, flush: true);
        }
      }
      if (path != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Saved $filename'),
          behavior: SnackBarBehavior.floating,
          action: (Platform.isWindows || Platform.isMacOS || Platform.isLinux)
              ? SnackBarAction(
                  label: 'Open folder',
                  onPressed: () => _openInExplorer(path!),
                )
              : null,
        ));
      }
      return path;
    } catch (e) {
      if (context.mounted) _err(context, 'Could not save PDF: $e');
      return null;
    }
  }

  /// Brings up the system share sheet with the PDF attached. On Windows
  /// this surfaces the native "Share" charm (WhatsApp Desktop / Outlook /
  /// Mail). On Android it's the standard share menu (WhatsApp / Gmail /
  /// Drive / etc.).
  Future<void> share(
    BuildContext context,
    String invoiceId, {
    String? subject,
    String? body,
  }) async {
    try {
      final r = await _build(invoiceId);
      await Printing.sharePdf(
        bytes: r.bytes,
        filename: 'Invoice-${_safe(r.invoiceNo)}.pdf',
        subject: subject ?? 'Invoice ${r.invoiceNo} from ${r.shopName}',
        body: body ??
            'Hi${r.customerName.isNotEmpty ? " ${r.customerName}" : ""}, '
                'here\'s your invoice from ${r.shopName}. Thank you!',
      );
    } catch (e) {
      if (context.mounted) _err(context, 'Could not open share: $e');
    }
  }

  /// WhatsApp deep-link: opens chat with the customer's phone pre-filled
  /// + a friendly message. WhatsApp can't accept a file via URL, so we
  /// also save the PDF to disk and tell the user to attach it. On
  /// Android the OS share sheet typically does the attaching for us, so
  /// callers who already have a phone number can prefer this path for a
  /// nicer customer-facing experience.
  Future<void> shareToWhatsApp(
    BuildContext context,
    String invoiceId,
  ) async {
    try {
      final r = await _build(invoiceId);
      final phone = (r.customerPhone ?? '').replaceAll(RegExp(r'\D'), '');
      if (phone.isEmpty) {
        // No phone — fall back to system share.
        if (!context.mounted) return;
        return share(context, invoiceId);
      }
      // Save PDF to a temp location so the user can attach it from
      // WhatsApp's paperclip menu.
      final tmp = await _writeTempPdf(r);
      final msg = Uri.encodeComponent(
        'Hi${r.customerName.isNotEmpty ? " ${r.customerName}" : ""}, '
        'here\'s your invoice ${r.invoiceNo} from ${r.shopName}. Thank you!',
      );
      // wa.me works on both desktop (opens WhatsApp Web/Desktop) and
      // mobile (opens the WhatsApp app directly).
      final waUrl = Uri.parse('https://wa.me/$phone?text=$msg');
      final ok = await launchUrl(waUrl, mode: LaunchMode.externalApplication);
      if (!context.mounted) return;
      if (!ok) {
        _err(context, 'Could not open WhatsApp. Try the system share instead.');
        return;
      }
      {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 6),
          content: Text(
              'WhatsApp opened. Attach the saved PDF: ${tmp.path}'),
          action: SnackBarAction(
            label: 'Show file',
            onPressed: () => _openInExplorer(tmp.path),
          ),
          behavior: SnackBarBehavior.floating,
        ));
      }
    } on DioException catch (e) {
      if (context.mounted) _err(context, 'Could not load invoice: $e');
    } catch (e) {
      if (context.mounted) _err(context, 'WhatsApp share failed: $e');
    }
  }

  Future<File> _writeTempPdf(_RenderedInvoice r) async {
    final dir = Directory.systemTemp;
    final f = File('${dir.path}${Platform.pathSeparator}'
        'Invoice-${_safe(r.invoiceNo)}.pdf');
    await f.writeAsBytes(r.bytes, flush: true);
    return f;
  }

  Future<void> _openInExplorer(String path) async {
    try {
      if (Platform.isWindows) {
        await Process.start('explorer.exe', ['/select,', path]);
      } else if (Platform.isMacOS) {
        await Process.start('open', ['-R', path]);
      } else if (Platform.isLinux) {
        await Process.start('xdg-open', [File(path).parent.path]);
      }
    } catch (_) {/* best-effort */}
  }

  void _err(BuildContext c, String msg) {
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: Theme.of(c).colorScheme.error,
      behavior: SnackBarBehavior.floating,
    ));
  }

  String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
}

class _RenderedInvoice {
  final Uint8List bytes;
  final String invoiceNo;
  final String? customerPhone;
  final String customerName;
  final String shopName;
  final String? preferredPrinterName;
  final PdfPageFormat pageFormat;
  const _RenderedInvoice({
    required this.bytes,
    required this.invoiceNo,
    required this.customerPhone,
    required this.customerName,
    required this.shopName,
    required this.preferredPrinterName,
    required this.pageFormat,
  });
}

final billActionsProvider =
    Provider<BillActions>((ref) => BillActions(ref));
