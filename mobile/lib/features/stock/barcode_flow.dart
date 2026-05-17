import 'package:barcode/barcode.dart' as bc;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../app/theme.dart';
import '../shop_settings/shop_settings_api.dart';
import 'barcode_label.dart';
import 'stock_api.dart';

/// Post-product-save flow:
///
///   1. Show `_SaveBarcodeDialog` with a live barcode preview.
///   2. If owner taps **Save barcode** → PATCH product with the value.
///   3. Then show `_PrintBarcodeDialog` to pick label size + copies and
///      send the PDF to the saved thermal printer (or OS chooser).
///
/// Cancellable at every step. No-ops if the owner declines the first
/// dialog.
Future<void> runBarcodeFlow(
  BuildContext context,
  WidgetRef ref, {
  required StockProduct product,
}) async {
  // ── Step 1: ask whether to save a barcode for this product ─────
  final saved = await showDialog<StockProduct?>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SaveBarcodeDialog(product: product),
  );
  if (saved == null || !context.mounted) return;

  // ── Step 2: ask whether to print right now ────────────────────
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PrintBarcodeDialog(product: saved),
  );
}

/// ─── Dialog 1: confirm + save the barcode value ───────────────
class _SaveBarcodeDialog extends ConsumerStatefulWidget {
  final StockProduct product;
  const _SaveBarcodeDialog({required this.product});
  @override
  ConsumerState<_SaveBarcodeDialog> createState() =>
      _SaveBarcodeDialogState();
}

class _SaveBarcodeDialogState extends ConsumerState<_SaveBarcodeDialog> {
  late final TextEditingController _value = TextEditingController(
    text: defaultBarcodeFor(
      sku: widget.product.sku,
      existingBarcode: widget.product.barcode,
    ),
  );
  bool _saving = false;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = _value.text.trim();
    if (v.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('A barcode needs at least 3 characters.'),
      ));
      return;
    }
    setState(() => _saving = true);
    try {
      final updated = await ref
          .read(stockApiProvider)
          .update(widget.product.id, {'barcode': v});
      if (!mounted) return;
      Navigator.pop(context, updated);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Could not save barcode: $e'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: VybixColors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.qr_code_2,
                color: VybixColors.primary, size: 18),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('Save a barcode?',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Generate a barcode for "${widget.product.name}". '
              'Cashiers can scan it instead of searching by name.',
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _value,
              autofocus: true,
              maxLength: 64,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Barcode value',
                hintText: 'Defaults to the SKU — change if you have one.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            // Live preview
            _BarcodePreview(
              value: _value.text.trim(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, null),
          child: const Text('No, skip'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.check, size: 16),
          label: Text(_saving ? 'Saving…' : 'Save barcode'),
        ),
      ],
    );
  }
}

class _BarcodePreview extends StatelessWidget {
  final String value;
  const _BarcodePreview({required this.value});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (value.length < 3) {
      return Container(
        height: 60,
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(
          color: palette.surface2,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: palette.border),
        ),
        child: Center(
          child: Text('Type at least 3 chars to preview',
              style:
                  TextStyle(fontSize: 11.5, color: palette.muted)),
        ),
      );
    }
    final isNumeric = RegExp(r'^\d+$').hasMatch(value);
    final picked = isNumeric && value.length == 13
        ? bc.Barcode.ean13()
        : isNumeric && value.length == 12
            ? bc.Barcode.upcA()
            : bc.Barcode.code128();
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 60,
            child: BarcodeWidget(
              barcode: picked,
              data: value,
              drawText: false,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.black,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

/// `BarcodeWidget` from `barcode` package isn't a Flutter widget — wrap
/// in a CustomPaint via the package's Flutter sibling. Since we don't
/// pull in barcode_widget here, render a minimal SVG-style preview by
/// painting bars manually.
class BarcodeWidget extends StatelessWidget {
  final bc.Barcode barcode;
  final String data;
  final bool drawText;
  final Color color;
  const BarcodeWidget({
    super.key,
    required this.barcode,
    required this.data,
    this.drawText = false,
    this.color = Colors.black,
  });
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, c) {
      return CustomPaint(
        size: Size(c.maxWidth, c.maxHeight),
        painter: _BarcodePainter(
            barcode: barcode, data: data, color: color),
      );
    });
  }
}

