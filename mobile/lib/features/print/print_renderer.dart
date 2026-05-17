import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'print_models.dart';

/// Single entry point: hand it data + size + template, get back PDF bytes
/// ready for the OS print dialog.
Future<List<int>> renderInvoicePdf({
  required InvoicePrintData data,
  required PrintSize size,
  required PrintTemplate template,
}) async {
  final doc = pw.Document(
    title: 'Invoice ${data.invoice.invoiceNo}',
    author: data.shop.name,
  );

  pw.Widget body;
  switch (template) {
    case PrintTemplate.classic:
      body = _ClassicTemplate(data: data, size: size).build();
      break;
    case PrintTemplate.modernCompact:
      body = _ModernCompactTemplate(data: data, size: size).build();
      break;
    case PrintTemplate.minimalMono:
      body = _MinimalMonoTemplate(data: data, size: size).build();
      break;
    case PrintTemplate.premiumBranded:
      body = _PremiumBrandedTemplate(data: data, size: size).build();
      break;
    case PrintTemplate.detailedGst:
      body = _DetailedGstTemplate(data: data, size: size).build();
      break;
  }

  doc.addPage(
    pw.Page(
      pageFormat: size.toPageFormat(),
      build: (ctx) => body,
    ),
  );
  return doc.save();
}

// ─── shared helpers ──────────────────────────────────────────────────
final _money = NumberFormat.currency(locale: 'en_IN', symbol: 'Rs ');
final _dateF = DateFormat('dd MMM yyyy, hh:mm a');
String _m(double v) => _money.format(v);

abstract class _BaseTemplate {
  final InvoicePrintData data;
  final PrintSize size;
  _BaseTemplate({required this.data, required this.size});

  pw.Widget build();

  pw.TextStyle txt(double s, {bool bold = false, PdfColor? color}) =>
      pw.TextStyle(
        fontSize: s,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color,
      );

  pw.TextStyle mono(double s, {bool bold = false}) => pw.TextStyle(
        fontSize: s,
        font: pw.Font.courier(),
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      );

  pw.Widget hr({double thickness = 0.4, PdfColor? color}) =>
      pw.Container(
        margin: const pw.EdgeInsets.symmetric(vertical: 4),
        height: thickness,
        color: color ?? PdfColors.grey400,
      );

  /// Returns the line description with optional warranty + IMEI annotations
  /// appended on a new line ("• 1 year warranty"). Used inside table cells
  /// where we want a single multi-line Text widget per row.
  String descWithExtras(LineInfo l, {bool includeImei = false}) {
    final extras = <String>[];
    if (includeImei && l.imei != null) extras.add('IMEI ${l.imei}');
    final w = l.warrantyLabel;
    if (w != null) extras.add(w);
    if (extras.isEmpty) return l.description;
    return '${l.description}\n• ${extras.join('  •  ')}';
  }

  /// Two-column row of label/value for the totals block.
  pw.Widget kv(String label, String value,
          {double size = 9, bool bold = false, PdfColor? color}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: txt(size, bold: bold, color: color)),
            pw.Text(value, style: txt(size, bold: bold, color: color)),
          ],
        ),
      );
}

// ════════════════════════════════════════════════════════════════════
// 1. CLASSIC — register-style, monospace body, plain header
// ════════════════════════════════════════════════════════════════════
class _ClassicTemplate extends _BaseTemplate {
  _ClassicTemplate({required super.data, required super.size});

