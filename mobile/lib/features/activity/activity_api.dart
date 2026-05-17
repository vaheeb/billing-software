import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

/// Mirrors the server's `ActivitySeverity` enum.
enum ActivitySeverity { info, warn, alert }

ActivitySeverity _severityFromWire(String s) => switch (s) {
      'INFO' => ActivitySeverity.info,
      'WARN' => ActivitySeverity.warn,
      'ALERT' => ActivitySeverity.alert,
      _ => ActivitySeverity.info,
    };

extension ActivitySeverityWire on ActivitySeverity {
  String get wire => switch (this) {
        ActivitySeverity.info => 'INFO',
        ActivitySeverity.warn => 'WARN',
        ActivitySeverity.alert => 'ALERT',
      };
}

/// One activity log row.
class ActivityEntry {
  final String id;
  final String kind;
  final ActivitySeverity severity;
  final String summary;
  final String? entityType;
  final String? entityId;
  final Map<String, dynamic>? detail;
  final DateTime createdAt;
  final String? userId;
  final String? userName;
  final String? branchId;
  final String? branchName;

  const ActivityEntry({
    required this.id,
    required this.kind,
    required this.severity,
    required this.summary,
    required this.createdAt,
    this.entityType,
    this.entityId,
    this.detail,
    this.userId,
    this.userName,
    this.branchId,
    this.branchName,
  });

  factory ActivityEntry.fromJson(Map<String, dynamic> j) {
    final user = j['user'] as Map?;
    final branch = j['branch'] as Map?;
    return ActivityEntry(
      id: j['id'] as String,
      kind: j['kind'] as String,
      severity: _severityFromWire(j['severity'] as String? ?? 'INFO'),
      summary: j['summary'] as String? ?? '',
      entityType: j['entityType'] as String?,
      entityId: j['entityId'] as String?,
      detail: j['detail'] is Map
          ? (j['detail'] as Map).cast<String, dynamic>()
          : null,
      createdAt: DateTime.parse(j['createdAt'] as String),
      userId: user?['id'] as String?,
      userName: user?['name'] as String?,
      branchId: branch?['id'] as String?,
      branchName: branch?['name'] as String?,
    );
  }
}

/// Aggregate counts for the dashboard / settings badge.
class ActivitySummary {
  final int infoLast30;
  final int warnLast30;
  final int alertLast30;
  final ActivityEntry? latestAlert;
  const ActivitySummary({
    required this.infoLast30,
    required this.warnLast30,
    required this.alertLast30,
    this.latestAlert,
  });
  factory ActivitySummary.fromJson(Map<String, dynamic> j) {
    final last30 = (j['last30'] as Map?)?.cast<String, dynamic>() ?? {};
    final la = j['latestAlert'];
    return ActivitySummary(
      infoLast30: (last30['INFO'] as int?) ?? 0,
      warnLast30: (last30['WARN'] as int?) ?? 0,
      alertLast30: (last30['ALERT'] as int?) ?? 0,
      latestAlert: la is Map
          ? ActivityEntry.fromJson(la.cast<String, dynamic>())
          : null,
    );
  }
}

/// Filters owners apply on the Activity Logs screen.
class ActivityFilter {
  final String? userId;
  final ActivitySeverity? severity;
  final List<String> kinds;
  final DateTime? from;
  final DateTime? to;
  final String? branchId;
  const ActivityFilter({
    this.userId,
    this.severity,
    this.kinds = const [],
    this.from,
    this.to,
    this.branchId,
  });
  ActivityFilter copyWith({
    String? userId,
    ActivitySeverity? severity,
    List<String>? kinds,
    DateTime? from,
    DateTime? to,
    String? branchId,
    bool clearUser = false,
    bool clearSeverity = false,
    bool clearRange = false,
    bool clearBranch = false,
  }) {
    return ActivityFilter(
      userId: clearUser ? null : (userId ?? this.userId),
      severity: clearSeverity ? null : (severity ?? this.severity),
      kinds: kinds ?? this.kinds,
      from: clearRange ? null : (from ?? this.from),
      to: clearRange ? null : (to ?? this.to),
      branchId: clearBranch ? null : (branchId ?? this.branchId),
    );
  }

  bool get isEmpty =>
      userId == null &&
      severity == null &&
      kinds.isEmpty &&
      from == null &&
      to == null &&
      branchId == null;
}

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

class ActivityApi {
  final Dio _dio;
  ActivityApi(this._dio);

  Future<List<ActivityEntry>> list({
    ActivityFilter filter = const ActivityFilter(),
    int limit = 200,
  }) async {
    final res = await _dio.get('/activity', queryParameters: {
      'userId': ?filter.userId,
      'severity': ?filter.severity?.wire,
      'kind': ?(filter.kinds.isNotEmpty ? filter.kinds.join(',') : null),
      'from': ?(filter.from != null ? _date(filter.from!) : null),
      'to': ?(filter.to != null ? _date(filter.to!) : null),
      'branchId': ?filter.branchId,
      'limit': '$limit',
    });
    return (res.data['activity'] as List)
        .map((x) =>
            ActivityEntry.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<ActivitySummary> summary() async {
    final res = await _dio.get('/activity/summary');
    return ActivitySummary.fromJson(
        (res.data as Map).cast<String, dynamic>());
  }
}

final activityApiProvider =
    Provider<ActivityApi>((ref) => ActivityApi(ref.read(dioProvider)));

class _ActivityFilterController extends Notifier<ActivityFilter> {
  @override
  ActivityFilter build() => const ActivityFilter();
  @override
  set state(ActivityFilter v) => super.state = v;
}

final activityFilterProvider =
    NotifierProvider<_ActivityFilterController, ActivityFilter>(
  _ActivityFilterController.new,
);

final activityListProvider =
    FutureProvider<List<ActivityEntry>>((ref) async {
  final filter = ref.watch(activityFilterProvider);
  return ref.read(activityApiProvider).list(filter: filter);
});

final activitySummaryProvider =
    FutureProvider<ActivitySummary>((ref) async {
  return ref.read(activityApiProvider).summary();
});
