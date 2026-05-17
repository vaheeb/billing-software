import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import 'stock_audit_api.dart';

class StockAuditScreen extends ConsumerWidget {
  const StockAuditScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final async = ref.watch(todayAuditProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(todayAuditProvider),
      child: async.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
              strokeWidth: 2, color: VybixColors.primary),
        ),
        error: (e, _) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text('$e',
                    style: TextStyle(color: palette.muted)),
              ),
            ),
          ],
        ),
        data: (resp) {
          if (resp.audit == null) {
            return _StartView(
              expected: resp.expectedCount,
              onStart: () async {
                await ref.read(stockAuditApiProvider).start();
                ref.invalidate(todayAuditProvider);
              },
            );
          }
          return _LiveAuditView(audit: resp.audit!);
        },
      ),
    );
  }
}

/// ─── Start view ─────────────────────────────────────────────
class _StartView extends StatelessWidget {
  final int expected;
  final Future<void> Function() onStart;
  const _StartView({required this.expected, required this.onStart});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Stock Attendance',
                      style: TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                    'Daily roll-call for every IMEI / serial device.',
                    style: TextStyle(
                        fontSize: 13, color: context.palette.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(28),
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
                color: VybixColors.primary.withValues(alpha: 0.35),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.inventory_2_rounded,
                    color: Colors.white, size: 30),
              ),
              const SizedBox(height: 18),
              const Text(
                "Start today's stock check",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                expected == 0
                    ? 'No IMEI/serial-tagged items in stock right now.'
                    : 'You have $expected item${expected == 1 ? "" : "s"} to verify today.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  _tip(Icons.qr_code_scanner, 'Scan / type IMEI'),
                  const SizedBox(width: 8),
                  _tip(Icons.touch_app, 'Tap to mark'),
                  const SizedBox(width: 8),
                  _tip(Icons.bolt, 'Bulk confirm'),
                ],
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: SizedBox(
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: expected == 0 ? null : () => onStart(),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: VybixColors.primary,
                      disabledBackgroundColor:
                          Colors.white.withValues(alpha: 0.4),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start stock check',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _TipsCard(),
      ],
    );
  }

  Widget _tip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.white),
          const SizedBox(width: 5),
          Text(text,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _TipsCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.lightbulb_outlined,
                    size: 16, color: Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                const Text('Quick tips',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 10),
            _tip('Use a barcode scanner — each scan instantly marks a device as present.'),
            _tip('Tap a row to toggle Present / Pending.'),
            _tip('Use the ⋮ menu on a row for Missing / Damaged.'),
            _tip('"Mark all remaining as present" is a one-tap bulk confirm.'),
          ],
        ),
      ),
    );
  }

  Widget _tip(String t) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ',
              style:
                  TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          Expanded(
            child: Text(t,
                style: const TextStyle(fontSize: 12.5, height: 1.5)),
          ),
        ],
      ),
    );
  }
}

/// ─── Live audit view ───────────────────────────────────────
class _LiveAuditView extends ConsumerStatefulWidget {
  final StockAudit audit;
  const _LiveAuditView({required this.audit});
  @override
  ConsumerState<_LiveAuditView> createState() => _LiveAuditViewState();
}

class _LiveAuditViewState extends ConsumerState<_LiveAuditView> {
  String _filter = 'ALL'; // ALL, PENDING, PRESENT, MISSING, DAMAGED
  String _search = '';
  final _scanCtrl = TextEditingController();
  final _scanFocus = FocusNode();
  String? _lastScanMsg;
  Color _lastScanColor = const Color(0xFF22C55E);
  Timer? _clearScanTimer;