  @override
  pw.Widget build() {
    final inv = data.invoice;
    final isThin = size.isThermal;
    final base = isThin ? 8.0 : 10.0;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Center(
          child: pw.Text(data.shop.name.toUpperCase(),
              style: txt(base + 4, bold: true)),
        ),
        if (data.shop.addressOneLine.isNotEmpty)
          pw.Center(
            child: pw.Text(data.shop.addressOneLine,
                style: txt(base - 1), textAlign: pw.TextAlign.center),
          ),
        if (data.shop.phone != null)
          pw.Center(child: pw.Text('Ph: ${data.shop.phone}', style: txt(base - 1))),
        if (data.shop.gstin != null)
          pw.Center(child: pw.Text('GSTIN: ${data.shop.gstin}', style: txt(base - 1))),
        hr(thickness: 0.6, color: PdfColors.black),
        pw.Center(
            child: pw.Text('TAX INVOICE', style: txt(base + 1, bold: true))),
        hr(thickness: 0.6, color: PdfColors.black),
        kv('Invoice', inv.invoiceNo, size: base),
        kv('Date', _dateF.format(inv.issuedAt), size: base),
        if (data.customer != null) ...[
          kv('Customer', data.customer!.name, size: base),
          if (data.customer!.phone != null)
            kv('Phone', data.customer!.phone!, size: base),
        ],
        hr(),
        // Items table — monospaced for alignment on thermal printers
        pw.Text(_classicItemsHeader(isThin), style: mono(base, bold: true)),
        for (final l in data.lines) ...[
          pw.Text(_classicItemRow(l, isThin), style: mono(base)),
          if (l.warrantyLabel != null)
            pw.Text('   * ${l.warrantyLabel}',
                style: mono(base - 0.5)),
        ],
        hr(thickness: 0.6, color: PdfColors.black),
        kv('Subtotal', _m(inv.subtotal), size: base),
        if (inv.discount > 0)
          kv('Discount', '- ${_m(inv.discount)}', size: base),
        if (inv.cgst > 0) kv('CGST', _m(inv.cgst), size: base),
        if (inv.sgst > 0) kv('SGST', _m(inv.sgst), size: base),
        if (inv.igst > 0) kv('IGST', _m(inv.igst), size: base),
        if (inv.roundOff != 0)
          kv('Round off', _m(inv.roundOff), size: base),
        hr(thickness: 0.6, color: PdfColors.black),
        kv('TOTAL', _m(inv.total), size: base + 2, bold: true),
        kv('Paid (${inv.paymentMode})', _m(inv.amountPaid), size: base),
        if (inv.balance > 0.5)
          kv('Balance', _m(inv.balance), size: base + 1, bold: true),
        hr(),
        pw.SizedBox(height: 4),
        pw.Center(
          child: pw.Text(
            data.footer ?? 'Thank you. Visit again!',
            style: txt(base - 1),
            textAlign: pw.TextAlign.center,
          ),
        ),
      ],
    );
  }

  String _classicItemsHeader(bool thin) => thin
      ? 'Item            Qty   Amount'
      : 'Item                          HSN     Qty    Rate    Amount';

  String _classicItemRow(LineInfo l, bool thin) {
    if (thin) {
      final name = l.description.length > 16
          ? l.description.substring(0, 16)
          : l.description.padRight(16);
      final qty = l.qty.toStringAsFixed(0).padLeft(3);
      final amt = l.total.toStringAsFixed(0).padLeft(8);
      return '$name $qty  $amt';
    }
    final name = l.description.length > 28
        ? l.description.substring(0, 28)
        : l.description.padRight(28);
    final hsn = (l.hsnCode ?? '').padRight(7);
    final qty = l.qty.toStringAsFixed(0).padLeft(3);
    final rate = l.unitPrice.toStringAsFixed(0).padLeft(7);
    final amt = l.total.toStringAsFixed(0).padLeft(9);
    return '$name $hsn $qty $rate $amt';
  }
}

// ════════════════════════════════════════════════════════════════════
// 2. MODERN COMPACT — gradient-ish header band, sans-serif (default)
// ════════════════════════════════════════════════════════════════════
class _ModernCompactTemplate extends _BaseTemplate {
  _ModernCompactTemplate({required super.data, required super.size});

  static const _accent = PdfColor.fromInt(0xFF6366F1);
  static const _accent2 = PdfColor.fromInt(0xFF06B6D4);

