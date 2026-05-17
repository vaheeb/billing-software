import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

/// Lookup result when finding the original invoice for a return.
class ReturnableInvoice {
  final String id;
  final String invoiceNo;
  final double total;
  final double amountPaid;
  final String status;
  final DateTime issuedAt;
  final String? customerName;
  final String? customerPhone;

  const ReturnableInvoice({
    required this.id,
    required this.invoiceNo,
    required this.total,
    required this.amountPaid,
    required this.status,
    required this.issuedAt,
    this.customerName,
    this.customerPhone,
  });

  factory ReturnableInvoice.fromJson(Map<String, dynamic> j) {
    final c = j['customer'] as Map?;
    return ReturnableInvoice(
      id: j['id'] as String,
      invoiceNo: j['invoiceNo'] as String,
      total: double.tryParse('${j['total']}') ?? 0,
      amountPaid: double.tryParse('${j['amountPaid']}') ?? 0,
      status: j['status'] as String,
      issuedAt: DateTime.parse(j['issuedAt'] as String),
      customerName: (c?['name'] as String?) ??
          (j['customerNameCache'] as String?),
      customerPhone: c?['phone'] as String?,
    );
  }

  String get displayCustomer =>
      customerName ?? 'Walk-in customer';
}

/// One returnable line in the original invoice.
class ReturnableLine {
  final String id; // InvoiceLine.id
  final String description;
  final String? phoneItemId;
  final String? imei;
  final double soldQty;
  final double returnedQty;
  final double remainingQty;
  final double refundPerUnit;

  const ReturnableLine({
    required this.id,
    required this.description,
    required this.soldQty,
    required this.returnedQty,
    required this.remainingQty,
    required this.refundPerUnit,
    this.phoneItemId,
    this.imei,
  });

  factory ReturnableLine.fromJson(Map<String, dynamic> j) => ReturnableLine(
        id: j['id'] as String,
        description: j['description'] as String? ?? '',
        phoneItemId: j['phoneItemId'] as String?,
        imei: null, // not exposed by /returnable yet — filled if needed
        soldQty: double.tryParse('${j['soldQty']}') ?? 0,
        returnedQty: double.tryParse('${j['returnedQty']}') ?? 0,
        remainingQty: double.tryParse('${j['remainingQty']}') ?? 0,
        refundPerUnit: double.tryParse('${j['refundPerUnit']}') ?? 0,
      );

  bool get isSerialized => phoneItemId != null;
}

class ReturnableInvoiceDetail {
  final ReturnableInvoice invoice;
  final List<ReturnableLine> lines;
  const ReturnableInvoiceDetail({required this.invoice, required this.lines});
}

/// A single SalesReturn row in the list view.
class SalesReturnSummary {
  final String id;
  final String returnNo;
  final DateTime createdAt;
  final double totalRefund;
  final String refundMode;
  final String reason;
  final String? notes;
  final int itemCount;
  // Original invoice
  final String invoiceId;
  final String invoiceNo;
  // Customer
  final String? customerName;
  final String? customerPhone;
  final String? customerNameCache;

  const SalesReturnSummary({
    required this.id,
    required this.returnNo,
    required this.createdAt,
    required this.totalRefund,
    required this.refundMode,
    required this.reason,
    required this.itemCount,
    required this.invoiceId,
    required this.invoiceNo,
    this.notes,
    this.customerName,
    this.customerPhone,
    this.customerNameCache,
  });

  factory SalesReturnSummary.fromJson(Map<String, dynamic> j) {
    final inv = (j['invoice'] as Map).cast<String, dynamic>();
    final c = j['customer'] as Map?;
    final items = j['items'] as List? ?? const [];
    return SalesReturnSummary(
      id: j['id'] as String,
      returnNo: j['returnNo'] as String,
      createdAt: DateTime.parse(j['createdAt'] as String),
      totalRefund: double.tryParse('${j['totalRefund']}') ?? 0,
      refundMode: j['refundMode'] as String? ?? 'CASH',
      reason: j['reason'] as String? ?? 'OTHER',
      notes: j['notes'] as String?,
      itemCount: items.length,
      invoiceId: inv['id'] as String,
      invoiceNo: inv['invoiceNo'] as String,
      customerName: c?['name'] as String?,
      customerPhone: c?['phone'] as String?,
      customerNameCache: j['customerNameCache'] as String?,
    );
  }

  String get displayCustomer {
    if (customerName != null) return customerName!;
    if (customerNameCache != null && customerNameCache!.isNotEmpty) {
      return customerNameCache!;
    }
    return 'Walk-in customer';
  }
}

class ReturnsApi {
  final Dio _dio;
  ReturnsApi(this._dio);

  Future<List<SalesReturnSummary>> list({String? q}) async {
    final res = await _dio.get('/returns', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
    });
    return (res.data['returns'] as List)
        .map((x) =>
            SalesReturnSummary.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<ReturnableInvoice>> lookupInvoices(String q) async {
    final res = await _dio.get('/returns/lookup-invoice',
        queryParameters: {'q': q});
    return (res.data['invoices'] as List)
        .map((x) =>
            ReturnableInvoice.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<ReturnableInvoiceDetail> getReturnable(String invoiceId) async {
    final res = await _dio.get('/invoices/$invoiceId/returnable');
    final inv = (res.data['invoice'] as Map).cast<String, dynamic>();
    final lines = (res.data['lines'] as List)
        .map((x) =>
            ReturnableLine.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
    return ReturnableInvoiceDetail(
      invoice: ReturnableInvoice.fromJson(inv),
      lines: lines,
    );
  }

  Future<void> create(Map<String, dynamic> body) async {
    await _dio.post('/returns', data: body);
  }
}

final returnsApiProvider =
    Provider<ReturnsApi>((ref) => ReturnsApi(ref.read(dioProvider)));

final returnsListProvider =
    FutureProvider.family<List<SalesReturnSummary>, String?>((ref, q) async {
  return ref.read(returnsApiProvider).list(q: q);
});