  @override
  void initState() {
    super.initState();
    if (!widget.audit.isCompleted) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _scanFocus.requestFocus());
    }
  }

  @override
  void dispose() {
    _scanCtrl.dispose();
    _scanFocus.dispose();
    _clearScanTimer?.cancel();
    super.dispose();
  }

  void _flashScanMsg(String msg, Color color) {
    setState(() {
      _lastScanMsg = msg;
      _lastScanColor = color;
    });
    _clearScanTimer?.cancel();
    _clearScanTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _lastScanMsg = null);
    });
  }

  Future<void> _submitScan() async {
    final id = _scanCtrl.text.trim();
    if (id.isEmpty) return;
    try {
      final ok = await ref
          .read(stockAuditApiProvider)
          .scanMark(widget.audit.id, identifier: id);
      if (ok) {
        _flashScanMsg('✓ Marked $id as present',
            const Color(0xFF22C55E));
      } else {
        _flashScanMsg('No device matches "$id"',
            const Color(0xFFEF4444));
      }
    } on DioException catch (e) {
      _flashScanMsg(
          e.response?.statusCode == 400 ? 'Audit already completed' : 'Error',
          const Color(0xFFEF4444));
    } finally {
      _scanCtrl.clear();
      _scanFocus.requestFocus();
      ref.invalidate(todayAuditProvider);
    }
  }

  Future<void> _markItem(StockAuditItem item, String status) async {
    await ref.read(stockAuditApiProvider).markItem(
          widget.audit.id,
          item.id,
          status: status,
        );
    ref.invalidate(todayAuditProvider);
  }

  Future<void> _bulkMarkPresent() async {
    final audit = widget.audit;
    if (audit.pending == 0) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        title: const Text('Mark all remaining as present?'),
        content: Text(
            'This will mark all ${audit.pending} pending devices as Present. Sure?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Mark all')),
        ],
      ),
    );
    if (confirm != true) return;
    await ref
        .read(stockAuditApiProvider)
        .bulkMark(audit.id, fromStatus: 'PENDING', toStatus: 'PRESENT');
    ref.invalidate(todayAuditProvider);
  }

  Future<void> _complete() async {
    final audit = widget.audit;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        title: const Text('Complete stock check?'),
        content: Text(
          audit.pending > 0
              ? 'You have ${audit.pending} unmarked item${audit.pending == 1 ? "" : "s"}. They will be marked MISSING. Continue?'
              : 'Finalize today\'s stock check?',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Complete')),
        ],
      ),
    );
    if (confirm != true) return;
    await ref.read(stockAuditApiProvider).complete(audit.id);
    ref.invalidate(todayAuditProvider);
  }

  List<StockAuditItem> get _filteredItems {
    final q = _search.toLowerCase();
    return widget.audit.items.where((it) {
      if (_filter != 'ALL' && it.status != _filter) return false;
      if (q.isEmpty) return true;
      final hay = [
        it.imei1, it.imei2, it.serialNo,
        it.productName, it.productBrand, it.productModel, it.color,
      ].where((e) => e != null).join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final audit = widget.audit;
    final palette = context.palette;
    final completed = audit.isCompleted;
    final items = _filteredItems;

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
          sliver: SliverToBoxAdapter(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Stock Attendance',
                          style: TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w800)),
                      Text(
                          DateFormat('EEEE, d MMM yyyy').format(audit.date),
                          style: TextStyle(
                              fontSize: 12, color: palette.muted)),
                    ],
                  ),
                ),
                _StatusTag(completed: completed),
              ],
            ),
          ),
        ),
        const SliverPadding(padding: EdgeInsets.only(top: 16)),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          sliver: SliverToBoxAdapter(
            child: _HeroProgress(
              audit: audit,
              onBulkMarkPresent: completed ? null : _bulkMarkPresent,
              onComplete: completed ? null : _complete,
            ),
          ),
        ),
        if (!completed) ...[
          const SliverPadding(padding: EdgeInsets.only(top: 16)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            sliver: SliverToBoxAdapter(
              child: _ScanBar(
                controller: _scanCtrl,
                focus: _scanFocus,
                onSubmit: _submitScan,
                lastMsg: _lastScanMsg,
                lastColor: _lastScanColor,
              ),
            ),
          ),
        ],
        const SliverPadding(padding: EdgeInsets.only(top: 16)),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          sliver: SliverToBoxAdapter(
            child: _FilterStrip(
              audit: audit,
              selected: _filter,
              onSelected: (v) => setState(() => _filter = v),
              onSearch: (v) => setState(() => _search = v),
            ),
          ),
        ),
        const SliverPadding(padding: EdgeInsets.only(top: 14)),
        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_outline,
                        size: 42, color: palette.muted),
                    const SizedBox(height: 8),
                    Text('Nothing to show here',
                        style: TextStyle(
                            fontSize: 13, color: palette.muted)),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            sliver: SliverList.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _ItemCard(
                item: items[i],
                disabled: completed,
                onToggle: () {
                  final next = items[i].status == 'PRESENT'
                      ? 'PENDING'
                      : 'PRESENT';
                  _markItem(items[i], next);
                },
                onSetStatus: (s) => _markItem(items[i], s),
              ),
            ),
          ),
        const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
      ],
    );
  }
}

