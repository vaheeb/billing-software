import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../_shared/ledger_confirm_dialog.dart';
import '../billing/billing_subscription_api.dart' as billing;
import '../billing/plan_lock_chip.dart';
import 'staff_api.dart';

enum _StaffFilter { all, active, owes, disabled }

const _filterColors = <_StaffFilter, Color>{
  _StaffFilter.all: VybixColors.primary,
  _StaffFilter.active: Color(0xFF22C55E),
  _StaffFilter.owes: Color(0xFFF59E0B),
  _StaffFilter.disabled: Color(0xFF94A3B8),
};

const _filterLabels = <_StaffFilter, String>{
  _StaffFilter.all: 'All',
  _StaffFilter.active: 'Active',
  _StaffFilter.owes: 'Owes salary',
  _StaffFilter.disabled: 'Disabled',
};

class StaffScreen extends ConsumerStatefulWidget {
  const StaffScreen({super.key});
  @override
  ConsumerState<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends ConsumerState<StaffScreen> {
  _StaffFilter _filter = _StaffFilter.all;
  String _search = '';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matches(StaffMember s) {
    final q = _search.trim().toLowerCase();
    if (q.isNotEmpty) {
      final hay =
          '${s.name} ${s.phone} ${s.roleName ?? ""} ${s.branchName ?? ""}'
              .toLowerCase();
      if (!hay.contains(q)) return false;
    }
    final due = (s.monthlySalary ?? 0) - s.paidThisMonth;
    switch (_filter) {
      case _StaffFilter.all:
        return true;
      case _StaffFilter.active:
        return s.active;
      case _StaffFilter.disabled:
        return !s.active;
      case _StaffFilter.owes:
        return s.active && (s.monthlySalary ?? 0) > 0 && due > 0.5;
    }
  }

  int _count(List<StaffMember> all, _StaffFilter f) {
    final saved = _filter;
    _filter = f;
    final n = all.where(_matches).length;
    _filter = saved;
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(staffListProvider);
    final palette = context.palette;
    // GROWTH=2 users, BUSINESS=5, ENTERPRISE=unlimited. We show the
    // upgrade chip when the staff count is at-or-above the cap of the
    // current plan. Server still enforces the hard 402.
    final staffCount = async.whenOrNull(data: (l) => l.length) ?? 0;
    final isBusiness = isPlanAtLeast(ref, billing.ShopPlan.business);
    final isEnterprise = isPlanAtLeast(ref, billing.ShopPlan.enterprise);
    final atCap = isEnterprise
        ? false
        : isBusiness
            ? staffCount >= 5
            : staffCount >= 2;
    final upgradeTo = isBusiness ? 'Enterprise' : 'Business';
    return Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async => ref.invalidate(staffListProvider),
        child: ListView(
          padding: const EdgeInsets.all(24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            // ── Title row ────────────────────────────
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Staff',
                          style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4)),
                      const SizedBox(height: 2),
                      Text(
                        'Your team — roles, working hours, and monthly salary tracking.',
                        style: TextStyle(
                            fontSize: 13, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                if (atCap) ...[
                  PlanLockChip(requiredPlan: upgradeTo),
                  const SizedBox(width: 8),
                ],
                FilledButton.icon(
                  onPressed:
                      atCap ? null : () => _openAddStaff(context, ref),
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('Add staff'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            async.when(
              loading: () => const _HeroSkeleton(),
              error: (_, _) => const SizedBox.shrink(),
              data: (rows) => _TeamHero(rows: rows),
            ),
            const SizedBox(height: 16),
            // ── Search + filters ─────────────────────
            TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: 'Search by name, phone, role or branch',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _search.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _search = '');
                        },
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            async.maybeWhen(
              data: (rows) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in _StaffFilter.values)
                    _FilterPill(
                      label: _filterLabels[f]!,
                      color: _filterColors[f]!,
                      count: _count(rows, f),
                      active: _filter == f,
                      onTap: () => setState(() => _filter = f),
                    ),
                ],
              ),
              orElse: () => const SizedBox.shrink(),
            ),
            const SizedBox(height: 16),
            async.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: VybixColors.primary)),
              ),
              error: (e, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('$e'),
                ),
              ),
              data: (allStaff) {
                final staff = allStaff.where(_matches).toList();
                if (staff.isEmpty) {
                  return _EmptyState(
                    hasFilter: _search.isNotEmpty ||
                        _filter != _StaffFilter.all,
                    onAdd: () => _openAddStaff(context, ref),
                  );
                }
                return Column(
                  children: [
                    for (final s in staff) ...[
                      _StaffCard(staff: s),
                      const SizedBox(height: 12),
                    ],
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

/// ─── Team hero ──────────────────────────────────────────────
class _TeamHero extends StatelessWidget {
  final List<StaffMember> rows;
  const _TeamHero({required this.rows});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.compactCurrency(locale: 'en_IN', symbol: '₹');
    var monthlyPayroll = 0.0;
    var paidThisMonth = 0.0;
    var due = 0.0;
    var activeCount = 0;
    for (final s in rows) {
      if (s.active) activeCount++;
      final salary = s.monthlySalary ?? 0;
      if (s.active && salary > 0) {
        monthlyPayroll += salary;
        paidThisMonth += s.paidThisMonth;
        final d = salary - s.paidThisMonth;
        if (d > 0) due += d;
      }
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF8B5CF6),
            Color(0xFF6366F1),
            Color(0xFF06B6D4),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.32),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            const Positioned(
              right: -10,
              top: -10,
              child: Opacity(
                opacity: 0.18,
                child: Icon(Icons.groups, size: 160, color: Colors.white),
              ),
            ),
            const Positioned(
              right: 90,
              bottom: -30,
              child: Opacity(
                opacity: 0.10,
                child: Icon(Icons.payments_outlined,
                    size: 200, color: Colors.white),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: LayoutBuilder(builder: (_, c) {
                final wide = c.maxWidth > 720;
                final tiles = [
                  _tile(Icons.groups_2, 'Team',
                      '${rows.length}',
                      activeCount == rows.length
                          ? 'all active'
                          : '$activeCount active'),
                  _tile(Icons.account_balance_wallet_outlined,
                      'Monthly payroll',
                      fmt.format(monthlyPayroll), 'planned'),
                  _tile(Icons.check_circle_outline, 'Paid this month',
                      fmt.format(paidThisMonth), 'so far'),
                  _tile(Icons.hourglass_bottom, 'Still owed',
                      fmt.format(due),
                      due > 0
                          ? 'pending payments'
                          : 'all caught up'),
                ];
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < tiles.length; i++) ...[
                        Expanded(child: tiles[i]),
                        if (i < tiles.length - 1)
                          Container(
                            width: 1,
                            height: 56,
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12),
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                      ],
                    ],
                  );
                }
                return Column(
                  children: [
                    Row(children: [
                      Expanded(child: tiles[0]),
                      const SizedBox(width: 12),
                      Expanded(child: tiles[1]),
                    ]),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(child: tiles[2]),
                      const SizedBox(width: 12),
                      Expanded(child: tiles[3]),
                    ]),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(IconData icon, String label, String value, String sub) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                    width: 0.6),
              ),
              child: Icon(icon, color: Colors.white, size: 16),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  )),
            ),
          ]),
          const SizedBox(height: 8),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              )),
          const SizedBox(height: 1),
          Text(sub,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600)),
        ],
      );
}

