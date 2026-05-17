import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class InvoiceSummary {
  final String id;
  final String invoiceNo;
  final String status;
  final String paymentMode;
  final double subtotal;
  final double total;
  final double amountPaid;
  final DateTime issuedAt;
  final String? customerId;
  final String? customerName;
  final String? customerPhone;
  final String? customerNameCache;
  final String? branchCode;
  final String? branchName;

  const InvoiceSummary({
    required this.id,
    required this.invoiceNo,
    required this.status,
    required this.paymentMode,
    required this.subtotal,
    required this.total,
    required this.amountPaid,
    required this.issuedAt,
    this.customerId,
    this.customerName,
    this.customerPhone,
    this.customerNameCache,
    this.branchCode,
    this.branchName,
  });

  factory InvoiceSummary.fromJson(Map<String, dynamic> j) {
    final c = j['customer'] as Map?;
    final b = j['branch'] as Map?;
    return InvoiceSummary(
      id: j['id'] as String,
      invoiceNo: j['invoiceNo'] as String,
      status: j['status'] as String,
      paymentMode: j['paymentMode'] as String,
      subtotal: double.tryParse('${j['subtotal']}') ?? 0,
      total: double.tryParse('${j['total']}') ?? 0,
      amountPaid: double.tryParse('${j['amountPaid']}') ?? 0,
      issuedAt: DateTime.parse(j['issuedAt'] as String),
      customerId: c?['id'] as String?,
      customerName: c?['name'] as String?,
      customerPhone: c?['phone'] as String?,
      customerNameCache: j['customerNameCache'] as String?,
      branchCode: b?['code'] as String?,
      branchName: b?['name'] as String?,
    );
  }

  String get displayCustomer {
    if (customerName != null) return customerName!;
    if (customerNameCache != null && customerNameCache!.isNotEmpty) {
      return customerNameCache!;
    }
    return 'Walk-in customer';
  }

  double get balance => (total - amountPaid).clamp(0, double.infinity);
}

class InvoiceLine {
  final String id;
  final String description;
  final String? hsnCode;
  final double quantity;
  final double unitPrice;
  final double discount;
  final double taxRatePct;
  final double taxAmount;
  final double lineTotal;
  final String? productName;
  final String? productBrand;

  const InvoiceLine({
    required this.id,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.discount,
    required this.taxRatePct,
    required this.taxAmount,
    required this.lineTotal,
    this.hsnCode,
    this.productName,
    this.productBrand,
  });

  factory InvoiceLine.fromJson(Map<String, dynamic> j) {
    final p = j['product'] as Map?;
    return InvoiceLine(
      id: j['id'] as String,
      description: j['description'] as String,
      hsnCode: j['hsnCode'] as String?,
      quantity: double.tryParse('${j['quantity']}') ?? 1,
      unitPrice: double.tryParse('${j['unitPrice']}') ?? 0,
      discount: double.tryParse('${j['discount']}') ?? 0,
      taxRatePct: double.tryParse('${j['taxRatePct']}') ?? 0,
      taxAmount: double.tryParse('${j['taxAmount']}') ?? 0,
      lineTotal: double.tryParse('${j['lineTotal']}') ?? 0,
      productName: p?['name'] as String?,
      productBrand: p?['brand'] as String?,
    );
  }
}

class InvoicePayment {
  final String id;
  final double amount;
  final String mode;
  final String? reference;
  final DateTime paidAt;
  const InvoicePayment({
    required this.id,
    required this.amount,
    required this.mode,
    required this.paidAt,
    this.reference,
  });
  factory InvoicePayment.fromJson(Map<String, dynamic> j) => InvoicePayment(
        id: j['id'] as String,
        amount: double.tryParse('${j['amount']}') ?? 0,
        mode: j['mode'] as String,
        reference: j['reference'] as String?,
        paidAt: DateTime.parse(j['paidAt'] as String),
      );
}