class _BarcodePainter extends CustomPainter {
  final bc.Barcode barcode;
  final String data;
  final Color color;
  _BarcodePainter({
    required this.barcode,
    required this.data,
    required this.color,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    try {
      for (final el in barcode.make(
        data,
        width: size.width.toDouble(),
        height: size.height.toDouble(),
        drawText: false,
      )) {
        if (el is bc.BarcodeBar && el.black) {
          canvas.drawRect(
            Rect.fromLTWH(
                el.left, el.top, el.width, el.height),
            paint,
          );
        }
      }
    } catch (_) {
      // Invalid input for the picked code system — preview blank.
    }
  }

  @override
  bool shouldRepaint(covariant _BarcodePainter old) =>
      old.data != data ||
      old.barcode.runtimeType != barcode.runtimeType ||
      old.color != color;
}

/// ─── Dialog 2: pick label size + copies, then print ───────────
class _PrintBarcodeDialog extends ConsumerStatefulWidget {
  final StockProduct product;
  const _PrintBarcodeDialog({required this.product});
  @override
  ConsumerState<_PrintBarcodeDialog> createState() =>
      _PrintBarcodeDialogState();
}

class _PrintBarcodeDialogState
    extends ConsumerState<_PrintBarcodeDialog> {
  LabelSize _size = LabelSize.s50x30;
  int _copies = 1;
  bool _printing = false;

  Future<void> _print() async {
    setState(() => _printing = true);
    try {
      final shopBundle = await ref.read(myShopProvider.future);
      final shop = shopBundle.shop;
      final value = (widget.product.barcode ?? widget.product.sku).trim();
      final bytes = await buildBarcodeLabelPdf(
        barcodeValue: value,
        productName: widget.product.name,
        brandModel: [
          widget.product.brand,
          widget.product.model,
        ].whereType<String>().where((s) => s.isNotEmpty).join(' '),
        shopName: shop.name,
        priceInr: widget.product.unitPrice,
        warrantyMonths: widget.product.warrantyMonths,
        copies: _copies,
        size: _size,
      );

      // Prefer the saved thermal printer, then default printer, then
      // fall back to the OS print chooser.
      Printer? target;
      final preferred =
          shop.thermalPrinterName ?? shop.defaultPrinterName;
      if (preferred != null && preferred.isNotEmpty) {
        try {
          final list = await Printing.listPrinters();
          for (final p in list) {
            if (p.name == preferred) {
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
          name: 'Barcode ${widget.product.sku}',
          format: _size.pageFormat,
        );
      } else {
        await Printing.layoutPdf(
          onLayout: (_) async => bytes,
          name: 'Barcode ${widget.product.sku}',
          format: _size.pageFormat,
        );
      }

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Sent $_copies× ${_size.label} '
            'label${_copies == 1 ? '' : 's'} to printer'),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Print failed: $e'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
      setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.print_outlined,
                color: Color(0xFFF59E0B), size: 18),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('Print barcode now?',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pick a sticker size and how many copies. The label will go '
              'to your saved thermal printer; if none is set you\'ll get '
              'the standard Windows print dialog.',
              style: TextStyle(
                  fontSize: 12.5, color: palette.muted, height: 1.5),
            ),
            const SizedBox(height: 14),
            Text('Label size',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in LabelSize.values)
                  ChoiceChip(
                    label: Text(s.label,
                        style:
                            const TextStyle(fontWeight: FontWeight.w700)),
                    selected: _size == s,
                    onSelected: (_) => setState(() => _size = s),
                    selectedColor:
                        VybixColors.primary.withValues(alpha: 0.15),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(_size.hint,
                style:
                    TextStyle(fontSize: 11, color: palette.muted)),
            const SizedBox(height: 14),
            Text('Copies',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.muted)),
            const SizedBox(height: 6),
            Row(
              children: [
                IconButton.filledTonal(
                  onPressed: _copies <= 1
                      ? null
                      : () => setState(() => _copies -= 1),
                  icon: const Icon(Icons.remove, size: 16),
                ),
                Container(
                  width: 60,
                  alignment: Alignment.center,
                  child: Text(
                    '$_copies',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: _copies >= 99
                      ? null
                      : () => setState(() => _copies += 1),
                  icon: const Icon(Icons.add, size: 16),
                ),
                const SizedBox(width: 14),
                for (final n in const [5, 10, 25])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: OutlinedButton(
                      onPressed: () => setState(() => _copies = n),
                      child: Text('×$n'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _printing ? null : () => Navigator.pop(context),
          child: const Text('Not now'),
        ),
        FilledButton.icon(
          onPressed: _printing ? null : _print,
          icon: _printing
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.print, size: 16),
          label: Text(_printing
              ? 'Sending…'
              : 'Print $_copies× ${_size.label}'),
        ),
      ],
    );
  }
}