class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();
  @override
  Widget build(BuildContext context) => Container(
        height: 120,
        decoration: BoxDecoration(
          color: VybixColors.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
        ),
      );
}

class _EmptyState extends StatelessWidget {
  final bool hasFilter;
  final VoidCallback onAdd;
  const _EmptyState({required this.hasFilter, required this.onAdd});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [
                VybixColors.primary.withValues(alpha: 0.2),
                const Color(0xFF06B6D4).withValues(alpha: 0.2),
              ]),
            ),
            child: const Icon(Icons.groups,
                size: 36, color: VybixColors.primary),
          ),
          const SizedBox(height: 12),
          Text(hasFilter ? 'Nothing matches' : 'No staff yet',
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            hasFilter
                ? 'Try clearing the filters or search.'
                : 'Add your first team member to start tracking salaries and working hours.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: palette.muted),
          ),
          if (!hasFilter) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.person_add_alt_1, size: 18),
              label: const Text('Add staff'),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final Color color;
  final int count;
  final bool active;
  final VoidCallback onTap;
  const _FilterPill({
    required this.label,
    required this.color,
    required this.count,
    required this.active,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: active ? color.withValues(alpha: 0.15) : Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active ? color : palette.border,
              width: active ? 1.4 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: active ? color : palette.muted,
                  )),
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: active
                      ? color.withValues(alpha: 0.2)
                      : palette.muted.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('$count',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: active ? color : palette.muted,
                    )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StaffCard extends ConsumerWidget {
  final StaffMember staff;
  const _StaffCard({required this.staff});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final expected = staff.monthlySalary ?? 0;
    final paid = staff.paidThisMonth;
    final due = (expected - paid).clamp(0.0, double.infinity);
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final progress = expected > 0 ? (paid / expected).clamp(0.0, 1.0) : 0.0;
    final (c1, c2) = _avatarPalette(staff.id);
    final roleColor = _roleColor(staff.roleName);

    // Card accent: red if disabled, amber if owes salary, green otherwise
    final accent = !staff.active
        ? const Color(0xFF94A3B8)
        : (due > 0.5 && expected > 0
            ? const Color(0xFFF59E0B)
            : const Color(0xFF22C55E));

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border, width: 0.6),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header strip with avatar gradient
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    accent.withValues(alpha: 0.10),
                    accent.withValues(alpha: 0.02),
                  ],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                border: Border(
                  bottom: BorderSide(color: palette.border, width: 0.5),
                ),
              ),
              child: Row(
                children: [
                  // Gradient avatar
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [c1, c2],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: c1.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _initials(staff.name),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(staff.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                    color: staff.active
                                        ? null
                                        : palette.muted,
                                  )),
                            ),
                            const SizedBox(width: 8),
                            _MiniPill(
                                label: staff.roleName ?? 'Staff',
                                color: roleColor),
                            if (!staff.active) ...[
                              const SizedBox(width: 6),
                              const _MiniPill(
                                  label: 'Disabled',
                                  color: Color(0xFF94A3B8)),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(Icons.call_outlined,
                                size: 11, color: palette.muted),
                            const SizedBox(width: 4),
                            Text(staff.phone,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.muted,
                                  fontWeight: FontWeight.w600,
                                )),
                            if (staff.branchName != null) ...[
                              const SizedBox(width: 10),
                              Icon(Icons.location_on_outlined,
                                  size: 11, color: palette.muted),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(staff.branchName!,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: palette.muted,
                                      fontWeight: FontWeight.w600,
                                    )),
                              ),
                            ],
                            if (staff.joinedOn != null) ...[
                              const SizedBox(width: 10),
                              Icon(Icons.event_outlined,
                                  size: 11, color: palette.muted),
                              const SizedBox(width: 4),
                              Text(
                                  'since ${DateFormat('MMM yyyy').format(staff.joinedOn!)}',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: palette.muted,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert, color: palette.muted),
                    onSelected: (v) async {
                      if (v == 'pay') {
                        _openRecordPayment(context, ref, staff);
                      } else if (v == 'disable' || v == 'enable') {
                        await ref
                            .read(staffApiProvider)
                            .setActive(staff.id, v == 'enable');
                        ref.invalidate(staffListProvider);
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                          value: 'pay',
                          child: Row(children: [
                            Icon(Icons.payments_outlined, size: 16),
                            SizedBox(width: 8),
                            Text('Record salary payment'),
                          ])),
                      PopupMenuItem(
                        value: staff.active ? 'disable' : 'enable',
                        child: Row(children: [
                          Icon(
                              staff.active
                                  ? Icons.block
                                  : Icons.check_circle_outline,
                              size: 16),
                          const SizedBox(width: 8),
                          Text(staff.active ? 'Disable' : 'Enable'),
                        ]),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Body — 4 stat tiles
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: LayoutBuilder(builder: (context, c) {
                final wide = c.maxWidth > 560;
                final tiles = [
                  _StatTile(
                    icon: Icons.payments_outlined,
                    label: 'Monthly salary',
                    value: expected == 0 ? 'Not set' : fmt.format(expected),
                    color: const Color(0xFF6366F1),
                    muted: expected == 0,
                  ),
                  _StatTile(
                    icon: Icons.schedule,
                    label: 'Hours this month',
                    value: '${staff.hoursThisMonth.toStringAsFixed(1)} h',
                    sub: '${staff.workingHoursPerDay.toStringAsFixed(0)}h/day target',
                    color: const Color(0xFF06B6D4),
                  ),
                  _StatTile(
                    icon: Icons.check_circle_outline,
                    label: 'Paid${staff.period.isNotEmpty ? " (${staff.period})" : ""}',
                    value: fmt.format(paid),
                    color: const Color(0xFF22C55E),
                  ),
                  _StatTile(
                    icon: due > 0.5
                        ? Icons.hourglass_bottom
                        : Icons.celebration_outlined,
                    label: due > 0.5 ? 'Owed to staff' : 'Status',
                    value: expected == 0
                        ? '—'
                        : (due > 0.5 ? fmt.format(due) : 'All paid'),
                    color: expected == 0
                        ? const Color(0xFF94A3B8)
                        : (due > 0.5
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF22C55E)),
                    highlight: due > 0.5,
                  ),
                ];
                if (wide) {
                  return Row(
                    children: [
                      for (int i = 0; i < tiles.length; i++) ...[
                        Expanded(child: tiles[i]),
                        if (i < tiles.length - 1)
                          const SizedBox(width: 10),
                      ],
                    ],
                  );
                }
                return Column(children: [
                  Row(children: [
                    Expanded(child: tiles[0]),
                    const SizedBox(width: 10),
                    Expanded(child: tiles[1]),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: tiles[2]),
                    const SizedBox(width: 10),
                    Expanded(child: tiles[3]),
                  ]),
                ]);
              }),
            ),
            // Salary progress bar — only if a monthly salary is set
            if (expected > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text('Salary progress this month',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              color: palette.muted,
                            )),
                        const Spacer(),
                        Text(
                          '${(progress * 100).toStringAsFixed(0)}%',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        backgroundColor:
                            palette.muted.withValues(alpha: 0.12),
                        valueColor: AlwaysStoppedAnimation(accent),
                      ),
                    ),
                    if (due > 0.5 && staff.active) ...[
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _openRecordPayment(context, ref, staff),
                          icon: const Icon(Icons.payments, size: 16),
                          label: Text('Pay ${fmt.format(due)}'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: accent,
                            side: BorderSide(
                                color: accent.withValues(alpha: 0.5)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts.last[0]).toUpperCase();
  }

  static (Color, Color) _avatarPalette(String seed) {
    var hash = 0;
    for (final c in seed.codeUnits) {
      hash = (hash * 31 + c) & 0x7fffffff;
    }
    const pairs = <(Color, Color)>[
      (Color(0xFF6366F1), Color(0xFF22D3EE)),
      (Color(0xFF8B5CF6), Color(0xFFEC4899)),
      (Color(0xFF22C55E), Color(0xFF06B6D4)),
      (Color(0xFFF59E0B), Color(0xFFEF4444)),
      (Color(0xFF06B6D4), Color(0xFF6366F1)),
      (Color(0xFFEC4899), Color(0xFFF59E0B)),
    ];
    return pairs[hash % pairs.length];
  }

  static Color _roleColor(String? roleName) {
    final n = (roleName ?? '').toLowerCase();
    if (n.contains('owner')) return const Color(0xFF8B5CF6);
    if (n.contains('manager')) return const Color(0xFF6366F1);
    if (n.contains('cashier')) return const Color(0xFF06B6D4);
    if (n.contains('tech')) return const Color(0xFF22C55E);
    if (n.contains('staff')) return const Color(0xFF64748B);
    return VybixColors.primary;
  }
}

