import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class AttendanceRecord {
  final String id;
  final DateTime date;
  final DateTime? checkInAt;
  final DateTime? checkOutAt;
  final String? note;
  final String? userName;
  final String? userPhone;

  const AttendanceRecord({
    required this.id,
    required this.date,
    this.checkInAt,
    this.checkOutAt,
    this.note,
    this.userName,
    this.userPhone,
  });

  factory AttendanceRecord.fromJson(Map<String, dynamic> j) {
    final u = j['user'] as Map?;
    return AttendanceRecord(
      id: j['id'] as String,
      date: DateTime.parse(j['date'] as String),
      checkInAt: j['checkInAt'] != null
          ? DateTime.parse(j['checkInAt'] as String)
          : null,
      checkOutAt: j['checkOutAt'] != null
          ? DateTime.parse(j['checkOutAt'] as String)
          : null,
      note: j['note'] as String?,
      userName: u?['name'] as String?,
      userPhone: u?['phone'] as String?,
    );
  }

  Duration? get duration {
    if (checkInAt == null || checkOutAt == null) return null;
    return checkOutAt!.difference(checkInAt!);
  }
}

/// Format a [DateTime] as the local-calendar `YYYY-MM-DD` string the server
/// uses to key attendance rows. We always send the user's *device-local*
/// date (not UTC) so the day rolls over at the user's midnight.
String _localDate(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

class AttendanceApi {
  final Dio _dio;
  AttendanceApi(this._dio);

  Future<AttendanceRecord?> today() async {
    final res = await _dio.get('/attendance/me/today', queryParameters: {
      'localDate': _localDate(DateTime.now()),
    });
    final a = res.data['attendance'];
    if (a == null) return null;
    return AttendanceRecord.fromJson((a as Map).cast<String, dynamic>());
  }

  Future<List<AttendanceRecord>> myHistory({
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _dio.get('/attendance/me', queryParameters: {
      if (from != null) 'from': _localDate(from),
      if (to != null) 'to': _localDate(to),
    });
    return (res.data['attendance'] as List)
        .map((x) =>
            AttendanceRecord.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<AttendanceRecord> checkIn() async {
    final res = await _dio.post(
      '/attendance/check-in',
      data: {'localDate': _localDate(DateTime.now())},
    );
    return AttendanceRecord.fromJson(
        ((res.data['attendance'] as Map).cast<String, dynamic>()));
  }

  Future<AttendanceRecord> checkOut() async {
    final res = await _dio.post(
      '/attendance/check-out',
      data: {'localDate': _localDate(DateTime.now())},
    );
    return AttendanceRecord.fromJson(
        ((res.data['attendance'] as Map).cast<String, dynamic>()));
  }

  Future<List<AttendanceRecord>> listForOwner({
    String? userId,
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _dio.get('/attendance', queryParameters: {
      'userId': ?userId,
      if (from != null) 'from': _localDate(from),
      if (to != null) 'to': _localDate(to),
    });
    return (res.data['attendance'] as List)
        .map((x) =>
            AttendanceRecord.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }
}

final attendanceApiProvider = Provider<AttendanceApi>((ref) {
  return AttendanceApi(ref.read(dioProvider));
});

final myAttendanceTodayProvider =
    FutureProvider<AttendanceRecord?>((ref) async {
  return ref.read(attendanceApiProvider).today();
});

/// Inclusive `[from, to]` — defaults to "no range" which the API treats as
/// the last 30 days.
class AttendanceRange {
  final DateTime? from;
  final DateTime? to;
  const AttendanceRange({this.from, this.to});
  bool get isEmpty => from == null && to == null;
}

class _MyAttendanceRange extends Notifier<AttendanceRange> {
  @override
  AttendanceRange build() => const AttendanceRange();
  @override
  set state(AttendanceRange v) => super.state = v;
}

final myAttendanceRangeProvider =
    NotifierProvider<_MyAttendanceRange, AttendanceRange>(
  _MyAttendanceRange.new,
);

final myAttendanceHistoryProvider =
    FutureProvider<List<AttendanceRecord>>((ref) async {
  final r = ref.watch(myAttendanceRangeProvider);
  return ref
      .read(attendanceApiProvider)
      .myHistory(from: r.from, to: r.to);
});

class _OwnerAttendanceRange extends Notifier<AttendanceRange> {
  @override
  AttendanceRange build() => const AttendanceRange();
  @override
  set state(AttendanceRange v) => super.state = v;
}

final ownerAttendanceRangeProvider =
    NotifierProvider<_OwnerAttendanceRange, AttendanceRange>(
  _OwnerAttendanceRange.new,
);

final ownerAttendanceProvider =
    FutureProvider<List<AttendanceRecord>>((ref) async {
  final r = ref.watch(ownerAttendanceRangeProvider);
  return ref
      .read(attendanceApiProvider)
      .listForOwner(from: r.from, to: r.to);
});
