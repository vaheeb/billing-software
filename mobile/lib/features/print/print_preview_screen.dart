import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../app/theme.dart';
import 'print_models.dart';
import 'print_renderer.dart';

/// Live PDF preview with size + template pickers.
///
/// Used from two places:
///   1. Settings → Print Setup → "Preview & test" button (sample data,
///      "Save as default" button persists choice on Shop).
///   2. Invoices → detail → "Print" button (real invoice data,
///      pre-filled with the shop's saved size + template).
///
/// `onSaveDefaults` is the hook the Settings screen passes in to write the
/// chosen size + template back to PATCH /my-shop. Pass null when invoked
/// from invoice detail (then no "Save as default" button is shown).
class PrintPreviewScreen extends ConsumerStatefulWidget {
  final InvoicePrintData data;
  final PrintSize initialSize;
  final PrintTemplate initialTemplate;
  final Future<void> Function(PrintSize, PrintTemplate)? onSaveDefaults;
  final String title;

  const PrintPreviewScreen({
    super.key,
    required this.data,
    required this.initialSize,
    required this.initialTemplate,
    this.onSaveDefaults,
    this.title = 'Print preview',
  });

  @override
  ConsumerState<PrintPreviewScreen> createState() =>
      _PrintPreviewScreenState();
}