/// Compact colored stat tile used inside each staff card.
class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? sub;
  final Color color;
  final bool highlight;
  final bool muted;
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.sub,
    this.highlight = false,
    this.muted = false,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: highlight ? 0.13 : 0.07),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: color.withValues(alpha: highlight ? 0.4 : 0.2),
          width: 0.6,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(icon, size: 13, color: color),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 0.4,
                    fontWeight: FontWeight.w700,
                    color: palette.muted,
                  )),
            ),
          ]),
          const SizedBox(height: 6),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: muted ? palette.muted : color,
                letterSpacing: -0.3,
              )),
          if (sub != null) ...[
            const SizedBox(height: 1),
            Text(sub!,
                style: TextStyle(
                  fontSize: 10,
                  color: palette.muted,
                  fontWeight: FontWeight.w600,
                )),
          ],
        ],
      ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  final String label;
  final Color color;
  const _MiniPill({required this.label, required this.color});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
            color: color,
          )),
    );
  }
}

/// ─── Add staff modal ────────────────────────────────────────────
Future<void> _openAddStaff(BuildContext context, WidgetRef ref) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _AddStaffDialog(),
  );
  ref.invalidate(staffListProvider);
}

class _AddStaffDialog extends ConsumerStatefulWidget {
  const _AddStaffDialog();

