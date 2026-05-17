import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class ExchangeSummary {
  final String id;
  final double priceDifference;
  final DateTime createdAt;
  final String oldBrand;
  final String oldModel;
  final String? oldImei1;
  final String oldCondition;
  final double oldValuation;
  // invoice
  final String invoiceId;
  final String invoiceNo;
  final double invoiceTotal;
  final double invoiceAmountPaid;
  final String invoiceStatus;
  final String? customerName;
  final String? customerPhone;
  final String? customerNameCache;
  // inbound phone summary
  final String? inboundImei;
  final String? inboundCondition;
  // refund (when shop paid customer back, optionally recorded as Expense)
  final double refundExpenseAmount;
  final bool hasRefundExpense;

  const ExchangeSummary({
    required this.id,
    required this.priceDifference,
    required this.createdAt,
    required this.oldBrand,
    required this.oldModel,
    required this.oldCondition,
    required this.oldValuation,
    required this.invoiceId,
    required this.invoiceNo,
    required this.invoiceTotal,
    required this.invoiceAmountPaid,
    required this.invoiceStatus,
    this.oldImei1,
    this.customerName,
    this.customerPhone,
    this.customerNameCache,
    this.inboundImei,
    this.inboundCondition,
    this.refundExpenseAmount = 0,
    this.hasRefundExpense = false,
  });

  factory ExchangeSummary.fromJson(Map<String, dynamic> j) {
    final inv = (j['invoice'] as Map).cast<String, dynamic>();
    final c = j['customer'] as Map?;
    final ib = j['inboundPhoneItem'] as Map?;
    return ExchangeSummary(
      id: j['id'] as String,
      priceDifference:
          double.tryParse('${j['priceDifference']}') ?? 0,
      createdAt: DateTime.parse(j['createdAt'] as String),
      oldBrand: j['oldBrand'] as String,
      oldModel: j['oldModel'] as String,
      oldImei1: j['oldImei1'] as String?,
      oldCondition: j['oldCondition'] as String? ?? 'USED',
      oldValuation: double.tryParse('${j['oldValuation']}') ?? 0,
      invoiceId: inv['id'] as String,
      invoiceNo: inv['invoiceNo'] as String,
      invoiceTotal: double.tryParse('${inv['total']}') ?? 0,
      invoiceAmountPaid: double.tryParse('${inv['amountPaid']}') ?? 0,
      invoiceStatus: inv['status'] as String,
      customerName: c?['name'] as String?,
      customerPhone: c?['phone'] as String?,
      customerNameCache: inv['customerNameCache'] as String?,
      inboundImei: ib?['imei1'] as String?,
      inboundCondition: ib?['condition'] as String?,
      refundExpenseAmount: j['refundExpense'] is Map
          ? (double.tryParse('${(j['refundExpense'] as Map)['amount']}') ?? 0)
          : 0,
      hasRefundExpense: j['refundExpense'] is Map,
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

class ExchangesApi {
  final Dio _dio;
  ExchangesApi(this._dio);

  Future<List<ExchangeSummary>> list({String? q}) async {
    final res = await _dio.get('/exchanges', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
    });
    return (res.data['exchanges'] as List)
        .map((x) =>
            ExchangeSummary.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> create(Map<String, dynamic> body) async {
    await _dio.post('/exchanges', data: body);
  }
}

final exchangesApiProvider =
    Provider<ExchangesApi>((ref) => ExchangesApi(ref.read(dioProvider)));

final exchangesListProvider =
    FutureProvider.family<List<ExchangeSummary>, String?>((ref, q) async {
  return ref.read(exchangesApiProvider).list(q: q);
});