class InvoiceFull {
  final InvoiceSummary summary;
  final String? customerAddress;
  final String? customerCity;
  final String? customerGstin;
  final double discount;
  final double cgst;
  final double sgst;
  final double igst;
  final double roundOff;
  final String? notes;
  final String? createdByName;
  final int? fyStart;
  final int? seqNumber;
  final List<InvoiceLine> lines;
  final List<InvoicePayment> payments;

  const InvoiceFull({
    required this.summary,
    required this.discount,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.roundOff,
    required this.lines,
    required this.payments,
    this.customerAddress,
    this.customerCity,
    this.customerGstin,
    this.notes,
    this.createdByName,
    this.fyStart,
    this.seqNumber,
  });

  factory InvoiceFull.fromJson(Map<String, dynamic> j) {
    final c = j['customer'] as Map?;
    final creator = j['createdBy'] as Map?;
    return InvoiceFull(
      summary: InvoiceSummary.fromJson(j),
      customerAddress: c?['address'] as String?,
      customerCity: c?['city'] as String?,
      customerGstin: c?['gstin'] as String?,
      discount: double.tryParse('${j['discount']}') ?? 0,
      cgst: double.tryParse('${j['cgst']}') ?? 0,
      sgst: double.tryParse('${j['sgst']}') ?? 0,
      igst: double.tryParse('${j['igst']}') ?? 0,
      roundOff: double.tryParse('${j['roundOff']}') ?? 0,
      notes: j['notes'] as String?,
      createdByName: creator?['name'] as String?,
      fyStart: j['fyStart'] as int?,
      seqNumber: j['seqNumber'] as int?,
      lines: ((j['lines'] as List?) ?? [])
          .map((x) => InvoiceLine.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
      payments: ((j['payments'] as List?) ?? [])
          .map((x) =>
              InvoicePayment.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }
}

class InvoicesApi {
  final Dio _dio;
  InvoicesApi(this._dio);

  Future<List<InvoiceSummary>> list({
    String? q,
    String? status,
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _dio.get('/invoices', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
      if (status != null && status != 'ALL') 'status': status,
      if (from != null) 'from': from.toIso8601String(),
      if (to != null) 'to': to.toIso8601String(),
    });
    return (res.data['invoices'] as List)
        .map((x) => InvoiceSummary.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<InvoiceFull> get(String id) async {
    final res = await _dio.get('/invoices/$id');
    return InvoiceFull.fromJson(
        (res.data['invoice'] as Map).cast<String, dynamic>());
  }

  /// Raw JSON of an invoice — used by the print module which needs the
  /// full server-side payload (lines, branch, customer) to render PDFs.
  Future<Map<String, dynamic>> getRaw(String id) async {
    final res = await _dio.get('/invoices/$id');
    return (res.data['invoice'] as Map).cast<String, dynamic>();
  }

  /// Voids an invoice. Server flips status → CANCELLED, restores stock,
  /// and writes an ALERT entry to the activity log with the supplied
  /// reason. Caller needs `invoice.void` permission.
  Future<void> voidInvoice(String id, {required String reason}) async {
    await _dio.post('/invoices/$id/void', data: {'reason': reason});
  }
}

final invoicesApiProvider =
    Provider<InvoicesApi>((ref) => InvoicesApi(ref.read(dioProvider)));

class InvoicesQuery {
  final String? search;
  final String status;
  const InvoicesQuery({this.search, this.status = 'ALL'});
  @override
  bool operator ==(Object other) =>
      other is InvoicesQuery &&
      other.search == search &&
      other.status == status;
  @override
  int get hashCode => Object.hash(search, status);
}

final invoicesListProvider =
    FutureProvider.family<List<InvoiceSummary>, InvoicesQuery>(
        (ref, q) async {
  return ref.read(invoicesApiProvider).list(q: q.search, status: q.status);
});

final invoiceDetailProvider =
    FutureProvider.family<InvoiceFull, String>((ref, id) async {
  return ref.read(invoicesApiProvider).get(id);
});
