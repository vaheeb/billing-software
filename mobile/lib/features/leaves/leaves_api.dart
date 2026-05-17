import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class LeaveRequest {
  final String id;
  final String leaveType;
  final DateTime startDate;
  final DateTime endDate;
  final String reason;
  final String status; // PENDING/APPROVED/REJECTED/CANCELLED
  final String? reviewNote;
  final DateTime? reviewedAt;
  final String? reviewerName;
  final DateTime createdAt;
  // From owner listing
  final String? userName;
  final String? userPhone;

  const LeaveRequest({
    required this.id,
    required this.leaveType,
    required this.startDate,
    required this.endDate,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.reviewNote,
    this.reviewedAt,
    this.reviewerName,
    this.userName,
    this.userPhone,
  });

  factory LeaveRequest.fromJson(Map<String, dynamic> j) {
    final u = j['user'] as Map?;
    final r = j['reviewer'] as Map?;
    return LeaveRequest(
      id: j['id'] as String,
      leaveType: j['leaveType'] as String,
      startDate: DateTime.parse(j['startDate'] as String),
      endDate: DateTime.parse(j['endDate'] as String),
      reason: j['reason'] as String,
      status: j['status'] as String,
      reviewNote: j['reviewNote'] as String?,
      reviewedAt: j['reviewedAt'] != null
          ? DateTime.parse(j['reviewedAt'] as String)
          : null,
      reviewerName: r?['name'] as String?,
      userName: u?['name'] as String?,
      userPhone: u?['phone'] as String?,
      createdAt: DateTime.parse(j['createdAt'] as String),
    );
  }

  int get days => endDate.difference(startDate).inDays + 1;
}

class CreateLeaveRequest {
  final String leaveType;
  final DateTime startDate;
  final DateTime endDate;
  final String reason;
  CreateLeaveRequest({
    required this.leaveType,
    required this.startDate,
    required this.endDate,
    required this.reason,
  });
  Map<String, dynamic> toJson() => {
        'leaveType': leaveType,
        'startDate': startDate.toIso8601String().split('T').first,
        'endDate': endDate.toIso8601String().split('T').first,
        'reason': reason,
      };
}

class LeavesApi {
  final Dio _dio;
  LeavesApi(this._dio);

  Future<void> create(CreateLeaveRequest r) async {
    await _dio.post('/leaves', data: r.toJson());
  }

  Future<List<LeaveRequest>> mine() async {
    final res = await _dio.get('/leaves/me');
    return (res.data['leaves'] as List)
        .map((x) => LeaveRequest.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<LeaveRequest>> all({String status = 'ALL'}) async {
    final res = await _dio.get('/leaves', queryParameters: {'status': status});
    return (res.data['leaves'] as List)
        .map((x) => LeaveRequest.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> review(String id,
      {required String status, String? note}) async {
    await _dio.patch('/leaves/$id/review', data: {
      'status': status,
      if (note != null && note.isNotEmpty) 'note': note,
    });
  }

  Future<void> cancel(String id) async {
    await _dio.post('/leaves/$id/cancel');
  }
}

final leavesApiProvider =
    Provider<LeavesApi>((ref) => LeavesApi(ref.read(dioProvider)));

final myLeavesProvider = FutureProvider<List<LeaveRequest>>((ref) async {
  return ref.read(leavesApiProvider).mine();
});

final allLeavesProvider =
    FutureProvider.family<List<LeaveRequest>, String>((ref, status) async {
  return ref.read(leavesApiProvider).all(status: status);
});
