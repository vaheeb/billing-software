import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class BillProduct {
  final String id;
  final String sku;
  final String name;
  final String? brand;
  final String? model;
  final String category;
  final String? barcode;
  final String? hsnCode;
  final bool isSerialized;
  final double unitPrice;
  final double? wholesalePrice;
  final double taxRatePct;
  final int inStock;
  final int? warrantyMonths;

  const BillProduct({
    required this.id,
    required this.sku,
    required this.name,
    required this.category,
    required this.isSerialized,
    required this.unitPrice,
    required this.taxRatePct,
    required this.inStock,
    this.brand,
    this.model,
    this.barcode,
    this.hsnCode,
    this.wholesalePrice,
    this.warrantyMonths,
  });

  factory BillProduct.fromJson(Map<String, dynamic> j) => BillProduct(
        id: j['id'] as String,
        sku: j['sku'] as String,
        name: j['name'] as String,
        brand: j['brand'] as String?,
        model: j['model'] as String?,
        category: j['category'] as String,
        barcode: j['barcode'] as String?,
        hsnCode: j['hsnCode'] as String?,
        isSerialized: (j['isSerialized'] as bool?) ?? false,
        unitPrice: double.tryParse('${j['unitPrice']}') ?? 0,
        wholesalePrice: j['wholesalePrice'] != null
            ? double.tryParse('${j['wholesalePrice']}')
            : null,
        taxRatePct: double.tryParse('${j['taxRatePct'] ?? 0}') ?? 0,
        inStock: (j['inStock'] as int?) ?? 0,
        warrantyMonths: (j['warrantyMonths'] as num?)?.toInt(),
      );

  /// Returns price for the given tier, falling back to unitPrice if wholesale missing.
  double priceFor(String tier) {
    if (tier == 'WHOLESALE' && wholesalePrice != null) {
      return wholesalePrice!;
    }
    return unitPrice;
  }
}

class PhoneUnit {
  final String id;
  final String? imei1;
  final String? imei2;
  final String? serialNo;
  final String? color;
  final int? storageGb;
  final int? ramGb;
  final String condition;
  const PhoneUnit({
    required this.id,
    required this.condition,
    this.imei1,
    this.imei2,
    this.serialNo,
    this.color,
    this.storageGb,
    this.ramGb,
  });
  factory PhoneUnit.fromJson(Map<String, dynamic> j) => PhoneUnit(
        id: j['id'] as String,
        imei1: j['imei1'] as String?,
        imei2: j['imei2'] as String?,
        serialNo: j['serialNo'] as String?,
        color: j['color'] as String?,
        storageGb: j['storageGb'] as int?,
        ramGb: j['ramGb'] as int?,
        condition: j['condition'] as String? ?? 'NEW',
      );
  String get identifier => imei1 ?? serialNo ?? '—';
}

class BillCustomer {
  final String id;
  final String name;
  final String phone;
  final String? email;
  final String? gstin;
  final String? city;
  const BillCustomer({
    required this.id,
    required this.name,
    required this.phone,
    this.email,
    this.gstin,
    this.city,
  });
  factory BillCustomer.fromJson(Map<String, dynamic> j) => BillCustomer(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String,
        email: j['email'] as String?,
        gstin: j['gstin'] as String?,
        city: j['city'] as String?,
      );
}

class InvoiceCreated {
  final String id;
  final String invoiceNo;
  final double total;
  final double amountPaid;
  final String status;
  const InvoiceCreated({
    required this.id,
    required this.invoiceNo,
    required this.total,
    required this.amountPaid,
    required this.status,
  });
  factory InvoiceCreated.fromJson(Map<String, dynamic> j) => InvoiceCreated(
        id: j['id'] as String,
        invoiceNo: j['invoiceNo'] as String,
        total: double.tryParse('${j['total']}') ?? 0,
        amountPaid: double.tryParse('${j['amountPaid']}') ?? 0,
        status: j['status'] as String,
      );
}

class BillingApi {
  final Dio _dio;
  BillingApi(this._dio);

  Future<List<BillProduct>> products({String? q, String? category}) async {
    final res = await _dio.get('/products', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
      'category': ?category,
    });
    return (res.data['products'] as List)
        .map((x) => BillProduct.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<PhoneUnit>> units(String productId) async {
    final res = await _dio.get('/products/$productId/units');
    return ((res.data['units'] as List?) ?? [])
        .map((x) => PhoneUnit.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<BillCustomer>> customers({String? q}) async {
    final res = await _dio.get('/customers', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
    });
    return (res.data['customers'] as List)
        .map((x) => BillCustomer.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<BillCustomer> createCustomer({
    required String name,
    required String phone,
    String? email,
    String? city,
    String? gstin,
  }) async {
    final res = await _dio.post('/customers', data: {
      'name': name,
      'phone': phone,
      if (email != null && email.isNotEmpty) 'email': email,
      if (city != null && city.isNotEmpty) 'city': city,
      if (gstin != null && gstin.isNotEmpty) 'gstin': gstin,
    });
    return BillCustomer.fromJson(
        (res.data['customer'] as Map).cast<String, dynamic>());
  }

  Future<InvoiceCreated> createInvoice(Map<String, dynamic> body) async {
    final res = await _dio.post('/invoices', data: body);
    return InvoiceCreated.fromJson(
        (res.data['invoice'] as Map).cast<String, dynamic>());
  }
}

final billingApiProvider =
    Provider<BillingApi>((ref) => BillingApi(ref.read(dioProvider)));