/// ─── Status tag (badge) ────────────────────────────────────
class _StatusTag extends StatelessWidget {
  final bool completed;
  const _StatusTag({required this.completed});
  @override
  Widget build(BuildContext context) {
    final c = completed ? const Color(0xFF22C55E) : VybixColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
              completed ? Icons.check_circle : Icons.radio_button_checked,
              size: 12,
              color: c),
          const SizedBox(width: 6),
          Text(completed ? 'COMPLETED' : 'IN PROGRESS',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
                color: c,
              )),
        ],
      ),
    );
  }
}

/// ─── Big hero progress card with circular ring ────────────
class _HeroProgress extends StatelessWidget {
  final StockAudit audit;
  final VoidCallback? onBulkMarkPresent;
  final VoidCallback? onComplete;
  const _HeroProgress({
    required this.audit,
    this.onBulkMarkPresent,
    this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final completed = audit.isCompleted;
    final total = audit.total;
    final done = total - audit.pending;
    final pct = total == 0 ? 1.0 : done / total;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: palette.surface,
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ProgressRing(
                value: pct,
                label: total == 0
                    ? '—'
                    : '${(pct * 100).round()}%',
                sub: '$done / $total',
                completed: completed,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      completed
                          ? 'Stock check complete'
                          : audit.pending == 0
                              ? 'Ready to finalize'
                              : 'Verification in progress',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      completed
                          ? 'Finished ${DateFormat('d MMM · HH:mm').format(audit.completedAt!)}'
                          : _elapsed(audit.startedAt),
                      style: TextStyle(
                          fontSize: 12, color: palette.muted),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _StatChip(
                          label: 'Verified',
                          value: audit.present,
                          color: const Color(0xFF22C55E),
                        ),
                        _StatChip(
                          label: 'Pending',
                          value: audit.pending,
                          color: const Color(0xFFF59E0B),
                        ),
                        _StatChip(
                          label: 'Missing',
                          value: audit.missing,
                          color: const Color(0xFFEF4444),
                        ),
                        _StatChip(
                          label: 'Damaged',
                          value: audit.damaged,
                          color: const Color(0xFF8B5CF6),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!completed) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                if (audit.pending > 0)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onBulkMarkPresent,
                      icon: const Icon(Icons.bolt, size: 16),
                      label: Text(
                        'Mark ${audit.pending} remaining as present',
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: VybixColors.primary,
                        side: BorderSide(
                          color:
                              VybixColors.primary.withValues(alpha: 0.5),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                if (audit.pending > 0) const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onComplete,
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Complete'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _elapsed(DateTime start) {
    final d = DateTime.now().difference(start);
    if (d.inMinutes < 1) return 'Just started';
    if (d.inMinutes < 60) return 'Started ${d.inMinutes} min ago';
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    return 'Started ${h}h ${m}m ago';
  }
}

/// ─── Circular progress ring ───────────────────────────────
class _ProgressRing extends StatelessWidget {
  final double value; // 0..1
  final String label;
  final String sub;
  final bool completed;
  const _ProgressRing({
    required this.value,
    required this.label,
    required this.sub,
    required this.completed,
  });

  @override
  Widget build(BuildContext context) {
    final color = completed
        ? const Color(0xFF22C55E)
        : VybixColors.primary;
    return SizedBox(
      width: 104,
      height: 104,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CustomPaint(
              painter: _RingPainter(
                value: value,
                color: color,
                trackColor: context.palette.surface2,
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: color,
                    letterSpacing: -0.5,
                  )),
              const SizedBox(height: 2),
              Text(sub,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: context.palette.muted,
                  )),
            ],
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final Color color;
  final Color trackColor;
  _RingPainter({
    required this.value,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = 9.0;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: (math.min(size.width, size.height) - stroke) / 2,
    );
    final bg = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final fg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [color, color.withValues(alpha: 0.8)],
      ).createShader(rect);
    canvas.drawArc(rect, 0, 2 * math.pi, false, bg);
    if (value > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        value.clamp(0.0, 1.0) * 2 * math.pi,
        false,
        fg,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value || old.color != color;
}

/// ─── Stat chip ────────────────────────────────────────────
class _StatChip extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  const _StatChip(
      {required this.label, required this.value, required this.color});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$value',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: color)),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: color)),
        ],
      ),
    );
  }
}