class _PrintPreviewScreenState extends ConsumerState<PrintPreviewScreen> {
  late PrintSize _size = widget.initialSize;
  late PrintTemplate _template = widget.initialTemplate;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.bg,
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (widget.onSaveDefaults != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: _saving ? null : _saveDefaults,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(_saving ? 'Saving…' : 'Save as default'),
              ),
            ),
          IconButton(
            tooltip: 'Save PDF to disk',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            color: const Color(0xFFEF4444),
            onPressed: _saveAsPdf,
          ),
          IconButton(
            tooltip: 'Share to WhatsApp / email / others',
            icon: const Icon(Icons.ios_share),
            color: VybixColors.primary,
            onPressed: _share,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8, left: 4),
            child: FilledButton.icon(
              onPressed: _print,
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('Print'),
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          // ── Sidebar with size + template pickers ──
          SizedBox(
            width: 320,
            child: Container(
              color: palette.surface,
              padding: const EdgeInsets.all(16),
              child: ListView(
                children: [
                  Text('Paper size',
                      style: TextStyle(
                          fontSize: 13,
                          color: palette.muted,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  for (final s in PrintSize.values)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(() => _size = s),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 6),
                        child: Row(
                          children: [
                            Icon(
                              _size == s
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              size: 18,
                              color: _size == s
                                  ? VybixColors.primary
                                  : palette.muted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(s.label,
                                      style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600)),
                                  Text(s.shortLabel,
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: palette.muted)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const Divider(height: 24),
                  Text('Template',
                      style: TextStyle(
                          fontSize: 13,
                          color: palette.muted,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  for (final t in PrintTemplate.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _template = t),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: _template == t
                                  ? VybixColors.primary
                                  : palette.border,
                              width: _template == t ? 1.6 : 0.7,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            color: _template == t
                                ? VybixColors.primary
                                    .withValues(alpha: 0.08)
                                : null,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                _template == t
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                size: 18,
                                color: _template == t
                                    ? VybixColors.primary
                                    : palette.muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(t.label,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        )),
                                    const SizedBox(height: 2),
                                    Text(t.description,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: palette.muted,
                                        )),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          // ── Live PDF preview ──
          Expanded(
            child: Container(
              color: palette.bg,
              child: PdfPreview(
                key: ValueKey('${_size.wire}-${_template.wire}'),
                build: (format) => renderInvoicePdf(
                  data: widget.data,
                  size: _size,
                  template: _template,
                ).then((bytes) => Uint8List.fromList(bytes)),
                allowPrinting: false,
                allowSharing: false,
                canChangePageFormat: false,
                canChangeOrientation: false,
                useActions: false,
                pdfFileName: 'Invoice ${widget.data.invoice.invoiceNo}.pdf',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<Uint8List> _bytes() async => Uint8List.fromList(
        await renderInvoicePdf(
          data: widget.data,
          size: _size,
          template: _template,
        ),
      );

  Future<void> _print() async {
    final bytes = await _bytes();
    // If the shop saved a printer that matches this paper size, send the
    // bill straight there with no chooser dialog.
    Printer? target;
    final savedDefault = widget.data.shop.defaultPrinterName;
    final savedThermal = widget.data.shop.thermalPrinterName;
    final isThermal =
        _size == PrintSize.thermal58 || _size == PrintSize.thermal80;
    final savedName = isThermal
        ? (savedThermal ?? savedDefault)
        : savedDefault;
    if (savedName != null && savedName.isNotEmpty) {
      try {
        final list = await Printing.listPrinters();
        for (final p in list) {
          if (p.name == savedName) {
            target = p;
            break;
          }
        }
      } catch (_) {}
    }
    if (target != null) {
      await Printing.directPrintPdf(
        printer: target,
        onLayout: (_) async => bytes,
        name: 'Invoice ${widget.data.invoice.invoiceNo}',
        format: _size.toPageFormat(),
      );
    } else {
      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'Invoice ${widget.data.invoice.invoiceNo}',
        format: _size.toPageFormat(),
      );
    }
  }

  /// Lets the user pick a destination and writes the rendered PDF there.
  Future<void> _saveAsPdf() async {
    try {
      final bytes = await _bytes();
      final filename =
          'Invoice-${_safe(widget.data.invoice.invoiceNo)}.pdf';
      String? path;
      if (Platform.isAndroid || Platform.isIOS) {
        path = await FilePicker.saveFile(
          dialogTitle: 'Save invoice',
          fileName: filename,
          bytes: bytes,
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        );
      } else {
        path = await FilePicker.saveFile(
          dialogTitle: 'Save invoice',
          fileName: filename,
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        );
        if (path != null) {
          if (!path.toLowerCase().endsWith('.pdf')) path = '$path.pdf';
          await File(path).writeAsBytes(bytes, flush: true);
        }
      }
      if (path != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Saved $filename'),
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Could not save PDF: $e'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    }
  }

  /// Brings up the native share sheet (Windows charm / Android share menu)
  /// with the PDF attached so the user can fire it off to WhatsApp,
  /// Outlook, Mail, Drive, etc.
  Future<void> _share() async {
    try {
      final bytes = await _bytes();
      final invNo = widget.data.invoice.invoiceNo;
      final shopName = widget.data.shop.name;
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'Invoice-${_safe(invNo)}.pdf',
        subject: 'Invoice $invNo from $shopName',
        body: 'Hi, here\'s your invoice from $shopName. Thank you!',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Could not open share: $e'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    }
  }

  String _safe(String s) =>
      s.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');

  Future<void> _saveDefaults() async {
    setState(() => _saving = true);
    try {
      await widget.onSaveDefaults!(_size, _template);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved as default for new bills')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

/// Build a sample InvoicePrintData for the Settings preview, so the owner
/// can see how a typical bill looks before any real invoices exist.
InvoicePrintData buildSampleInvoice({
  required Map<String, dynamic> shopJson,
  String? footerOverride,
}) {
  return InvoicePrintData(
    shop: ShopInfo.fromJson(shopJson),
    branch: BranchInfo(
      name: 'Main Branch',
      code: 'KCH01',
      address: 'MG Road, Kochi',
      phone: '04844001234',
    ),
    invoice: InvoiceInfo(
      invoiceNo: 'KCH01/26-27/0001',
      issuedAt: DateTime.now(),
      subtotal: 87499,
      discount: 1500,
      cgst: 7654.41,
      sgst: 7654.41,
      igst: 0,
      roundOff: 0.18,
      total: 101308,
      amountPaid: 101308,
      paymentMode: 'CASH',
      status: 'PAID',
    ),
    lines: [
      LineInfo(
        description: 'iPhone 15 128GB',
        qty: 1,
        unitPrice: 82000,
        discount: 1500,
        taxRatePct: 18,
        hsnCode: '85171300',
        imei: '358491239871234',
        warrantyMonths: 12,
      ),
      LineInfo(
        description: '25W Type-C Charger',
        qty: 2,
        unitPrice: 599,
        discount: 0,
        taxRatePct: 18,
        hsnCode: '85044090',
        warrantyMonths: 6,
      ),
      LineInfo(
        description: 'Tempered Glass',
        qty: 1,
        unitPrice: 4801,
        discount: 0,
        taxRatePct: 18,
        hsnCode: '70071900',
      ),
    ],
    customer: const CustomerInfo(
      name: 'Arjun Ramesh',
      phone: '9876543210',
      gstin: null,
      address: 'Vyttila, Kochi',
    ),
    payments: [
      PaymentInfo(
        mode: 'CASH',
        amount: 101308,
        receivedAt: DateTime.now(),
      ),
    ],
    footer: footerOverride ?? (shopJson['receiptFooter'] as String?),
  );
}
