import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class StockAuditItem {
  final String id;
  final String phoneItemId;
  final String status; // PENDING/PRESENT/MISSING/DAMAGED/EXTRA
  final DateTime? markedAt;
  final String? notes;
  // Denormalized phone info:
  final String? imei1;
  final String? imei2;
  final String? serialNo;
  final String? color;
  final int? storageGb;
  final int? ramGb;
  final String condition;
  final String productName;
  final String? productBrand;
  final String? productModel;

  const StockAuditItem({
    required this.id,
    required this.phoneItemId,
    required this.status,
    required this.condition,
    required this.productName,
    this.markedAt,
    this.notes,
    this.imei1,
    this.imei2,
    this.serialNo,
    this.color,
    this.storageGb,
    this.ramGb,
    this.productBrand,
    this.productModel,
  });

  factory StockAuditItem.fromJson(Map<String, dynamic> j) {
    final phone = (j['phoneItem'] as Map).cast<String, dynamic>();
    final product = (phone['product'] as Map?)?.cast<String, dynamic>();
    return StockAuditItem(
      id: j['id'] as String,
      phoneItemId: j['phoneItemId'] as String,
      status: j['status'] as String,
      markedAt: j['markedAt'] != null
          ? DateTime.parse(j['markedAt'] as String)
          : null,
      notes: j['notes'] as String?,
      imei1: phone['imei1'] as String?,
      imei2: phone['imei2'] as String?,
      serialNo: phone['serialNo'] as String?,
      color: phone['color'] as String?,
      storageGb:
          phone['storageGb'] is int ? phone['storageGb'] as int : null,
      ramGb: phone['ramGb'] is int ? phone['ramGb'] as int : null,
      condition: phone['condition'] as String,
      productName: product?['name'] as String? ?? 'Item',
      productBrand: product?['brand'] as String?,
      productModel: product?['model'] as String?,
    );
  }

  String get identifier =>
      (imei1 != null && imei1!.isNotEmpty)
          ? imei1!
          : (serialNo ?? '—');
}

class StockAudit {
  final String id;
  final DateTime date;
  final DateTime startedAt;
  final DateTime? completedAt;
  final String? startedByName;
  final List<StockAuditItem> items;

  const StockAudit({
    required this.id,
    required this.date,
    required this.startedAt,
    required this.items,
    this.completedAt,
    this.startedByName,
  });

  bool get isCompleted => completedAt != null;
  int get total => items.length;
  int get pending => items.where((i) => i.status == 'PENDING').length;
  int get present => items.where((i) => i.status == 'PRESENT').length;
  int get missing => items.where((i) => i.status == 'MISSING').length;
  int get damaged => items.where((i) => i.status == 'DAMAGED').length;

  factory StockAudit.fromJson(Map<String, dynamic> j) {
    return StockAudit(
      id: j['id'] as String,
      date: DateTime.parse(j['date'] as String),
      startedAt: DateTime.parse(j['startedAt'] as String),
      completedAt: j['completedAt'] != null
          ? DateTime.parse(j['completedAt'] as String)
          : null,
      startedByName: (j['startedBy'] as Map?)?['name'] as String?,
      items: ((j['items'] as List?) ?? [])
          .map((x) =>
              StockAuditItem.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }
}

class TodayAuditResponse {
  final StockAudit? audit;
  final int expectedCount;
  const TodayAuditResponse({required this.expectedCount, this.audit});
}

class StockAuditApi {
  final Dio _dio;
  StockAuditApi(this._dio);

  Future<TodayAuditResponse> today() async {
    final res = await _dio.get('/stock-audits/today');
    final data = (res.data as Map).cast<String, dynamic>();
    return TodayAuditResponse(
      audit: data['audit'] == null
          ? null
          : StockAudit.fromJson((data['audit'] as Map).cast<String, dynamic>()),
      expectedCount: (data['expectedCount'] as int?) ?? 0,
    );
  }

  Future<StockAudit> start() async {
    final res = await _dio.post('/stock-audits', data: {});
    return StockAudit.fromJson(
        (res.data['audit'] as Map).cast<String, dynamic>());
  }

  Future<void> markItem(String auditId, String itemId,
      {required String status, String? notes}) async {
    await _dio.patch('/stock-audits/$auditId/items/$itemId', data: {
      'status': status,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    });
  }

  /// Mark by IMEI/serial. Returns null if not found, throws on other errors.
  Future<bool> scanMark(String auditId,
      {required String identifier, String status = 'PRESENT'}) async {
    try {
      await _dio.post('/stock-audits/$auditId/scan', data: {
        'identifier': identifier,
        'status': status,
      });
      return true;
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return false;
      rethrow;
    }
  }

  Future<int> bulkMark(String auditId,
      {required String fromStatus, required String toStatus}) async {
    final res = await _dio.post('/stock-audits/$auditId/bulk-mark', data: {
      'fromStatus': fromStatus,
      'toStatus': toStatus,
    });
    return (res.data['count'] as int?) ?? 0;
  }

  Future<StockAudit> complete(String auditId) async {
    final res = await _dio.post('/stock-audits/$auditId/complete');
    return StockAudit.fromJson(
        (res.data['audit'] as Map).cast<String, dynamic>());
  }
}

final stockAuditApiProvider = Provider<StockAuditApi>((ref) {
  return StockAuditApi(ref.read(dioProvider));
});

final todayAuditProvider =
    FutureProvider<TodayAuditResponse>((ref) async {
  return ref.read(stockAuditApiProvider).today();
});
