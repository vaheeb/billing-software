import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class CustomerTotals {
  final int invoiceCount;
  final double purchased;
  final double paid;
  final double outstanding;
  final DateTime? lastPurchaseAt;
  const CustomerTotals({
    required this.invoiceCount,
    required this.purchased,
    required this.paid,
    required this.outstanding,
    this.lastPurchaseAt,
  });
  factory CustomerTotals.fromJson(Map<String, dynamic> j) => CustomerTotals(
        invoiceCount: (j['invoiceCount'] as int?) ?? 0,
        purchased: double.tryParse('${j['purchased'] ?? 0}') ?? 0,
        paid: double.tryParse('${j['paid'] ?? 0}') ?? 0,
        outstanding: double.tryParse('${j['outstanding'] ?? 0}') ?? 0,
        lastPurchaseAt: j['lastPurchaseAt'] != null
            ? DateTime.parse(j['lastPurchaseAt'] as String)
            : null,
      );
}

class Customer {
  final String id;
  final String name;
  final String phone;
  final String? altPhone;
  final String? email;
  final String? gstin;
  final String? address;
  final String? city;
  final String? pincode;
  final String? notes;
  final DateTime createdAt;
  final CustomerTotals? totals;

  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    required this.createdAt,
    this.altPhone,
    this.email,
    this.gstin,
    this.address,
    this.city,
    this.pincode,
    this.notes,
    this.totals,
  });

  factory Customer.fromJson(Map<String, dynamic> j) {
    final t = j['totals'];
    return Customer(
      id: j['id'] as String,
      name: j['name'] as String,
      phone: j['phone'] as String,
      altPhone: j['altPhone'] as String?,
      email: j['email'] as String?,
      gstin: j['gstin'] as String?,
      address: j['address'] as String?,
      city: j['city'] as String?,
      pincode: j['pincode'] as String?,
      notes: j['notes'] as String?,
      createdAt: DateTime.parse(j['createdAt'] as String),
      totals: t is Map
          ? CustomerTotals.fromJson(t.cast<String, dynamic>())
          : null,
    );
  }
}

class CustomerInvoice {
  final String id;
  final String invoiceNo;
  final String status;
  final double total;
  final double amountPaid;
  final DateTime issuedAt;
  final String paymentMode;
  const CustomerInvoice({
    required this.id,
    required this.invoiceNo,
    required this.status,
    required this.total,
    required this.amountPaid,
    required this.issuedAt,
    required this.paymentMode,
  });
  factory CustomerInvoice.fromJson(Map<String, dynamic> j) => CustomerInvoice(
        id: j['id'] as String,
        invoiceNo: j['invoiceNo'] as String,
        status: j['status'] as String,
        total: double.tryParse('${j['total']}') ?? 0,
        amountPaid: double.tryParse('${j['amountPaid']}') ?? 0,
        issuedAt: DateTime.parse(j['issuedAt'] as String),
        paymentMode: j['paymentMode'] as String,
      );
  double get balance => (total - amountPaid).clamp(0, double.infinity);
}

class CustomerDetail {
  final Customer customer;
  final CustomerTotals totals;
  final List<CustomerInvoice> invoices;
  const CustomerDetail({
    required this.customer,
    required this.totals,
    required this.invoices,
  });
}

class CustomersApi {
  final Dio _dio;
  CustomersApi(this._dio);

  Future<List<Customer>> list({String? q}) async {
    final res = await _dio.get('/customers', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
    });
    return (res.data['customers'] as List)
        .map((x) => Customer.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<CustomerDetail> get(String id) async {
    final res = await _dio.get('/customers/$id');
    return CustomerDetail(
      customer: Customer.fromJson(
          (res.data['customer'] as Map).cast<String, dynamic>()),
      totals: CustomerTotals.fromJson(
          (res.data['totals'] as Map).cast<String, dynamic>()),
      invoices: ((res.data['invoices'] as List?) ?? [])
          .map(
              (x) => CustomerInvoice.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }

  Future<Customer> create(Map<String, dynamic> body) async {
    final res = await _dio.post('/customers', data: body);
    return Customer.fromJson(
        (res.data['customer'] as Map).cast<String, dynamic>());
  }

  Future<Customer> update(String id, Map<String, dynamic> patch) async {
    final res = await _dio.patch('/customers/$id', data: patch);
    return Customer.fromJson(
        (res.data['customer'] as Map).cast<String, dynamic>());
  }
}

final customersApiProvider =
    Provider<CustomersApi>((ref) => CustomersApi(ref.read(dioProvider)));

final customersListProvider =
    FutureProvider.family<List<Customer>, String?>((ref, q) async {
  return ref.read(customersApiProvider).list(q: q);
});

final customerDetailProvider =
    FutureProvider.family<CustomerDetail, String>((ref, id) async {
  return ref.read(customersApiProvider).get(id);
});
