import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import 'attendance_api.dart';

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  Timer? _ticker;
  DateTime _now = DateTime.now();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ticker =
        Timer.periodic(const Duration(seconds: 1), (_) => setState(() {
              _now = DateTime.now();
            }));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _action(Future<void> Function() fn, String okMsg) async {
    setState(() => _busy = true);
    try {
      await fn();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(okMsg),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        ref.invalidate(myAttendanceTodayProvider);
        ref.invalidate(myAttendanceHistoryProvider);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final canViewAll = auth is AuthSignedIn &&
        auth.user.permissions.contains('attendance.view_all');
    // Management (users who can view all attendance) don't clock in themselves.
    final canSelfAttend = auth is AuthSignedIn &&
        auth.user.permissions.contains('attendance.self') &&
        !canViewAll;

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(myAttendanceTodayProvider);
        ref.invalidate(myAttendanceHistoryProvider);
        ref.invalidate(ownerAttendanceProvider);
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Attendance',
                style: TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              canViewAll
                  ? "See your team's attendance across all branches."
                  : 'Track your working hours for the day.',
              style:
                  TextStyle(fontSize: 13, color: context.palette.muted),
            ),
            const SizedBox(height: 20),

            if (canSelfAttend) ...[
              _TodayCard(now: _now, busy: _busy, onIn: () {
                _action(
                  () async => ref.read(attendanceApiProvider).checkIn(),
                  'Checked in ✓',
                );
              }, onOut: () {
                _action(
                  () async => ref.read(attendanceApiProvider).checkOut(),
                  'Checked out ✓',
                );
              }),
              const SizedBox(height: 24),
              _HistoryCard(),
            ],

            if (canViewAll) ...[
              if (canSelfAttend) const SizedBox(height: 24),
              const _OwnerAllAttendance(),
            ],
          ],
        ),
      ),
    );
  }
}

/// Today's attendance + check-in/out buttons
class _TodayCard extends ConsumerWidget {
  final DateTime now;
  final bool busy;
  final VoidCallback onIn;
  final VoidCallback onOut;
  const _TodayCard({
    required this.now,
    required this.busy,
    required this.onIn,
    required this.onOut,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayAsync = ref.watch(myAttendanceTodayProvider);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            VybixColors.primary,
            Color(0xFF7C3AED),
            VybixColors.accent,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: VybixColors.primary.withValues(alpha: 0.3),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.access_time_filled_rounded,
                  color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Text(DateFormat('EEEE, d MMM yyyy').format(now),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  )),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            DateFormat('HH:mm:ss').format(now),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 44,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 20),
          todayAsync.when(
            loading: () => const SizedBox(
              height: 50,
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                ),
              ),
            ),
            error: (e, _) => Text(
              'Error: $e',
              style: const TextStyle(color: Colors.white),
            ),
            data: (rec) {
              final checkedIn = rec?.checkInAt != null;
              final checkedOut = rec?.checkOutAt != null;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _StatusPill(
                          label: 'Check-in',
                          time: rec?.checkInAt,
                          dim: !checkedIn,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _StatusPill(
                          label: 'Check-out',
                          time: rec?.checkOutAt,
                          dim: !checkedOut,
                        ),
                      ),
                    ],
                  ),
                  if (checkedIn && !checkedOut)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: _LiveDuration(start: rec!.checkInAt!, now: now),
                    ),
                  if (checkedOut)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: _DoneSummary(rec: rec!),
                    ),
                  const SizedBox(height: 14),
                  if (!checkedIn)
                    _WhiteButton(
                      label: 'Check in',
                      icon: Icons.login_rounded,
                      onTap: busy ? null : onIn,
                    )
                  else if (!checkedOut)
                    _WhiteButton(
                      label: 'Check out',
                      icon: Icons.logout_rounded,
                      onTap: busy ? null : onOut,
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: Text("Today's shift completed 🎉",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            )),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _WhiteButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  const _WhiteButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton.icon(
        onPressed: onTap,
        icon: Icon(icon, color: VybixColors.primary),
        label: Text(label,
            style: const TextStyle(
              color: VybixColors.primary,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            )),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final DateTime? time;
  final bool dim;
  const _StatusPill(
      {required this.label, required this.time, required this.dim});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: dim ? 0.1 : 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label.toUpperCase(),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  )),
              const SizedBox(height: 3),
              Text(
                time == null ? '—' : DateFormat('HH:mm').format(time!),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LiveDuration extends StatelessWidget {
  final DateTime start;
  final DateTime now;
  const _LiveDuration({required this.start, required this.now});

  @override
  Widget build(BuildContext context) {
    final d = now.difference(start);
    String two(int n) => n.toString().padLeft(2, '0');
    final h = two(d.inHours);
    final m = two(d.inMinutes.remainder(60));
    final s = two(d.inSeconds.remainder(60));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.timer_outlined, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          const Text('Working',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              )),
          const Spacer(),
          Text('$h:$m:$s',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              )),
        ],
      ),
    );
  }
}

class _DoneSummary extends StatelessWidget {
  final AttendanceRecord rec;
  const _DoneSummary({required this.rec});

  @override
  Widget build(BuildContext context) {
    final d = rec.duration ?? Duration.zero;
    final hours = d.inMinutes / 60;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_outline,
              color: Colors.white, size: 18),
          const SizedBox(width: 8),
          const Text("Today's hours",
              style: TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              )),
          const Spacer(),
          Text('${hours.toStringAsFixed(1)} h',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              )),
        ],
      ),
    );
  }
}

