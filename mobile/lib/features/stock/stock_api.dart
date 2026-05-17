import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class StockProduct {
  final String id;
  final String sku;
  final String name;
  final String? brand;
  final String? model;
  final String category;
  final String? hsnCode;
  final double taxRatePct;
  final double unitPrice;
  final double? wholesalePrice;
  final double? costPrice;
  final String? barcode;
  final bool isSerialized;
  final int? warrantyMonths;
  final bool active;
  final int inStock;

  const StockProduct({
    required this.id,
    required this.sku,
    required this.name,
    required this.category,
    required this.taxRatePct,
    required this.unitPrice,
    required this.isSerialized,
    required this.active,
    required this.inStock,
    this.brand,
    this.model,
    this.hsnCode,
    this.wholesalePrice,
    this.costPrice,
    this.barcode,
    this.warrantyMonths,
  });

  factory StockProduct.fromJson(Map<String, dynamic> j) => StockProduct(
        id: j['id'] as String,
        sku: j['sku'] as String,
        name: j['name'] as String,
        brand: j['brand'] as String?,
        model: j['model'] as String?,
        category: j['category'] as String,
        hsnCode: j['hsnCode'] as String?,
        taxRatePct: double.tryParse('${j['taxRatePct'] ?? 0}') ?? 0,
        unitPrice: double.tryParse('${j['unitPrice']}') ?? 0,
        wholesalePrice: j['wholesalePrice'] != null
            ? double.tryParse('${j['wholesalePrice']}')
            : null,
        costPrice: j['costPrice'] != null
            ? double.tryParse('${j['costPrice']}')
            : null,
        barcode: j['barcode'] as String?,
        isSerialized: (j['isSerialized'] as bool?) ?? false,
        warrantyMonths: (j['warrantyMonths'] as num?)?.toInt(),
        active: (j['active'] as bool?) ?? true,
        inStock: (j['inStock'] as int?) ?? 0,
      );
}

class StockUnit {
  final String id;
  final String? imei1;
  final String? imei2;
  final String? serialNo;
  final String? color;
  final int? storageGb;
  final int? ramGb;
  final String condition;
  final String status;
  final double? purchasePrice;
  final double? sellingPrice;
  final String? notes;
  final DateTime createdAt;

  const StockUnit({
    required this.id,
    required this.condition,
    required this.status,
    required this.createdAt,
    this.imei1,
    this.imei2,
    this.serialNo,
    this.color,
    this.storageGb,
    this.ramGb,
    this.purchasePrice,
    this.sellingPrice,
    this.notes,
  });

  factory StockUnit.fromJson(Map<String, dynamic> j) => StockUnit(
        id: j['id'] as String,
        imei1: j['imei1'] as String?,
        imei2: j['imei2'] as String?,
        serialNo: j['serialNo'] as String?,
        color: j['color'] as String?,
        storageGb: j['storageGb'] as int?,
        ramGb: j['ramGb'] as int?,
        condition: j['condition'] as String? ?? 'NEW',
        status: j['status'] as String? ?? 'IN_STOCK',
        purchasePrice: j['purchasePrice'] != null
            ? double.tryParse('${j['purchasePrice']}')
            : null,
        sellingPrice: j['sellingPrice'] != null
            ? double.tryParse('${j['sellingPrice']}')
            : null,
        notes: j['notes'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String),
      );

  String get identifier =>
      (imei1 != null && imei1!.isNotEmpty) ? imei1! : (serialNo ?? '—');
}

class BranchStockRow {
  final String id;
  final String branchId;
  final String branchName;
  final String branchCode;
  final int quantity;
  final int? reorderAt;
  const BranchStockRow({
    required this.id,
    required this.branchId,
    required this.branchName,
    required this.branchCode,
    required this.quantity,
    this.reorderAt,
  });
  factory BranchStockRow.fromJson(Map<String, dynamic> j) {
    final b = j['branch'] as Map;
    return BranchStockRow(
      id: j['id'] as String,
      branchId: b['id'] as String,
      branchName: b['name'] as String,
      branchCode: b['code'] as String,
      quantity: (j['quantity'] as int?) ?? 0,
      reorderAt: j['reorderAt'] as int?,
    );
  }
}

class ProductWithUnits {
  final StockProduct product;
  final List<StockUnit> units;
  final List<BranchStockRow> branchStock;
  const ProductWithUnits({
    required this.product,
    required this.units,
    required this.branchStock,
  });
}

class StockApi {
  final Dio _dio;
  StockApi(this._dio);

  Future<List<StockProduct>> list({
    String? q,
    String? category,
    bool includeInactive = true,
  }) async {
    final res = await _dio.get('/products', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
      if (category != null && category != 'ALL') 'category': category,
      if (includeInactive) 'includeInactive': 'true',
    });
    return (res.data['products'] as List)
        .map((x) => StockProduct.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<StockProduct> create(Map<String, dynamic> body) async {
    final res = await _dio.post('/products', data: body);
    return StockProduct.fromJson(
        (res.data['product'] as Map).cast<String, dynamic>());
  }

  Future<StockProduct> update(
      String id, Map<String, dynamic> patch) async {
    final res = await _dio.patch('/products/$id', data: patch);
    return StockProduct.fromJson(
        (res.data['product'] as Map).cast<String, dynamic>());
  }

  Future<ProductWithUnits> productDetail(String id) async {
    final res = await _dio.get('/products/$id/all-units');
    return ProductWithUnits(
      product: StockProduct.fromJson(
          (res.data['product'] as Map).cast<String, dynamic>()),
      units: ((res.data['units'] as List?) ?? [])
          .map((x) => StockUnit.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
      branchStock: ((res.data['branchStock'] as List?) ?? [])
          .map((x) =>
              BranchStockRow.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }

  Future<StockUnit> addUnit(
      String productId, Map<String, dynamic> body) async {
    final res = await _dio.post('/products/$productId/units', data: body);
    return StockUnit.fromJson(
        (res.data['unit'] as Map).cast<String, dynamic>());
  }

  Future<StockUnit> updateUnit(
      String productId, String unitId, Map<String, dynamic> patch) async {
    final res = await _dio.patch(
        '/products/$productId/units/$unitId',
        data: patch);
    return StockUnit.fromJson(
        (res.data['unit'] as Map).cast<String, dynamic>());
  }

  Future<void> adjustStock(String productId,
      {required int delta, String? reason, String? branchId}) async {
    await _dio.post('/products/$productId/stock-adjust', data: {
      'delta': delta,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
      'branchId': ?branchId,
    });
  }
}

final stockApiProvider =
    Provider<StockApi>((ref) => StockApi(ref.read(dioProvider)));

class StockListQuery {
  final String? q;
  final String category;
  const StockListQuery({this.q, this.category = 'ALL'});
  @override
  bool operator ==(Object other) =>
      other is StockListQuery && other.q == q && other.category == category;
  @override
  int get hashCode => Object.hash(q, category);
}

final stockListProvider =
    FutureProvider.family<List<StockProduct>, StockListQuery>(
        (ref, q) async {
  return ref.read(stockApiProvider).list(q: q.q, category: q.category);
});

final productDetailProvider =
    FutureProvider.family<ProductWithUnits, String>((ref, id) async {
  return ref.read(stockApiProvider).productDetail(id);
});
