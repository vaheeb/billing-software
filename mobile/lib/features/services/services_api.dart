import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class ServiceJob {
  final String id;
  final String jobNumber;
  final String? customerName;
  final String? customerPhone;
  final String deviceType;
  final String? deviceBrand;
  final String? deviceModel;
  final String? serialOrImei;
  final String? accessories;
  final String issueDescription;
  final String? diagnosis;
  final String? actionTaken;
  final String status;
  final DateTime submittedAt;
  final DateTime? expectedReturnAt;
  final DateTime? completedAt;
  final DateTime? deliveredAt;
  final double? estimatedCost;
  final double? actualCost;
  final double advancePaid;
  final String? technicianName;
  final String? branchName;
  final String? notes;

  const ServiceJob({
    required this.id,
    required this.jobNumber,
    required this.deviceType,
    required this.issueDescription,
    required this.status,
    required this.submittedAt,
    required this.advancePaid,
    this.customerName,
    this.customerPhone,
    this.deviceBrand,
    this.deviceModel,
    this.serialOrImei,
    this.accessories,
    this.diagnosis,
    this.actionTaken,
    this.expectedReturnAt,
    this.completedAt,
    this.deliveredAt,
    this.estimatedCost,
    this.actualCost,
    this.technicianName,
    this.branchName,
    this.notes,
  });

  factory ServiceJob.fromJson(Map<String, dynamic> j) {
    final c = j['customer'] as Map?;
    final t = j['technician'] as Map?;
    final b = j['branch'] as Map?;
    return ServiceJob(
      id: j['id'] as String,
      jobNumber: j['jobNumber'] as String,
      customerName:
          (c?['name'] as String?) ?? (j['customerNameCache'] as String?),
      customerPhone:
          (c?['phone'] as String?) ?? (j['customerPhoneCache'] as String?),
      deviceType: j['deviceType'] as String,
      deviceBrand: j['deviceBrand'] as String?,
      deviceModel: j['deviceModel'] as String?,
      serialOrImei: j['serialOrImei'] as String?,
      accessories: j['accessories'] as String?,
      issueDescription: j['issueDescription'] as String,
      diagnosis: j['diagnosis'] as String?,
      actionTaken: j['actionTaken'] as String?,
      status: j['status'] as String,
      submittedAt: DateTime.parse(j['submittedAt'] as String),
      expectedReturnAt: j['expectedReturnAt'] != null
          ? DateTime.parse(j['expectedReturnAt'] as String)
          : null,
      completedAt: j['completedAt'] != null
          ? DateTime.parse(j['completedAt'] as String)
          : null,
      deliveredAt: j['deliveredAt'] != null
          ? DateTime.parse(j['deliveredAt'] as String)
          : null,
      estimatedCost: j['estimatedCost'] != null
          ? double.tryParse('${j['estimatedCost']}')
          : null,
      actualCost: j['actualCost'] != null
          ? double.tryParse('${j['actualCost']}')
          : null,
      advancePaid: double.tryParse('${j['advancePaid'] ?? 0}') ?? 0,
      technicianName: t?['name'] as String?,
      branchName: b?['name'] as String?,
      notes: j['notes'] as String?,
    );
  }
}

class CreateServiceJob {
  final String deviceType;
  final String? deviceBrand;
  final String? deviceModel;
  final String? serialOrImei;
  final String? accessories;
  final String issueDescription;
  final String? customerNameCache;
  final String? customerPhoneCache;
  final DateTime? expectedReturnAt;
  final double? estimatedCost;
  final double? advancePaid;
  final String? notes;

  CreateServiceJob({
    required this.deviceType,
    required this.issueDescription,
    this.deviceBrand,
    this.deviceModel,
    this.serialOrImei,
    this.accessories,
    this.customerNameCache,
    this.customerPhoneCache,
    this.expectedReturnAt,
    this.estimatedCost,
    this.advancePaid,
    this.notes,
  });

  Map<String, dynamic> toJson() => {
        'deviceType': deviceType,
        if (deviceBrand != null && deviceBrand!.isNotEmpty)
          'deviceBrand': deviceBrand,
        if (deviceModel != null && deviceModel!.isNotEmpty)
          'deviceModel': deviceModel,
        if (serialOrImei != null && serialOrImei!.isNotEmpty)
          'serialOrImei': serialOrImei,
        if (accessories != null && accessories!.isNotEmpty)
          'accessories': accessories,
        'issueDescription': issueDescription,
        if (customerNameCache != null && customerNameCache!.isNotEmpty)
          'customerNameCache': customerNameCache,
        if (customerPhoneCache != null && customerPhoneCache!.isNotEmpty)
          'customerPhoneCache': customerPhoneCache,
        if (expectedReturnAt != null)
          'expectedReturnAt': expectedReturnAt!.toIso8601String(),
        if (estimatedCost != null) 'estimatedCost': estimatedCost,
        if (advancePaid != null) 'advancePaid': advancePaid,
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
      };
}

class ServicesApi {
  final Dio _dio;
  ServicesApi(this._dio);

  Future<List<ServiceJob>> list({String status = 'ALL', String? q}) async {
    final res = await _dio.get('/services', queryParameters: {
      if (status != 'ALL') 'status': status,
      if (q != null && q.isNotEmpty) 'q': q,
    });
    return (res.data['jobs'] as List)
        .map((x) => ServiceJob.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> create(CreateServiceJob req) async {
    await _dio.post('/services', data: req.toJson());
  }

  Future<ServiceJob> updateStatus(String id, String status) async {
    final res = await _dio.patch('/services/$id', data: {'status': status});
    return ServiceJob.fromJson(
        (res.data['job'] as Map).cast<String, dynamic>());
  }

  Future<ServiceJob> update(String id, Map<String, dynamic> patch) async {
    final res = await _dio.patch('/services/$id', data: patch);
    return ServiceJob.fromJson(
        (res.data['job'] as Map).cast<String, dynamic>());
  }
}

final servicesApiProvider =
    Provider<ServicesApi>((ref) => ServicesApi(ref.read(dioProvider)));

class ServicesQuery {
  final String status;
  final String? search;
  const ServicesQuery({this.status = 'ALL', this.search});
  @override
  bool operator ==(Object other) =>
      other is ServicesQuery &&
      other.status == status &&
      other.search == search;
  @override
  int get hashCode => Object.hash(status, search);
}

final servicesListProvider =
    FutureProvider.family<List<ServiceJob>, ServicesQuery>((ref, q) async {
  return ref.read(servicesApiProvider).list(status: q.status, q: q.search);
});