  @override
  ConsumerState<_AddStaffDialog> createState() => _AddStaffDialogState();
}

class _AddStaffDialogState extends ConsumerState<_AddStaffDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _salary = TextEditingController();
  final _hours = TextEditingController(text: '9');
  DateTime? _joinedOn;
  String? _roleId;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _password, _salary, _hours]) {
      c.dispose();
    }
    super.dispose();
  }

  String _gen() {
    const chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
    final rand = DateTime.now().millisecondsSinceEpoch;
    final buf = StringBuffer();
    for (int i = 0; i < 8; i++) {
      buf.write(chars[(rand + i * 31) % chars.length]);
    }
    return buf.toString();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_roleId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick a role')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(staffApiProvider).create(CreateStaffRequest(
            name: _name.text.trim(),
            phone: _phone.text.trim(),
            email: _email.text.trim().isEmpty ? null : _email.text.trim(),
            password: _password.text,
            roleId: _roleId!,
            joinedOn: _joinedOn,
            monthlySalary: _salary.text.trim().isEmpty
                ? null
                : double.tryParse(_salary.text.trim()),
            workingHoursPerDay: double.tryParse(_hours.text.trim()) ?? 9,
          ));
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Staff added. Login phone: ${_phone.text.trim()}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed to add staff';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rolesAsync = ref.watch(shopRolesProvider);
    return Dialog(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.person_add, size: 20),
                      const SizedBox(width: 8),
                      const Text('Add new staff',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800)),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _labeled(
                    'Name *',
                    TextFormField(
                      controller: _name,
                      validator: (v) => (v == null || v.trim().length < 2)
                          ? 'Required'
                          : null,
                    ),
                  ),
                  _row([
                    _labeled(
                      'Phone *',
                      TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(12),
                        ],
                        validator: (v) =>
                            (v == null || v.trim().length < 6)
                                ? 'Enter phone'
                                : null,
                      ),
                    ),
                    _labeled(
                      'Email (optional)',
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                      ),
                    ),
                  ]),
                  _row([
                    _labeled(
                      'Password *',
                      TextFormField(
                        controller: _password,
                        validator: (v) =>
                            (v == null || v.length < 6) ? 'Min 6 chars' : null,
                        decoration: InputDecoration(
                          suffixIcon: IconButton(
                            tooltip: 'Generate',
                            icon: const Icon(Icons.password, size: 18),
                            onPressed: () =>
                                setState(() => _password.text = _gen()),
                          ),
                        ),
                      ),
                    ),
                    _labeled(
                      'Role *',
                      rolesAsync.when(
                        loading: () => const SizedBox(
                          height: 50,
                          child: Center(
                              child: CircularProgressIndicator(
                                  strokeWidth: 2)),
                        ),
                        error: (e, _) => Text('$e'),
                        data: (roles) => DropdownButtonFormField<String>(
                          initialValue: _roleId,
                          items: [
                            for (final r in roles)
                              DropdownMenuItem(
                                value: r.id,
                                child: Text(r.name),
                              ),
                          ],
                          onChanged: (v) => setState(() => _roleId = v),
                          decoration: const InputDecoration(
                            hintText: 'Select role',
                          ),
                        ),
                      ),
                    ),
                  ]),
                  _row([
                    _labeled(
                      'Monthly salary (₹)',
                      TextFormField(
                        controller: _salary,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                    _labeled(
                      'Hours per day',
                      TextFormField(
                        controller: _hours,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                  ]),
                  _labeled(
                    'Joined on',
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _joinedOn ?? DateTime.now(),
                          firstDate: DateTime(2015),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setState(() => _joinedOn = picked);
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          suffixIcon:
                              Icon(Icons.calendar_today, size: 18),
                        ),
                        child: Text(
                          _joinedOn == null
                              ? 'Pick a date'
                              : DateFormat('d MMM yyyy').format(_joinedOn!),
                          style: TextStyle(
                            color: _joinedOn == null
                                ? context.palette.muted
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: _loading ? null : _submit,
                      icon: _loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check),
                      label: Text(_loading ? 'Adding…' : 'Add staff'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _labeled(String label, Widget field) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: context.palette.muted,
              )),
          const SizedBox(height: 6),
          field,
        ],
      ),
    );
  }

  Widget _row(List<Widget> children) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 440) {
        return Column(children: children);
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            Expanded(child: children[i]),
            if (i < children.length - 1) const SizedBox(width: 14),
          ],
        ],
      );
    });
  }
}

