import 'package:pdf/pdf.dart';

/// Paper sizes the shop can choose. Mirrors the server's PrintSize enum.
enum PrintSize {
  thermal58('THERMAL_58', '58 mm thermal', '58 mm', 58),
  thermal80('THERMAL_80', '80 mm thermal', '80 mm', 80),
  a5('A5', 'A5 paper', 'A5 (148×210)', 148),
  a4('A4', 'A4 paper', 'A4 (210×297)', 210);

  final String wire; // server enum name
  final String label;
  final String shortLabel;
  final int widthMm;
  const PrintSize(this.wire, this.label, this.shortLabel, this.widthMm);

  static PrintSize fromWire(String? s) =>
      PrintSize.values.firstWhere((e) => e.wire == s,
          orElse: () => PrintSize.thermal80);

  /// Page size for the pdf package.
  PdfPageFormat toPageFormat() {
    switch (this) {
      case PrintSize.thermal58:
        // Width 58 mm, indeterminate height — pdf package wants a finite
        // height; use a tall placeholder; printers/cutters truncate.
        return PdfPageFormat(58 * PdfPageFormat.mm, double.infinity,
            marginAll: 4 * PdfPageFormat.mm);
      case PrintSize.thermal80:
        return PdfPageFormat(80 * PdfPageFormat.mm, double.infinity,
            marginAll: 4 * PdfPageFormat.mm);
      case PrintSize.a5:
        return PdfPageFormat.a5.copyWith(
            marginLeft: 14 * PdfPageFormat.mm,
            marginRight: 14 * PdfPageFormat.mm,
            marginTop: 14 * PdfPageFormat.mm,
            marginBottom: 14 * PdfPageFormat.mm);
      case PrintSize.a4:
        return PdfPageFormat.a4.copyWith(
            marginLeft: 18 * PdfPageFormat.mm,
            marginRight: 18 * PdfPageFormat.mm,
            marginTop: 18 * PdfPageFormat.mm,
            marginBottom: 18 * PdfPageFormat.mm);
    }
  }

  bool get isThermal =>
      this == PrintSize.thermal58 || this == PrintSize.thermal80;
}

/// Visual template the shop picked.
enum PrintTemplate {
  classic('CLASSIC', 'Classic',
      'Old-school register feel, monospace body. Works on every printer.'),
  modernCompact('MODERN_COMPACT', 'Modern Compact',
      'Sans-serif with a colored header band. The default.'),
  minimalMono('MINIMAL_MONO', 'Minimal Mono',
      'Pure monospace, no graphics. Fastest thermal print.'),
  premiumBranded('PREMIUM_BRANDED', 'Premium Branded',
      'Logo header + footer with shop info. Best on A5/A4.'),
  detailedGst('DETAILED_GST', 'Detailed GST',
      'Full tax-summary table for B2B / GSTIN customers. Best on A4.');

  final String wire;
  final String label;
  final String description;
  const PrintTemplate(this.wire, this.label, this.description);

  static PrintTemplate fromWire(String? s) =>
      PrintTemplate.values.firstWhere((e) => e.wire == s,
          orElse: () => PrintTemplate.modernCompact);
}

/// Everything a template needs to render a single invoice.
class InvoicePrintData {
  final ShopInfo shop;
  final BranchInfo branch;
  final InvoiceInfo invoice;
  final List<LineInfo> lines;
  final CustomerInfo? customer;
  final List<PaymentInfo> payments;
  final String? footer;

  const InvoicePrintData({
    required this.shop,
    required this.branch,
    required this.invoice,
    required this.lines,
    required this.customer,
    required this.payments,
    this.footer,
  });