  @override
  pw.Widget build() {
    final inv = data.invoice;
    final base = size.isThermal ? 8.0 : 10.0;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            gradient: const pw.LinearGradient(
              colors: [_accent, _accent2],
              begin: pw.Alignment.topLeft,
              end: pw.Alignment.bottomRight,
            ),
            borderRadius: pw.BorderRadius.circular(4),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Text(data.shop.name,
                  style: txt(base + 5, bold: true, color: PdfColors.white)),
              if (data.shop.addressOneLine.isNotEmpty)
                pw.Text(data.shop.addressOneLine,
                    style: txt(base - 1, color: PdfColors.white)),
              if (data.shop.phone != null || data.shop.gstin != null)
                pw.Text(
                  [
                    if (data.shop.phone != null) 'Ph ${data.shop.phone}',
                    if (data.shop.gstin != null) 'GSTIN ${data.shop.gstin}',
                  ].join('   |   '),
                  style: txt(base - 1, color: PdfColors.white),
                ),
            ],
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(inv.invoiceNo,
                    style: txt(base + 2, bold: true, color: _accent)),
                pw.Text(_dateF.format(inv.issuedAt), style: txt(base - 1)),
              ],
            ),
            if (data.customer != null)
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('Bill to', style: txt(base - 1, color: PdfColors.grey700)),
                  pw.Text(data.customer!.name, style: txt(base, bold: true)),
                  if (data.customer!.phone != null)
                    pw.Text(data.customer!.phone!, style: txt(base - 1)),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 6),
        _modernTable(base),
        pw.SizedBox(height: 6),
        _modernTotals(base),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.all(6),
          decoration: pw.BoxDecoration(
            color: PdfColors.grey100,
            borderRadius: pw.BorderRadius.circular(3),
          ),
          child: pw.Text(
            data.footer ?? 'Thank you for your business!',
            style: txt(base - 1, color: PdfColors.grey800),
            textAlign: pw.TextAlign.center,
          ),
        ),
      ],
    );
  }

  pw.Widget _modernTable(double base) {
    if (size.isThermal) {
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: _accent, width: 0.7),
              ),
            ),
            child: pw.Row(children: [
              pw.Expanded(child: pw.Text('Item', style: txt(base, bold: true))),
              pw.Text('Qty', style: txt(base, bold: true)),
              pw.SizedBox(width: 14),
              pw.Text('Amount', style: txt(base, bold: true)),
            ]),
          ),
          for (final l in data.lines)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 2),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(l.description, style: txt(base)),
                        if (l.warrantyLabel != null)
                          pw.Text(l.warrantyLabel!,
                              style: txt(base - 1.5,
                                  color: _accent)),
                      ],
                    ),
                  ),
                  pw.Text(l.qty.toStringAsFixed(0), style: txt(base)),
                  pw.SizedBox(width: 14),
                  pw.Text(_m(l.total), style: txt(base)),
                ],
              ),
            ),
        ],
      );
    }
    return pw.Table(
      border: pw.TableBorder(
        horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
        bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.6),
        top: pw.BorderSide(color: _accent, width: 0.8),
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(4),
        1: pw.FlexColumnWidth(1),
        2: pw.FlexColumnWidth(1.5),
        3: pw.FlexColumnWidth(1),
        4: pw.FlexColumnWidth(1.5),
      },
      children: [
        pw.TableRow(children: [
          for (final h in ['Item', 'Qty', 'Rate', 'Tax%', 'Amount'])
            pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                child: pw.Text(h, style: txt(base, bold: true))),
        ]),
        for (final l in data.lines)
          pw.TableRow(children: [
            pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                child: pw.Text(descWithExtras(l), style: txt(base))),
            pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                child: pw.Text(l.qty.toStringAsFixed(0), style: txt(base))),
            pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                child: pw.Text(_m(l.unitPrice), style: txt(base))),
            pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                child: pw.Text('${l.taxRatePct.toStringAsFixed(0)}%',
                    style: txt(base))),
            pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                child: pw.Text(_m(l.total), style: txt(base))),
          ]),
      ],
    );
  }

  pw.Widget _modernTotals(double base) {
    final inv = data.invoice;
    return pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Container(
        width: size.isThermal ? double.infinity : 200,
        child: pw.Column(children: [
          kv('Subtotal', _m(inv.subtotal), size: base),
          if (inv.discount > 0)
            kv('Discount', '- ${_m(inv.discount)}',
                size: base, color: PdfColors.red700),
          if (inv.cgst > 0) kv('CGST', _m(inv.cgst), size: base),
          if (inv.sgst > 0) kv('SGST', _m(inv.sgst), size: base),
          if (inv.igst > 0) kv('IGST', _m(inv.igst), size: base),
          if (inv.roundOff != 0)
            kv('Round off', _m(inv.roundOff), size: base),
          pw.Divider(color: _accent, thickness: 0.7, height: 6),
          kv('TOTAL', _m(inv.total), size: base + 2, bold: true, color: _accent),
          kv('Paid (${inv.paymentMode})', _m(inv.amountPaid), size: base),
          if (inv.balance > 0.5)
            kv('Balance', _m(inv.balance),
                size: base + 1, bold: true, color: PdfColors.red700),
        ]),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
// 3. MINIMAL MONO — pure monospace, no graphics, fastest thermal print
// ════════════════════════════════════════════════════════════════════
class _MinimalMonoTemplate extends _BaseTemplate {
  _MinimalMonoTemplate({required super.data, required super.size});

  @override
  pw.Widget build() {
    final inv = data.invoice;
    final base = size.isThermal ? 8.0 : 9.5;
    final width = size.isThermal ? (size.widthMm <= 58 ? 32 : 42) : 56;
    String dashLine() => '-' * width;

    String row(String l, String r) {
      final right = r;
      final pad = width - l.length - right.length;
      return '$l${' ' * (pad > 1 ? pad : 1)}$right';
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(_centerLine(data.shop.name.toUpperCase(), width),
            style: mono(base, bold: true)),
        if (data.shop.addressOneLine.isNotEmpty)
          pw.Text(_centerLine(data.shop.addressOneLine, width),
              style: mono(base - 0.5)),
        if (data.shop.phone != null)
          pw.Text(_centerLine('Ph ${data.shop.phone}', width),
              style: mono(base - 0.5)),
        if (data.shop.gstin != null)
          pw.Text(_centerLine('GSTIN ${data.shop.gstin}', width),
              style: mono(base - 0.5)),
        pw.Text(dashLine(), style: mono(base)),
        pw.Text(_centerLine('TAX INVOICE', width),
            style: mono(base, bold: true)),
        pw.Text(dashLine(), style: mono(base)),
        pw.Text(row('No', inv.invoiceNo), style: mono(base)),
        pw.Text(row('Date', _dateF.format(inv.issuedAt)),
            style: mono(base)),
        if (data.customer != null)
          pw.Text(row('Cust', data.customer!.name), style: mono(base)),
        pw.Text(dashLine(), style: mono(base)),
        for (final l in data.lines) ...[
          pw.Text(l.description, style: mono(base, bold: true)),
          pw.Text(
              row(
                '  ${l.qty.toStringAsFixed(0)} x ${l.unitPrice.toStringAsFixed(0)}',
                _m(l.total),
              ),
              style: mono(base)),
          if (l.imei != null)
            pw.Text('  IMEI: ${l.imei}', style: mono(base - 0.5)),
          if (l.warrantyLabel != null)
            pw.Text('  + ${l.warrantyLabel}', style: mono(base - 0.5)),
        ],
        pw.Text(dashLine(), style: mono(base)),
        pw.Text(row('Subtotal', _m(inv.subtotal)), style: mono(base)),
        if (inv.discount > 0)
          pw.Text(row('Discount', '- ${_m(inv.discount)}'),
              style: mono(base)),
        if (inv.cgst > 0)
          pw.Text(row('CGST', _m(inv.cgst)), style: mono(base)),
        if (inv.sgst > 0)
          pw.Text(row('SGST', _m(inv.sgst)), style: mono(base)),
        if (inv.igst > 0)
          pw.Text(row('IGST', _m(inv.igst)), style: mono(base)),
        pw.Text(dashLine(), style: mono(base)),
        pw.Text(row('TOTAL', _m(inv.total)), style: mono(base + 1, bold: true)),
        pw.Text(row('Paid', _m(inv.amountPaid)), style: mono(base)),
        if (inv.balance > 0.5)
          pw.Text(row('Balance', _m(inv.balance)),
              style: mono(base + 1, bold: true)),
        pw.Text(dashLine(), style: mono(base)),
        pw.Text(_centerLine(data.footer ?? 'Thank you', width),
            style: mono(base)),
      ],
    );
  }

  String _centerLine(String s, int w) {
    if (s.length >= w) return s;
    final pad = (w - s.length) ~/ 2;
    return ' ' * pad + s;
  }
}

// ════════════════════════════════════════════════════════════════════
// 4. PREMIUM BRANDED — logo header + footer block, A5/A4 friendly
// ════════════════════════════════════════════════════════════════════
class _PremiumBrandedTemplate extends _BaseTemplate {
  _PremiumBrandedTemplate({required super.data, required super.size});

  static const _gold = PdfColor.fromInt(0xFFB8860B);

  @override
  pw.Widget build() {
    final inv = data.invoice;
    final base = size.isThermal ? 8.0 : 11.0;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        // Header band
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: _gold, width: 2),
              bottom: pw.BorderSide(color: _gold, width: 0.6),
            ),
          ),
          child: pw.Row(
            children: [
              pw.Container(
                width: 44,
                height: 44,
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                alignment: pw.Alignment.center,
                child: pw.Text(
                  data.shop.name.isNotEmpty
                      ? data.shop.name[0].toUpperCase()
                      : '?',
                  style: txt(20, bold: true, color: _gold),
                ),
              ),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(data.shop.name, style: txt(base + 5, bold: true)),
                    if (data.shop.addressOneLine.isNotEmpty)
                      pw.Text(data.shop.addressOneLine,
                          style: txt(base - 1, color: PdfColors.grey700)),
                    if (data.shop.phone != null)
                      pw.Text('Ph ${data.shop.phone}',
                          style: txt(base - 1, color: PdfColors.grey700)),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('TAX INVOICE',
                      style: txt(base, bold: true, color: _gold)),
                  pw.Text(inv.invoiceNo, style: txt(base - 1, bold: true)),
                  pw.Text(_dateF.format(inv.issuedAt), style: txt(base - 2)),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 10),
        // Bill-to + branch
        pw.Row(
          children: [
            pw.Expanded(
              child: _block('Billed to', [
                if (data.customer != null) data.customer!.name,
                if (data.customer?.phone != null) data.customer!.phone!,
                if (data.customer?.gstin != null) 'GSTIN ${data.customer!.gstin}',
                if (data.customer?.address != null) data.customer!.address!,
                if (data.customer == null) 'Walk-in customer',
              ], base),
            ),
            pw.SizedBox(width: 10),
            pw.Expanded(
              child: _block('Issued from', [
                data.branch.name,
                if (data.branch.code != null) data.branch.code!,
                if (data.branch.address != null) data.branch.address!,
              ], base),
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        // Items
        pw.TableHelper.fromTextArray(
          headerStyle: txt(base, bold: true, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: _gold),
          cellStyle: txt(base - 0.5),
          headerAlignment: pw.Alignment.centerLeft,
          cellAlignment: pw.Alignment.centerLeft,
          cellAlignments: const {
            1: pw.Alignment.center,
            2: pw.Alignment.centerRight,
            3: pw.Alignment.centerRight,
            4: pw.Alignment.centerRight,
          },
          headers: ['Item', 'Qty', 'Rate', 'Tax', 'Amount'],
          data: [
            for (final l in data.lines)
              [
                descWithExtras(l, includeImei: true),
                l.qty.toStringAsFixed(0),
                _m(l.unitPrice),
                '${l.taxRatePct.toStringAsFixed(0)}%',
                _m(l.total),
              ],
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Container(
            width: 220,
            child: pw.Column(children: [
              kv('Subtotal', _m(inv.subtotal), size: base),
              if (inv.discount > 0)
                kv('Discount', '- ${_m(inv.discount)}', size: base),
              if (inv.cgst > 0) kv('CGST', _m(inv.cgst), size: base),
              if (inv.sgst > 0) kv('SGST', _m(inv.sgst), size: base),
              if (inv.igst > 0) kv('IGST', _m(inv.igst), size: base),
              if (inv.roundOff != 0)
                kv('Round off', _m(inv.roundOff), size: base),
              pw.Divider(color: _gold, thickness: 0.6, height: 6),
              kv('Grand total', _m(inv.total),
                  size: base + 2, bold: true, color: _gold),
              kv('Paid (${inv.paymentMode})', _m(inv.amountPaid), size: base),
              if (inv.balance > 0.5)
                kv('Balance', _m(inv.balance),
                    size: base + 1, bold: true, color: PdfColors.red700),
            ]),
          ),
        ),
        // Use a fixed gap rather than Spacer() — Spacer() needs a bounded
        // height which thermal page formats don't have.
        pw.SizedBox(height: 18),
        pw.Container(
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _gold, width: 0.4)),
          ),
          child: pw.Center(
            child: pw.Text(
              data.footer ??
                  'Thank you for choosing ${data.shop.name}.\n'
                      'Goods once sold cannot be returned.',
              style: txt(base - 2, color: PdfColors.grey700),
              textAlign: pw.TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  pw.Widget _block(String title, List<String> rows, double base) =>
      pw.Container(
        padding: const pw.EdgeInsets.all(6),
        decoration: pw.BoxDecoration(
          color: PdfColors.grey100,
          borderRadius: pw.BorderRadius.circular(3),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title, style: txt(base - 2, color: PdfColors.grey600)),
            pw.SizedBox(height: 2),
            for (final r in rows)
              pw.Text(r, style: txt(base - 0.5, bold: rows.first == r)),
          ],
        ),
      );
}

// ════════════════════════════════════════════════════════════════════
// 5. DETAILED GST — HSN-wise tax breakdown table, B2B invoice
// ════════════════════════════════════════════════════════════════════
class _DetailedGstTemplate extends _BaseTemplate {
  _DetailedGstTemplate({required super.data, required super.size});

  @override
  pw.Widget build() {
    final inv = data.invoice;
    final base = size.isThermal ? 7.5 : 9.5;

    // HSN summary: group by (hsnCode, taxRatePct).
    final groups = <String, _GstGroup>{};
    for (final l in data.lines) {
      final key = '${l.hsnCode ?? '-'}@${l.taxRatePct}';
      groups.putIfAbsent(
          key,
          () => _GstGroup(
              hsn: l.hsnCode ?? '-', taxRatePct: l.taxRatePct));
      groups[key]!.taxable += l.net;
      groups[key]!.tax += l.tax;
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Center(
            child: pw.Text('TAX INVOICE',
                style: txt(base + 4, bold: true))),
        pw.SizedBox(height: 4),
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(data.shop.name, style: txt(base + 2, bold: true)),
                  if (data.shop.addressOneLine.isNotEmpty)
                    pw.Text(data.shop.addressOneLine, style: txt(base - 0.5)),
                  if (data.shop.phone != null)
                    pw.Text('Ph ${data.shop.phone}', style: txt(base - 0.5)),
                  if (data.shop.gstin != null)
                    pw.Text('GSTIN: ${data.shop.gstin}',
                        style: txt(base, bold: true)),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text('Invoice ${inv.invoiceNo}',
                    style: txt(base + 1, bold: true)),
                pw.Text('Date: ${_dateF.format(inv.issuedAt)}',
                    style: txt(base - 0.5)),
                pw.Text('Status: ${inv.status}',
                    style: txt(base - 0.5)),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        if (data.customer != null)
          pw.Container(
            padding: const pw.EdgeInsets.all(6),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 0.4),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Bill to',
                    style: txt(base - 1, color: PdfColors.grey600)),
                pw.Text(data.customer!.name, style: txt(base, bold: true)),
                if (data.customer!.gstin != null)
                  pw.Text('GSTIN: ${data.customer!.gstin}',
                      style: txt(base - 0.5)),
                if (data.customer!.phone != null)
                  pw.Text('Ph ${data.customer!.phone}',
                      style: txt(base - 0.5)),
                if (data.customer!.address != null)
                  pw.Text(data.customer!.address!,
                      style: txt(base - 0.5)),
              ],
            ),
          ),
        pw.SizedBox(height: 8),
        pw.TableHelper.fromTextArray(
          headerStyle: txt(base, bold: true),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
          cellStyle: txt(base - 0.5),
          cellAlignments: const {
            0: pw.Alignment.centerLeft,
            1: pw.Alignment.centerLeft,
            2: pw.Alignment.center,
            3: pw.Alignment.centerRight,
            4: pw.Alignment.centerRight,
            5: pw.Alignment.centerRight,
            6: pw.Alignment.centerRight,
          },
          headers: ['#', 'Description', 'HSN', 'Qty', 'Rate', 'Tax%', 'Amount'],
          data: [
            for (var i = 0; i < data.lines.length; i++)
              [
                '${i + 1}',
                descWithExtras(data.lines[i], includeImei: true),
                data.lines[i].hsnCode ?? '-',
                data.lines[i].qty.toStringAsFixed(0),
                _m(data.lines[i].unitPrice),
                '${data.lines[i].taxRatePct.toStringAsFixed(0)}%',
                _m(data.lines[i].total),
              ],
          ],
        ),
        pw.SizedBox(height: 8),
        // HSN-wise GST summary
        pw.Text('GST summary (HSN-wise)',
            style: txt(base, bold: true, color: PdfColors.grey700)),
        pw.SizedBox(height: 3),
        pw.TableHelper.fromTextArray(
          headerStyle: txt(base - 0.5, bold: true),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
          cellStyle: txt(base - 0.5),
          cellAlignments: const {
            0: pw.Alignment.centerLeft,
            1: pw.Alignment.center,
            2: pw.Alignment.centerRight,
            3: pw.Alignment.centerRight,
            4: pw.Alignment.centerRight,
            5: pw.Alignment.centerRight,
          },
          headers: ['HSN', 'Tax%', 'Taxable', 'CGST', 'SGST', 'Total tax'],
          data: [
            for (final g in groups.values)
              [
                g.hsn,
                '${g.taxRatePct.toStringAsFixed(0)}%',
                _m(g.taxable),
                _m(g.tax / 2),
                _m(g.tax / 2),
                _m(g.tax),
              ],
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Container(
            width: 240,
            child: pw.Column(children: [
              kv('Subtotal', _m(inv.subtotal), size: base),
              if (inv.discount > 0)
                kv('Discount', '- ${_m(inv.discount)}', size: base),
              kv('CGST', _m(inv.cgst), size: base),
              kv('SGST', _m(inv.sgst), size: base),
              if (inv.igst > 0) kv('IGST', _m(inv.igst), size: base),
              if (inv.roundOff != 0)
                kv('Round off', _m(inv.roundOff), size: base),
              pw.Divider(thickness: 0.6, height: 6),
              kv('Grand total', _m(inv.total),
                  size: base + 2, bold: true),
              kv('Amount paid (${inv.paymentMode})', _m(inv.amountPaid),
                  size: base),
              if (inv.balance > 0.5)
                kv('Balance due', _m(inv.balance),
                    size: base + 1, bold: true, color: PdfColors.red700),
            ]),
          ),
        ),
        // Use a fixed gap rather than Spacer() — Spacer() needs a bounded
        // height which thermal page formats don't have.
        pw.SizedBox(height: 18),
        pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey400, width: 0.3),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                data.footer ?? 'This is a computer-generated invoice.',
                style: txt(base - 1, color: PdfColors.grey600),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.SizedBox(height: 24),
                  pw.Text('Authorized signatory',
                      style: txt(base - 1, color: PdfColors.grey700)),
                  pw.Text(data.shop.name, style: txt(base, bold: true)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GstGroup {
  final String hsn;
  final double taxRatePct;
  double taxable = 0;
  double tax = 0;
  _GstGroup({required this.hsn, required this.taxRatePct});
}
