import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class PartnerShopInfo {
  final String id;
  final String name;
  final String? logoUrl;
  final String? shopType;
  final String ownerName;
  final String ownerPhone;
  final String? city;

  const PartnerShopInfo({
    required this.id,
    required this.name,
    required this.ownerName,
    required this.ownerPhone,
    this.logoUrl,
    this.shopType,
    this.city,
  });

  factory PartnerShopInfo.fromJson(Map<String, dynamic> j) =>
      PartnerShopInfo(
        id: j['id'] as String,
        name: j['name'] as String,
        logoUrl: j['logoUrl'] as String?,
        shopType: j['shopType'] as String?,
        ownerName: j['ownerName'] as String,
        ownerPhone: j['ownerPhone'] as String,
        city: j['city'] as String?,
      );
}

class PartnerLink {
  final String id;
  final String status; // PENDING/ACTIVE/REJECTED/REVOKED
  final String? requestMessage;
  final DateTime requestedAt;
  final DateTime? approvedAt;
  final DateTime? revokedAt;
  final String? revokedSide;
  final PartnerShopInfo? ownerShop;  // the shop sharing (outgoing side)
  final PartnerShopInfo? viewerShop; // the shop receiving (incoming side)
  final String? requestedByName;

  const PartnerLink({
    required this.id,
    required this.status,
    required this.requestedAt,
    this.requestMessage,
    this.approvedAt,
    this.revokedAt,
    this.revokedSide,
    this.ownerShop,
    this.viewerShop,
    this.requestedByName,
  });

  factory PartnerLink.fromJson(Map<String, dynamic> j) {
    final owner = j['ownerShop'] as Map?;
    final viewer = j['viewerShop'] as Map?;
    final by = j['requestedBy'] as Map?;
    return PartnerLink(
      id: j['id'] as String,
      status: j['status'] as String,
      requestMessage: j['requestMessage'] as String?,
      requestedAt: DateTime.parse(j['requestedAt'] as String),
      approvedAt: j['approvedAt'] != null
          ? DateTime.parse(j['approvedAt'] as String)
          : null,
      revokedAt: j['revokedAt'] != null
          ? DateTime.parse(j['revokedAt'] as String)
          : null,
      revokedSide: j['revokedSide'] as String?,
      ownerShop: owner != null
          ? PartnerShopInfo.fromJson(owner.cast<String, dynamic>())
          : null,
      viewerShop: viewer != null
          ? PartnerShopInfo.fromJson(viewer.cast<String, dynamic>())
          : null,
      requestedByName: by?['name'] as String?,
    );
  }
}

class PartnerProduct {
  final String id;
  final String sku;
  final String name;
  final String? brand;
  final String? model;
  final String category;
  final String? barcode;
  final bool isSerialized;
  final double? wholesalePrice;
  final int inStock;

  const PartnerProduct({
    required this.id,
    required this.sku,
    required this.name,
    required this.category,
    required this.isSerialized,
    required this.inStock,
    this.brand,
    this.model,
    this.barcode,
    this.wholesalePrice,
  });

  factory PartnerProduct.fromJson(Map<String, dynamic> j) => PartnerProduct(
        id: j['id'] as String,
        sku: j['sku'] as String,
        name: j['name'] as String,
        brand: j['brand'] as String?,
        model: j['model'] as String?,
        category: j['category'] as String,
        barcode: j['barcode'] as String?,
        isSerialized: (j['isSerialized'] as bool?) ?? false,
        wholesalePrice: j['wholesalePrice'] != null
            ? double.tryParse('${j['wholesalePrice']}')
            : null,
        inStock: (j['inStock'] as int?) ?? 0,
      );
}

class PartnerStockResponse {
  final PartnerShopInfo partner;
  final List<PartnerProduct> products;
  const PartnerStockResponse({required this.partner, required this.products});
}

class LookupResult {
  final PartnerShopInfo shop;
  final PartnerLink? existingLink;
  const LookupResult({required this.shop, this.existingLink});
}

class PartnersApi {
  final Dio _dio;
  PartnersApi(this._dio);

  Future<LookupResult?> lookup(String phone) async {
    try {
      final res = await _dio.get('/partners/lookup',
          queryParameters: {'phone': phone});
      final shop = PartnerShopInfo.fromJson(
          (res.data['shop'] as Map).cast<String, dynamic>());
      final existing = res.data['existingLink'];
      return LookupResult(
        shop: shop,
        existingLink: existing == null
            ? null
            : PartnerLink.fromJson(
                (existing as Map).cast<String, dynamic>()),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<void> sendRequest(String ownerShopId, {String? message}) async {
    await _dio.post('/partners/requests', data: {
      'ownerShopId': ownerShopId,
      if (message != null && message.isNotEmpty) 'message': message,
    });
  }

  Future<List<PartnerLink>> outgoing() async {
    final res = await _dio.get('/partners/outgoing');
    return (res.data['links'] as List)
        .map((x) => PartnerLink.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<PartnerLink>> incoming() async {
    final res = await _dio.get('/partners/incoming');
    return (res.data['links'] as List)
        .map((x) => PartnerLink.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> approve(String linkId) =>
      _dio.patch('/partners/$linkId/approve');
  Future<void> reject(String linkId) =>
      _dio.patch('/partners/$linkId/reject');
  Future<void> revoke(String linkId) =>
      _dio.patch('/partners/$linkId/revoke');

  Future<PartnerStockResponse> stock(String linkId) async {
    final res = await _dio.get('/partners/$linkId/stock');
    return PartnerStockResponse(
      partner: PartnerShopInfo.fromJson(
          (res.data['partner'] as Map).cast<String, dynamic>()),
      products: (res.data['products'] as List)
          .map((x) =>
              PartnerProduct.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }
}

final partnersApiProvider =
    Provider<PartnersApi>((ref) => PartnersApi(ref.read(dioProvider)));

final outgoingPartnersProvider =
    FutureProvider<List<PartnerLink>>((ref) async {
  return ref.read(partnersApiProvider).outgoing();
});

final incomingPartnersProvider =
    FutureProvider<List<PartnerLink>>((ref) async {
  return ref.read(partnersApiProvider).incoming();
});

final partnerStockProvider =
    FutureProvider.family<PartnerStockResponse, String>((ref, linkId) async {
  return ref.read(partnersApiProvider).stock(linkId);
});
