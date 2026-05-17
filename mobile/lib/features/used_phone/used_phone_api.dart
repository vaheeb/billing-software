import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

/// Server-side `UsedIntakeTerm` enum mirror.
enum UsedIntakeTerm {
  immediateFull('IMMEDIATE_FULL', 'Pay full now',
      'Hand the seller all the money right now.'),
  partial('PARTIAL', 'Partial payment',
      'Pay some now, owe the rest. Settle later from the list.'),
  onResale('ON_RESALE', 'Pay after resale',
      'Pay the seller only once the shop sells the phone.');

  final String wire;
  final String label;
  final String description;
  const UsedIntakeTerm(this.wire, this.label, this.description);
  static UsedIntakeTerm fromWire(String? s) =>
      UsedIntakeTerm.values.firstWhere((e) => e.wire == s,
          orElse: () => UsedIntakeTerm.immediateFull);
}

enum UsedIntakeStatus {
  open('OPEN', 'Open'),
  settled('SETTLED', 'Settled'),
  cancelled('CANCELLED', 'Cancelled');

  final String wire;
  final String label;
  const UsedIntakeStatus(this.wire, this.label);
  static UsedIntakeStatus fromWire(String? s) =>
      UsedIntakeStatus.values.firstWhere((e) => e.wire == s,
          orElse: () => UsedIntakeStatus.open);
}

class UsedPhonePayment {
  final String id;
  final double amount;
  final String mode;
  final String? reference;
  final String? notes;
  final DateTime paidAt;
  final String? paidByName;
  const UsedPhonePayment({
    required this.id,
    required this.amount,
    required this.mode,
    required this.paidAt,
    this.reference,
    this.notes,
    this.paidByName,
  });
  factory UsedPhonePayment.fromJson(Map<String, dynamic> j) {
    final pb = j['paidBy'] as Map?;
    return UsedPhonePayment(
      id: j['id'] as String,
      amount: double.tryParse('${j['amount']}') ?? 0,
      mode: j['mode'] as String? ?? 'CASH',
      reference: j['reference'] as String?,
      notes: j['notes'] as String?,
      paidAt: DateTime.parse(j['paidAt'] as String),
      paidByName: pb?['name'] as String?,
    );
  }
}

class UsedPhoneIntake {
  final String id;
  final String intakeNo;
  final DateTime createdAt;
  final String sellerName;
  final String sellerPhone;
  final String? customerId;
  final String brand;
  final String model;
  final String? imei1;
  final String? imei2;
  final String? color;
  final int? storageGb;
  final String condition;
  final String? notes;
  final double agreedPrice;
  final double amountPaid;
  final UsedIntakeTerm term;
  final UsedIntakeStatus status;
  // Linked PhoneItem (read-only here)
  final String? phoneItemId;
  final String? phoneItemStatus;
  final String? soldInvoiceId;
  // Branch
  final String branchName;
  final String branchCode;
  final List<UsedPhonePayment> payments;

  const UsedPhoneIntake({
    required this.id,
    required this.intakeNo,
    required this.createdAt,
    required this.sellerName,
    required this.sellerPhone,
    required this.brand,
    required this.model,
    required this.condition,
    required this.agreedPrice,
    required this.amountPaid,
    required this.term,
    required this.status,
    required this.branchName,
    required this.branchCode,
    this.customerId,
    this.imei1,
    this.imei2,
    this.color,
    this.storageGb,
    this.notes,
    this.phoneItemId,
    this.phoneItemStatus,
    this.soldInvoiceId,
    this.payments = const [],
  });

  double get balance =>
      (agreedPrice - amountPaid).clamp(0, double.infinity);
  bool get fullyPaid => balance <= 0.005;
  bool get isResold =>
      phoneItemStatus == 'SOLD' && soldInvoiceId != null;

  factory UsedPhoneIntake.fromJson(Map<String, dynamic> j) {
    final p = j['phoneItem'] as Map?;
    final br = j['branch'] as Map?;
    final pays = (j['payments'] as List?) ?? const [];
    return UsedPhoneIntake(
      id: j['id'] as String,
      intakeNo: j['intakeNo'] as String,
      createdAt: DateTime.parse(j['createdAt'] as String),
      sellerName: j['sellerName'] as String,
      sellerPhone: j['sellerPhone'] as String,
      customerId: j['customerId'] as String?,
      brand: j['brand'] as String,
      model: j['model'] as String,
      imei1: j['imei1'] as String?,
      imei2: j['imei2'] as String?,
      color: j['color'] as String?,
      storageGb: (j['storageGb'] as num?)?.toInt(),
      condition: j['condition'] as String? ?? 'USED',
      notes: j['notes'] as String?,
      agreedPrice: double.tryParse('${j['agreedPrice']}') ?? 0,
      amountPaid: double.tryParse('${j['amountPaid']}') ?? 0,
      term: UsedIntakeTerm.fromWire(j['term'] as String?),
      status: UsedIntakeStatus.fromWire(j['status'] as String?),
      phoneItemId: p?['id'] as String?,
      phoneItemStatus: p?['status'] as String?,
      soldInvoiceId: p?['soldInvoiceId'] as String?,
      branchName: br?['name'] as String? ?? '',
      branchCode: br?['code'] as String? ?? '',
      payments: pays
          .map((x) =>
              UsedPhonePayment.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }
}

class UsedPhoneApi {
  final Dio _dio;
  UsedPhoneApi(this._dio);

  Future<List<UsedPhoneIntake>> list({String? q, String? status}) async {
    final res = await _dio.get('/used-intakes', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
      if (status != null && status != 'ALL') 'status': status,
    });
    return (res.data['intakes'] as List)
        .map(
            (x) => UsedPhoneIntake.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<UsedPhoneIntake> get(String id) async {
    final res = await _dio.get('/used-intakes/$id');
    return UsedPhoneIntake.fromJson(
        (res.data['intake'] as Map).cast<String, dynamic>());
  }

  Future<UsedPhoneIntake> create(Map<String, dynamic> body) async {
    final res = await _dio.post('/used-intakes', data: body);
    return UsedPhoneIntake.fromJson(
        (res.data['intake'] as Map).cast<String, dynamic>());
  }

  Future<UsedPhoneIntake> recordPayment(
      String id, Map<String, dynamic> body) async {
    final res = await _dio.post('/used-intakes/$id/pay', data: body);
    return UsedPhoneIntake.fromJson(
        (res.data['intake'] as Map).cast<String, dynamic>());
  }

  Future<void> cancel(String id) async {
    await _dio.post('/used-intakes/$id/cancel');
  }
}

final usedPhoneApiProvider =
    Provider<UsedPhoneApi>((ref) => UsedPhoneApi(ref.read(dioProvider)));

class UsedPhoneQuery {
  final String? q;
  final String status; // ALL | OPEN | SETTLED | CANCELLED
  const UsedPhoneQuery({this.q, this.status = 'ALL'});
  @override
  bool operator ==(Object other) =>
      other is UsedPhoneQuery && other.q == q && other.status == status;
  @override
  int get hashCode => Object.hash(q, status);
}

final usedPhoneListProvider =
    FutureProvider.family<List<UsedPhoneIntake>, UsedPhoneQuery>(
        (ref, query) async {
  return ref.read(usedPhoneApiProvider).list(q: query.q, status: query.status);
});