/// ─── Scan bar ──────────────────────────────────────────────
class _ScanBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focus;
  final VoidCallback onSubmit;
  final String? lastMsg;
  final Color lastColor;
  const _ScanBar({
    required this.controller,
    required this.focus,
    required this.onSubmit,
    required this.lastMsg,
    required this.lastColor,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: lastMsg == null
            ? palette.surface
            : lastColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: lastMsg == null
              ? palette.border
              : lastColor.withValues(alpha: 0.35),
          width: lastMsg == null ? 1 : 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [VybixColors.primary, VybixColors.accent],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.qr_code_scanner,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => onSubmit(),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'Scan or type IMEI / serial — press Enter',
                  ),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 14),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                        RegExp(r'[0-9A-Za-z\-]')),
                  ],
                ),
              ),
              FilledButton(
                onPressed: onSubmit,
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                child: const Text('Mark'),
              ),
            ],
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: lastMsg == null
                ? const SizedBox(key: ValueKey('empty'))
                : Padding(
                    key: const ValueKey('msg'),
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      lastMsg!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: lastColor,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// ─── Filter + search ──────────────────────────────────────
class _FilterStrip extends StatelessWidget {
  final StockAudit audit;
  final String selected;
  final ValueChanged<String> onSelected;
  final ValueChanged<String> onSearch;
  const _FilterStrip({
    required this.audit,
    required this.selected,
    required this.onSelected,
    required this.onSearch,
  });
  @override
  Widget build(BuildContext context) {
    final options = <(String, String, int)>[
      ('ALL', 'All', audit.total),
      ('PENDING', 'Pending', audit.pending),
      ('PRESENT', 'Present', audit.present),
      ('MISSING', 'Missing', audit.missing),
      ('DAMAGED', 'Damaged', audit.damaged),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          onChanged: onSearch,
          decoration: const InputDecoration(
            hintText: 'Search product / IMEI / color',
            prefixIcon: Icon(Icons.search, size: 20),
            isDense: true,
            contentPadding:
                EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final o in options) ...[
                ChoiceChip(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(o.$2),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: (selected == o.$1
                                  ? VybixColors.primary
                                  : context.palette.muted)
                              .withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text('${o.$3}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            )),
                      ),
                    ],
                  ),
                  selected: selected == o.$1,
                  onSelected: (_) => onSelected(o.$1),
                  selectedColor:
                      VybixColors.primary.withValues(alpha: 0.18),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// ─── Item card ────────────────────────────────────────────
class _ItemCard extends StatelessWidget {
  final StockAuditItem item;
  final bool disabled;
  final VoidCallback onToggle;
  final void Function(String status) onSetStatus;
  const _ItemCard({
    required this.item,
    required this.disabled,
    required this.onToggle,
    required this.onSetStatus,
  });

  Color _color() {
    return switch (item.status) {
      'PRESENT' => const Color(0xFF22C55E),
      'MISSING' => const Color(0xFFEF4444),
      'DAMAGED' => const Color(0xFF8B5CF6),
      'EXTRA' => const Color(0xFFF59E0B),
      _ => const Color(0xFF9CA3AF),
    };
  }

  IconData _icon() {
    return switch (item.status) {
      'PRESENT' => Icons.check_circle,
      'MISSING' => Icons.cancel,
      'DAMAGED' => Icons.warning_amber_rounded,
      'EXTRA' => Icons.add_circle,
      _ => Icons.radio_button_unchecked,
    };
  }

  String _label() {
    return switch (item.status) {
      'PRESENT' => 'Present',
      'MISSING' => 'Missing',
      'DAMAGED' => 'Damaged',
      'EXTRA' => 'Extra',
      _ => 'Pending',
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = _color();
    final title = [item.productBrand, item.productModel ?? item.productName]
        .where((e) => e != null && e.isNotEmpty)
        .join(' ');
    final subtitle = [
      if (item.storageGb != null) '${item.storageGb}GB',
      if (item.color != null) item.color!,
      if (item.condition != 'NEW') item.condition,
    ].join(' · ');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: disabled ? null : onToggle,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: item.status == 'PRESENT'
                ? color.withValues(alpha: 0.07)
                : palette.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: item.status == 'PENDING'
                  ? palette.border
                  : color.withValues(alpha: 0.35),
              width: item.status == 'PENDING' ? 1 : 1.4,
            ),
          ),
          child: Row(
            children: [
              // Status indicator
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(_icon(), color: color, size: 22),
              ),
              const SizedBox(width: 12),
              // Product info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title.isEmpty ? item.productName : title,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(_label(),
                              style: TextStyle(
                                fontSize: 10,
                                color: color,
                                fontWeight: FontWeight.w800,
                              )),
                        ),
                      ],
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style: TextStyle(
                              fontSize: 11.5, color: palette.muted)),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.qr_code_2,
                            size: 12, color: palette.muted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            item.identifier,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                              fontFamily: 'monospace',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!disabled)
                PopupMenuButton<String>(
                  tooltip: 'More actions',
                  icon: Icon(Icons.more_vert, color: palette.muted),
                  onSelected: onSetStatus,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'PRESENT',
                      child: Row(children: [
                        Icon(Icons.check_circle,
                            color: Color(0xFF22C55E), size: 16),
                        SizedBox(width: 8),
                        Text('Mark present'),
                      ]),
                    ),
                    const PopupMenuItem(
                      value: 'MISSING',
                      child: Row(children: [
                        Icon(Icons.cancel,
                            color: Color(0xFFEF4444), size: 16),
                        SizedBox(width: 8),
                        Text('Mark missing'),
                      ]),
                    ),
                    const PopupMenuItem(
                      value: 'DAMAGED',
                      child: Row(children: [
                        Icon(Icons.warning_amber_rounded,
                            color: Color(0xFF8B5CF6), size: 16),
                        SizedBox(width: 8),
                        Text('Mark damaged'),
                      ]),
                    ),
                    const PopupMenuItem(
                      value: 'PENDING',
                      child: Row(children: [
                        Icon(Icons.radio_button_unchecked,
                            color: Color(0xFF9CA3AF), size: 16),
                        SizedBox(width: 8),
                        Text('Reset to pending'),
                      ]),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