/// ─── Record salary payment modal ────────────────────────────────
Future<void> _openRecordPayment(
    BuildContext context, WidgetRef ref, StaffMember staff) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _RecordPaymentDialog(staff: staff),
  );
  ref.invalidate(staffListProvider);
}

class _RecordPaymentDialog extends ConsumerStatefulWidget {
  final StaffMember staff;
  const _RecordPaymentDialog({required this.staff});

  @override
  ConsumerState<_RecordPaymentDialog> createState() =>
      _RecordPaymentDialogState();
}

class _RecordPaymentDialogState
    extends ConsumerState<_RecordPaymentDialog> {
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  String _period = DateFormat('yyyy-MM').format(DateTime.now());
  String _mode = 'CASH';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.staff.monthlySalary != null) {
      final due = widget.staff.monthlySalary! - widget.staff.paidThisMonth;
      if (due > 0) _amount.text = due.toStringAsFixed(0);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amt = double.tryParse(_amount.text.trim());
    if (amt == null || amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid amount')),
      );
      return;
    }
    final ans = await showLedgerConfirmDialog(
      context,
      kind: LedgerKind.expense,
      amount: amt,
      paymentMode: _mode,
      category: 'Salary',
      summary:
          'Salary paid to ${widget.staff.name} (${widget.staff.phone}) for $_period',
    );
    if (ans == null) return;
    setState(() => _loading = true);
    try {
      await ref.read(staffApiProvider).recordPayment(
            widget.staff.id,
            RecordPaymentRequest(
              period: _period,
              amount: amt,
              mode: _mode,
              notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
              recordAsExpense: ans,
            ),
          );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              ans
                  ? 'Recorded ₹${_amount.text} for ${widget.staff.name} · logged as Expense'
                  : 'Recorded ₹${_amount.text} for ${widget.staff.name}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    return Dialog(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.payments, size: 20),
                  const SizedBox(width: 8),
                  const Text('Record salary payment',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.surface2,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: VybixColors.primary
                          .withValues(alpha: 0.15),
                      child: Text(
                        widget.staff.name.substring(0, 1).toUpperCase(),
                        style: const TextStyle(
                          color: VybixColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.staff.name,
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700)),
                          Text(
                            widget.staff.monthlySalary != null
                                ? 'Salary: ${fmt.format(widget.staff.monthlySalary)}'
                                : 'No salary set',
                            style: TextStyle(
                                fontSize: 11, color: palette.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _Label('For period'),
              const SizedBox(height: 6),
              InkWell(
                onTap: () async {
                  final parts = _period.split('-');
                  final init = DateTime(
                      int.parse(parts[0]), int.parse(parts[1]));
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: init,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                    initialDatePickerMode: DatePickerMode.year,
                  );
                  if (picked != null) {
                    setState(() =>
                        _period = DateFormat('yyyy-MM').format(picked));
                  }
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    suffixIcon: Icon(Icons.calendar_today, size: 18),
                  ),
                  child: Text(
                    DateFormat('MMMM yyyy').format(DateTime.parse(
                        '$_period-01')),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _Label('Amount (₹) *'),
              const SizedBox(height: 6),
              TextField(
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    prefixText: '₹ '),
              ),
              const SizedBox(height: 12),
              _Label('Payment mode'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final m in const [
                    ('CASH', 'Cash'),
                    ('UPI', 'UPI'),
                    ('BANK_TRANSFER', 'Bank'),
                    ('OTHER', 'Other'),
                  ])
                    ChoiceChip(
                      label: Text(m.$2),
                      selected: _mode == m.$1,
                      onSelected: (_) => setState(() => _mode = m.$1),
                      selectedColor:
                          VybixColors.primary.withValues(alpha: 0.15),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _Label('Notes (optional)'),
              const SizedBox(height: 6),
              TextField(
                controller: _notes,
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: _loading ? null : _submit,
                  icon: _loading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check),
                  label: Text(_loading ? 'Saving…' : 'Record payment'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: context.palette.muted,
        ));
  }
}
