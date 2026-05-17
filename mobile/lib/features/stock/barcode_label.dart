import 'dart:typed_data';

import 'package:barcode/barcode.dart' as bc;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Standard sticker sizes (millimetres). Maps to common Indian die-cut
/// label rolls used by retail label printers. Add more here if you
/// stock other roll sizes — print path is identical.
enum LabelSize {
  s30x20,
  s40x25,
  s50x30,
  s60x40,
}

extension LabelSizeMeta on LabelSize {
  /// Width × Height in **millimetres**.
  (double, double) get mm => switch (this) {
        LabelSize.s30x20 => (30, 20),
        LabelSize.s40x25 => (40, 25),
        LabelSize.s50x30 => (50, 30),
        LabelSize.s60x40 => (60, 40),
      };

  String get label => switch (this) {
        LabelSize.s30x20 => '30 × 20 mm',
        LabelSize.s40x25 => '40 × 25 mm',
        LabelSize.s50x30 => '50 × 30 mm',
        LabelSize.s60x40 => '60 × 40 mm',
      };

  String get hint => switch (this) {
        LabelSize.s30x20 => 'Smallest — accessory tags only.',
        LabelSize.s40x25 => 'Compact — barcode + price.',
        LabelSize.s50x30 => 'Standard — recommended for phones.',
        LabelSize.s60x40 => 'Large — barcode + price + warranty.',
      };

  /// PdfPageFormat in PDF points (1 mm ≈ 2.83465 pt).
  PdfPageFormat get pageFormat {
    final m = mm;
    return PdfPageFormat(
      m.$1 * PdfPageFormat.mm,
      m.$2 * PdfPageFormat.mm,
      marginAll: 0.6 * PdfPageFormat.mm,
    );
  }
}

/// Build a single-page PDF label that fits the given [size].
///
/// Layout: shop / product name on top → barcode in the middle (auto-fit
/// width) → price on the right. The label scales sensibly across all
/// supported sizes; smaller sizes drop the warranty / brand line.
Future<Uint8List> buildBarcodeLabelPdf({
  required String barcodeValue,
  required String productName,
  String? brandModel,
  String? shopName,
  double? priceInr,
  int? warrantyMonths,
  int copies = 1,
  LabelSize size = LabelSize.s50x30,
}) async {
  final doc = pw.Document();
  final small = size == LabelSize.s30x20;
  final medium = size == LabelSize.s40x25;
  final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  // Pick a code system: numeric-only → EAN-13 / UPC; otherwise CODE-128.
  final isNumeric = RegExp(r'^\d+$').hasMatch(barcodeValue);
  final picked = isNumeric && barcodeValue.length == 13
      ? bc.Barcode.ean13()
      : isNumeric && barcodeValue.length == 12
          ? bc.Barcode.upcA()
          : bc.Barcode.code128();

  for (var i = 0; i < copies; i++) {
    doc.addPage(
      pw.Page(
        pageFormat: size.pageFormat,
        build: (_) {
          return pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // ── Top line: shop + product name ───────────────────
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (shopName != null && shopName.isNotEmpty && !small)
                    pw.Text(
                      shopName,
                      style: pw.TextStyle(
                        fontSize: medium ? 5.5 : 6.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: pw.TextOverflow.clip,
                    ),
                  pw.Text(
                    productName,
                    style: pw.TextStyle(
                      fontSize: small
                          ? 6
                          : medium
                              ? 7
                              : 8,
                      fontWeight: pw.FontWeight.bold,
                    ),
                    maxLines: small ? 1 : 2,
                    overflow: pw.TextOverflow.clip,
                  ),
                  if (brandModel != null &&
                      brandModel.isNotEmpty &&
                      !small)
                    pw.Text(
                      brandModel,
                      style: pw.TextStyle(
                          fontSize: medium ? 5 : 6, color: PdfColors.grey700),
                      maxLines: 1,
                      overflow: pw.TextOverflow.clip,
                    ),
                ],
              ),

              // ── Middle: barcode ─────────────────────────────────
              pw.Expanded(
                child: pw.BarcodeWidget(
                  data: barcodeValue,
                  barcode: picked,
                  drawText: false,
                  width: double.infinity,
                  height: double.infinity,
                ),
              ),

              // ── Bottom: barcode value + price ───────────────────
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Text(
                    barcodeValue,
                    style: pw.TextStyle(
                      fontSize: small ? 5.5 : 7,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 0.6,
                    ),
                  ),
                  if (priceInr != null && priceInr > 0)
                    pw.Text(
                      fmt.format(priceInr),
                      style: pw.TextStyle(
                        fontSize: small ? 7 : 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                ],
              ),

              if (warrantyMonths != null &&
                  warrantyMonths > 0 &&
                  size == LabelSize.s60x40)
                pw.Text(
                  warrantyMonths % 12 == 0
                      ? '${warrantyMonths ~/ 12} year warranty'
                      : '$warrantyMonths month warranty',
                  style: pw.TextStyle(
                      fontSize: 5.5, color: PdfColors.grey700),
                ),
            ],
          );
        },
      ),
    );
  }
  return doc.save();
}

/// Generates a default barcode value when the owner hasn't typed one.
/// Falls back to the SKU (already unique within shop) so the printed
/// barcode is scannable + maps 1:1 back to the product.
String defaultBarcodeFor({
  required String sku,
  String? existingBarcode,
}) {
  if (existingBarcode != null && existingBarcode.trim().isNotEmpty) {
    return existingBarcode.trim();
  }
  // CODE-128 supports the full ASCII range — SKUs are safe verbatim.
  return sku.trim();
}