class _HistoryCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(myAttendanceHistoryProvider);
    final range = ref.watch(myAttendanceRangeProvider);
    final palette = context.palette;
    final fmtRange = DateFormat('d MMM');
    final rangeLabel = range.isEmpty
        ? 'Last 30 days'
        : '${range.from != null ? fmtRange.format(range.from!) : "Start"} — ${range.to != null ? fmtRange.format(range.to!) : "Today"}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(rangeLabel,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                if (!range.isEmpty)
                  IconButton(
                    tooltip: 'Reset range',
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () {
                      ref.read(myAttendanceRangeProvider.notifier).state =
                          const AttendanceRange();
                    },
                  ),
                IconButton(
                  tooltip: 'Pick a date range',
                  icon: const Icon(Icons.calendar_month, size: 18),
                  onPressed: () async {
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      initialDateRange: range.from != null && range.to != null
                          ? DateTimeRange(
                              start: range.from!, end: range.to!)
                          : null,
                    );
                    if (picked != null) {
                      ref
                          .read(myAttendanceRangeProvider.notifier)
                          .state = AttendanceRange(
                        from: picked.start,
                        to: picked.end,
                      );
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            historyAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: VybixColors.primary)),
              ),
              error: (e, _) => Text('$e',
                  style: TextStyle(
                      fontSize: 12, color: palette.muted)),
              data: (rows) {
                if (rows.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text('No attendance yet.',
                          style: TextStyle(color: palette.muted)),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final r in rows) _HistoryRow(record: r),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  final AttendanceRecord record;
  const _HistoryRow({required this.record});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final d = record.duration;
    final hours = d == null ? null : d.inMinutes / 60;
    final fmtDate = DateFormat('d MMM').format(record.date);
    final fmtDay = DateFormat('E').format(record.date);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 46,
            padding:
                const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: palette.surface2,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                Text(fmtDate,
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700)),
                Text(fmtDay,
                    style:
                        TextStyle(fontSize: 9, color: palette.muted)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              children: [
                _TimeStub(
                  icon: Icons.login,
                  time: record.checkInAt,
                  color: const Color(0xFF22C55E),
                ),
                const SizedBox(width: 10),
                Icon(Icons.arrow_right_alt,
                    color: palette.muted, size: 16),
                const SizedBox(width: 10),
                _TimeStub(
                  icon: Icons.logout,
                  time: record.checkOutAt,
                  color: const Color(0xFFEF4444),
                ),
              ],
            ),
          ),
          Text(
            hours == null ? '—' : '${hours.toStringAsFixed(1)}h',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeStub extends StatelessWidget {
  final IconData icon;
  final DateTime? time;
  final Color color;
  const _TimeStub(
      {required this.icon, required this.time, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          time == null ? '—' : DateFormat('HH:mm').format(time!),
          style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }
}

/// Owner view — all staff attendance
class _OwnerAllAttendance extends ConsumerWidget {
  const _OwnerAllAttendance();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ownerAttendanceProvider);
    final range = ref.watch(ownerAttendanceRangeProvider);
    final palette = context.palette;
    final fmtRange = DateFormat('d MMM');
    final rangeLabel = range.isEmpty
        ? 'Last 30 days'
        : '${range.from != null ? fmtRange.format(range.from!) : "Start"} — ${range.to != null ? fmtRange.format(range.to!) : "Today"}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.groups, size: 18),
                const SizedBox(width: 8),
                const Text('All staff attendance',
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
                const Spacer(),
                Text(rangeLabel,
                    style: TextStyle(
                        fontSize: 11.5, color: palette.muted)),
                if (!range.isEmpty)
                  IconButton(
                    tooltip: 'Reset range',
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () {
                      ref
                          .read(ownerAttendanceRangeProvider.notifier)
                          .state = const AttendanceRange();
                    },
                  ),
                IconButton(
                  tooltip: 'Pick a date range',
                  icon: const Icon(Icons.calendar_month, size: 18),
                  onPressed: () async {
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      initialDateRange:
                          range.from != null && range.to != null
                              ? DateTimeRange(
                                  start: range.from!, end: range.to!)
                              : null,
                    );
                    if (picked != null) {
                      ref
                          .read(ownerAttendanceRangeProvider.notifier)
                          .state = AttendanceRange(
                        from: picked.start,
                        to: picked.end,
                      );
                    }
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, size: 18),
                  onPressed: () => ref.invalidate(ownerAttendanceProvider),
                ),
              ],
            ),
            const SizedBox(height: 4),
            async.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: VybixColors.primary)),
              ),
              error: (e, _) => Text('$e',
                  style: TextStyle(
                      fontSize: 12, color: palette.muted)),
              data: (rows) {
                if (rows.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text('No attendance data yet.',
                          style: TextStyle(color: palette.muted)),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final r in rows)
                      Padding(
                        padding:
                            const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: VybixColors.primary
                                  .withValues(alpha: 0.15),
                              child: Text(
                                (r.userName?.isNotEmpty ?? false)
                                    ? r.userName!
                                        .substring(0, 1)
                                        .toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                    color: VybixColors.primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(r.userName ?? '—',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      )),
                                  Text(
                                    DateFormat('d MMM (E)')
                                        .format(r.date),
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: palette.muted),
                                  ),
                                ],
                              ),
                            ),
                            _TimeStub(
                              icon: Icons.login,
                              time: r.checkInAt,
                              color: const Color(0xFF22C55E),
                            ),
                            const SizedBox(width: 10),
                            _TimeStub(
                              icon: Icons.logout,
                              time: r.checkOutAt,
                              color: const Color(0xFFEF4444),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              r.duration == null
                                  ? '—'
                                  : '${(r.duration!.inMinutes / 60).toStringAsFixed(1)}h',
                              style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
