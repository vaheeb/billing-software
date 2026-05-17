import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class SupplierTotals {
  final int purchaseCount;
  final double purchased;
  final double paid;
  final double openingBalance;
  final double balance;
  const SupplierTotals({
    required this.purchaseCount,
    required this.purchased,
    required this.paid,
    required this.openingBalance,
    required this.balance,
  });
  factory SupplierTotals.fromJson(Map<String, dynamic> j) => SupplierTotals(
        purchaseCount: (j['purchaseCount'] as int?) ?? 0,
        purchased: double.tryParse('${j['purchased'] ?? 0}') ?? 0,
        paid: double.tryParse('${j['paid'] ?? 0}') ?? 0,
        openingBalance:
            double.tryParse('${j['openingBalance'] ?? 0}') ?? 0,
        balance: double.tryParse('${j['balance'] ?? 0}') ?? 0,
      );
}

class Supplier {
  final String id;
  final String name;
  final String? contactName;
  final String? phone;
  final String? email;
  final String? address;
  final String? city;
  final String? gstin;
  final String? category;
  final String? notes;
  final bool active;
  final double openingBalance;
  final SupplierTotals? totals;

  const Supplier({
    required this.id,
    required this.name,
    required this.active,
    required this.openingBalance,
    this.contactName,
    this.phone,
    this.email,
    this.address,
    this.city,
    this.gstin,
    this.category,
    this.notes,
    this.totals,
  });

  factory Supplier.fromJson(Map<String, dynamic> j) {
    final t = j['totals'];
    return Supplier(
      id: j['id'] as String,
      name: j['name'] as String,
      contactName: j['contactName'] as String?,
      phone: j['phone'] as String?,
      email: j['email'] as String?,
      address: j['address'] as String?,
      city: j['city'] as String?,
      gstin: j['gstin'] as String?,
      category: j['category'] as String?,
      notes: j['notes'] as String?,
      active: (j['active'] as bool?) ?? true,
      openingBalance:
          double.tryParse('${j['openingBalance'] ?? 0}') ?? 0,
      totals: t is Map
          ? SupplierTotals.fromJson(t.cast<String, dynamic>())
          : null,
    );
  }
}

class PurchaseItemInput {
  final String description;
  final double quantity;
  final double unitCost;
  final String? productId;
  final String? notes;
  PurchaseItemInput({
    required this.description,
    required this.quantity,
    required this.unitCost,
    this.productId,
    this.notes,
  });
  Map<String, dynamic> toJson() => {
        'description': description,
        'quantity': quantity,
        'unitCost': unitCost,
        if (productId != null) 'productId': productId,
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
      };
  double get lineTotal => quantity * unitCost;
}

class CreatePurchaseRequest {
  final String supplierId;
  final String? supplierInvoiceNo;
  final DateTime? supplierInvoiceDate;
  final List<PurchaseItemInput> items;
  final double taxAmount;
  final double discount;
  final double? amountPaidNow;
  final String? paymentMode;
  final String? notes;
  /// Auto-log the advance/initial payment as an Expense (category="Purchase").
  final bool recordAsExpense;
  CreatePurchaseRequest({
    required this.supplierId,
    required this.items,
    this.supplierInvoiceNo,
    this.supplierInvoiceDate,
    this.taxAmount = 0,
    this.discount = 0,
    this.amountPaidNow,
    this.paymentMode,
    this.notes,
    this.recordAsExpense = false,
  });
  Map<String, dynamic> toJson() => {
        'supplierId': supplierId,
        if (supplierInvoiceNo != null && supplierInvoiceNo!.isNotEmpty)
          'supplierInvoiceNo': supplierInvoiceNo,
        if (supplierInvoiceDate != null)
          'supplierInvoiceDate':
              supplierInvoiceDate!.toIso8601String().split('T').first,
        'items': items.map((i) => i.toJson()).toList(),
        'taxAmount': taxAmount,
        'discount': discount,
        if (amountPaidNow != null && amountPaidNow! > 0)
          'amountPaidNow': amountPaidNow,
        if (paymentMode != null) 'paymentMode': paymentMode,
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
        'recordAsExpense': recordAsExpense,
      };
}