  /// Build from the JSON returned by GET /invoices/:id and GET /my-shop.
  factory InvoicePrintData.fromApi({
    required Map<String, dynamic> shopJson,
    required Map<String, dynamic> invoiceJson,
    String? footerOverride,
  }) {
    final inv = invoiceJson;
    return InvoicePrintData(
      shop: ShopInfo.fromJson(shopJson),
      branch: BranchInfo.fromJson(inv['branch'] ?? {}),
      invoice: InvoiceInfo.fromJson(inv),
      lines: ((inv['lines'] as List?) ?? const [])
          .map((e) => LineInfo.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
      customer: inv['customer'] == null
          ? null
          : CustomerInfo.fromJson((inv['customer'] as Map).cast()),
      payments: ((inv['payments'] as List?) ?? const [])
          .map((e) => PaymentInfo.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
      footer: footerOverride ?? (shopJson['receiptFooter'] as String?),
    );
  }
}

class ShopInfo {
  final String name;
  final String? gstin;
  final String? phone;
  final String? email;
  final String? addressLine;
  final String? city;
  final String? pincode;
  final String? state;
  final String? logoUrl;
  // Saved Windows printer names — surfaced here so print-flow callers
  // (print preview, save & print) can route directly without a fresh
  // myShopProvider lookup.
  final String? defaultPrinterName;
  final String? thermalPrinterName;
  const ShopInfo({
    required this.name,
    this.gstin,
    this.phone,
    this.email,
    this.addressLine,
    this.city,
    this.pincode,
    this.state,
    this.logoUrl,
    this.defaultPrinterName,
    this.thermalPrinterName,
  });
  factory ShopInfo.fromJson(Map<String, dynamic> j) => ShopInfo(
        name: j['name'] ?? '',
        gstin: j['gstin'] as String?,
        phone: j['ownerPhone'] as String?,
        email: j['ownerEmail'] as String?,
        addressLine: j['addressLine'] as String?,
        city: j['city'] as String?,
        pincode: j['pincode'] as String?,
        state: j['state'] as String?,
        logoUrl: j['logoUrl'] as String?,
        defaultPrinterName: j['defaultPrinterName'] as String?,
        thermalPrinterName: j['thermalPrinterName'] as String?,
      );

  String get addressOneLine {
    final parts = <String>[
      if (addressLine?.isNotEmpty == true) addressLine!,
      if (city?.isNotEmpty == true) city!,
      if (state?.isNotEmpty == true) state!,
      if (pincode?.isNotEmpty == true) pincode!,
    ];
    return parts.join(', ');
  }
}

class BranchInfo {
  final String name;
  final String? code;
  final String? address;
  final String? phone;
  const BranchInfo(
      {required this.name, this.code, this.address, this.phone});
  factory BranchInfo.fromJson(Map<String, dynamic> j) => BranchInfo(
        name: j['name'] ?? '',
        code: j['code'] as String?,
        address: j['address'] as String?,
        phone: j['phone'] as String?,
      );
}

class InvoiceInfo {
  final String invoiceNo;
  final DateTime issuedAt;
  final double subtotal;
  final double discount;
  final double cgst;
  final double sgst;
  final double igst;
  final double roundOff;
  final double total;
  final double amountPaid;
  final String paymentMode;
  final String status;
  final String? notes;
  const InvoiceInfo({
    required this.invoiceNo,
    required this.issuedAt,
    required this.subtotal,
    required this.discount,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.roundOff,
    required this.total,
    required this.amountPaid,
    required this.paymentMode,
    required this.status,
    this.notes,
  });
  factory InvoiceInfo.fromJson(Map<String, dynamic> j) {
    final issued = j['issuedAt'] as String?;
    return InvoiceInfo(
      invoiceNo: (j['invoiceNo'] as String?) ?? '',
      issuedAt: issued != null ? DateTime.parse(issued) : DateTime.now(),
      subtotal: _num(j['subtotal']),
      discount: _num(j['discount']),
      cgst: _num(j['cgst']),
      sgst: _num(j['sgst']),
      igst: _num(j['igst']),
      roundOff: _num(j['roundOff']),
      total: _num(j['total']),
      amountPaid: _num(j['amountPaid']),
      paymentMode: (j['paymentMode'] as String?) ?? 'CASH',
      status: (j['status'] as String?) ?? 'PAID',
      notes: j['notes'] as String?,
    );
  }

  double get balance => total - amountPaid;
  double get totalTax => cgst + sgst + igst;
}

class LineInfo {
  final String description;
  final double qty;
  final double unitPrice;
  final double discount;
  final double taxRatePct;
  final String? hsnCode;
  final String? imei;
  /// Warranty offered with this line, in months. NULL = no warranty.
  final int? warrantyMonths;
  const LineInfo({
    required this.description,
    required this.qty,
    required this.unitPrice,
    required this.discount,
    required this.taxRatePct,
    this.hsnCode,
    this.imei,
    this.warrantyMonths,
  });
  factory LineInfo.fromJson(Map<String, dynamic> j) {
    final p = (j['product'] as Map?)?.cast<String, dynamic>();
    final desc = (j['description'] as String?) ?? p?['name'] as String? ?? '';
    return LineInfo(
      description: desc,
      qty: _num(j['quantity'] ?? 1),
      unitPrice: _num(j['unitPrice']),
      discount: _num(j['discount']),
      taxRatePct: _num(j['taxRatePct'] ?? p?['taxRatePct']),
      hsnCode: p?['hsnCode'] as String?,
      imei: j['imei'] as String?,
      warrantyMonths: (j['warrantyMonths'] as num?)?.toInt() ??
          (p?['warrantyMonths'] as num?)?.toInt(),
    );
  }
  double get net => (qty * unitPrice) - discount;
  double get tax => (net * taxRatePct) / 100;
  double get total => net + tax;

  /// "1 year warranty" / "6 months warranty" — null if no warranty.
  String? get warrantyLabel {
    final m = warrantyMonths;
    if (m == null || m <= 0) return null;
    if (m % 12 == 0) {
      final y = m ~/ 12;
      return y == 1 ? '1 year warranty' : '$y year warranty';
    }
    return m == 1 ? '1 month warranty' : '$m months warranty';
  }
}

class CustomerInfo {
  final String name;
  final String? phone;
  final String? gstin;
  final String? address;
  const CustomerInfo(
      {required this.name, this.phone, this.gstin, this.address});
  factory CustomerInfo.fromJson(Map<String, dynamic> j) => CustomerInfo(
        name: j['name'] ?? '',
        phone: j['phone'] as String?,
        gstin: j['gstin'] as String?,
        address: j['address'] as String?,
      );
}

class PaymentInfo {
  final String mode;
  final double amount;
  final DateTime receivedAt;
  const PaymentInfo({
    required this.mode,
    required this.amount,
    required this.receivedAt,
  });
  factory PaymentInfo.fromJson(Map<String, dynamic> j) {
    // Server returns `paidAt` on Invoice.Payment rows; older seed data and
    // some other endpoints used `receivedAt` — accept either, fall back to
    // now() so the print pipeline never crashes on a stray row.
    final raw = (j['paidAt'] ?? j['receivedAt']) as String?;
    return PaymentInfo(
      mode: (j['mode'] as String?) ?? 'CASH',
      amount: _num(j['amount']),
      receivedAt: raw != null ? DateTime.parse(raw) : DateTime.now(),
    );
  }
}

double _num(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}