class LedgerEvent {
  final String kind; // opening/purchase/payment
  final DateTime date;
  final double amount;
  final double runningBalance;
  final Map<String, dynamic>? data;

  const LedgerEvent({
    required this.kind,
    required this.date,
    required this.amount,
    required this.runningBalance,
    this.data,
  });

  factory LedgerEvent.fromJson(Map<String, dynamic> j) => LedgerEvent(
        kind: j['kind'] as String,
        date: DateTime.parse(j['date'] as String),
        amount: double.tryParse('${j['amount']}') ?? 0,
        runningBalance:
            double.tryParse('${j['runningBalance']}') ?? 0,
        data: j['data'] is Map
            ? (j['data'] as Map).cast<String, dynamic>()
            : null,
      );
}

class SupplierLedger {
  final Supplier supplier;
  final List<LedgerEvent> events;
  final SupplierTotals totals;
  const SupplierLedger({
    required this.supplier,
    required this.events,
    required this.totals,
  });
}

class RecordPaymentRequest {
  final String supplierId;
  final String? purchaseId;
  final double amount;
  final String mode;
  final String? reference;
  final String? notes;
  /// Auto-log this payment as an Expense (category="Purchase").
  final bool recordAsExpense;
  RecordPaymentRequest({
    required this.supplierId,
    required this.amount,
    required this.mode,
    this.purchaseId,
    this.reference,
    this.notes,
    this.recordAsExpense = false,
  });
  Map<String, dynamic> toJson() => {
        'supplierId': supplierId,
        if (purchaseId != null) 'purchaseId': purchaseId,
        'amount': amount,
        'mode': mode,
        if (reference != null && reference!.isNotEmpty)
          'reference': reference,
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
        'recordAsExpense': recordAsExpense,
      };
}

class SuppliersApi {
  final Dio _dio;
  SuppliersApi(this._dio);

  Future<List<Supplier>> list({String? search}) async {
    final res = await _dio.get('/suppliers', queryParameters: {
      if (search != null && search.isNotEmpty) 'q': search,
    });
    return (res.data['suppliers'] as List)
        .map((x) => Supplier.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<Supplier> create(Map<String, dynamic> body) async {
    final res = await _dio.post('/suppliers', data: body);
    return Supplier.fromJson(
        (res.data['supplier'] as Map).cast<String, dynamic>());
  }

  Future<SupplierLedger> ledger(String id) async {
    final res = await _dio.get('/suppliers/$id/ledger');
    final data = res.data as Map;
    return SupplierLedger(
      supplier: Supplier.fromJson(
          (data['supplier'] as Map).cast<String, dynamic>()),
      events: ((data['ledger'] as List?) ?? [])
          .map((x) => LedgerEvent.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
      totals: SupplierTotals.fromJson(
          (data['totals'] as Map).cast<String, dynamic>()),
    );
  }

  Future<void> createPurchase(CreatePurchaseRequest req) async {
    await _dio.post('/purchases', data: req.toJson());
  }

  Future<void> recordPayment(RecordPaymentRequest req) async {
    await _dio.post('/supplier-payments', data: req.toJson());
  }
}

final suppliersApiProvider =
    Provider<SuppliersApi>((ref) => SuppliersApi(ref.read(dioProvider)));

final suppliersListProvider =
    FutureProvider.family<List<Supplier>, String?>((ref, q) async {
  return ref.read(suppliersApiProvider).list(search: q);
});

final supplierLedgerProvider =
    FutureProvider.family<SupplierLedger, String>((ref, id) async {
  return ref.read(suppliersApiProvider).ledger(id);
});
