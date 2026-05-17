import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../staff/staff_api.dart';
import 'activity_api.dart';

/// Owner-facing audit log screen — every interesting action across the
/// shop, with filters by staff member, severity, kind and date range.
class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final summary = ref.watch(activitySummaryProvider);
    final list = ref.watch(activityListProvider);

    return Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(activityListProvider);
          ref.invalidate(activitySummaryProvider);
        },
        child: ListView(
          padding: const EdgeInsets.all(24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const Text('Activity logs',
                style: TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(
              'Every important action across your shop — voided bills, '
              'unusual discounts, stock mismatches and more.',
              style: TextStyle(fontSize: 13, color: palette.muted),
            ),
            const SizedBox(height: 18),

            // ── Summary tiles ──────────────────────────────────────
            summary.when(
              loading: () => const SizedBox(
                height: 80,
                child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary),
                ),
              ),
              error: (e, _) => _ErrorBox(text: '$e'),
              data: (s) => _SummaryStrip(summary: s),
            ),
            const SizedBox(height: 16),

            // ── Filters ────────────────────────────────────────────
            const _FilterBar(),
            const SizedBox(height: 14),

            // ── List ───────────────────────────────────────────────
            list.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary),
                ),
              ),
              error: (e, _) => _ErrorBox(text: '$e'),
              data: (rows) {
                if (rows.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.history,
                                size: 40, color: palette.muted),
                            const SizedBox(height: 10),
                            Text(
                              'No activity matches your filters yet.',
                              style: TextStyle(color: palette.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final r in rows) _EntryTile(entry: r),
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

/// ─── Summary banner ─────────────────────────────────────────
class _SummaryStrip extends StatelessWidget {
  final ActivitySummary summary;
  const _SummaryStrip({required this.summary});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, c) {
      final wide = c.maxWidth > 540;
      final cells = [
        _StatCard(
          label: 'Alerts',
          value: '${summary.alertLast30}',
          subtitle: 'last 30 days',
          icon: Icons.warning_rounded,
          tint: const Color(0xFFEF4444),
        ),
        _StatCard(
          label: 'Warnings',
          value: '${summary.warnLast30}',
          subtitle: 'last 30 days',
          icon: Icons.error_outline_rounded,
          tint: const Color(0xFFF59E0B),
        ),
        _StatCard(
          label: 'Info events',
          value: '${summary.infoLast30}',
          subtitle: 'last 30 days',
          icon: Icons.history_rounded,
          tint: const Color(0xFF06B6D4),
        ),
      ];
      if (!wide) {
        return Column(
          children: [
            for (final c in cells) ...[
              c,
              const SizedBox(height: 8),
            ],
          ],
        );
      }
      return Row(
        children: [
          for (int i = 0; i < cells.length; i++) ...[
            Expanded(child: cells[i]),
            if (i < cells.length - 1) const SizedBox(width: 10),
          ],
        ],
      );
    });
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color tint;
  const _StatCard({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.tint,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.10),
        border: Border.all(
            color: tint.withValues(alpha: 0.35), width: 0.8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: tint, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: tint,
                    )),
                Text(value,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                    )),
                Text(subtitle,
                    style: TextStyle(
                        fontSize: 10.5,
                        color: context.palette.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ─── Filter bar ─────────────────────────────────────────────
class _FilterBar extends ConsumerWidget {
  const _FilterBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final filter = ref.watch(activityFilterProvider);
    final staffAsync = ref.watch(staffListProvider);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Severity pills
          for (final s in [
            null,
            ActivitySeverity.alert,
            ActivitySeverity.warn,
            ActivitySeverity.info,
          ])
            _FilterPill(
              label: s == null ? 'All' : _sevLabel(s),
              icon: s == null ? Icons.all_inclusive : _sevIcon(s),
              tint: s == null ? VybixColors.primary : _sevColor(s),
              active: filter.severity == s,
              onTap: () {
                ref.read(activityFilterProvider.notifier).state =
                    filter.copyWith(
                  severity: s,
                  clearSeverity: s == null,
                );
              },
            ),
          // Staff dropdown
          staffAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (staff) => _StaffDropdown(
              staff: staff,
              currentUserId: filter.userId,
              onChanged: (id) {
                ref.read(activityFilterProvider.notifier).state =
                    filter.copyWith(
                  userId: id,
                  clearUser: id == null,
                );
              },
            ),
          ),
          // Date range
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_month, size: 14),
            label: Text(
              filter.from == null
                  ? 'Any date'
                  : '${DateFormat('d MMM').format(filter.from!)} – '
                      '${DateFormat('d MMM').format(filter.to ?? DateTime.now())}',
            ),
            onPressed: () async {
              final picked = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
                initialDateRange: filter.from != null && filter.to != null
                    ? DateTimeRange(
                        start: filter.from!, end: filter.to!)
                    : null,
              );
              if (picked != null) {
                ref.read(activityFilterProvider.notifier).state =
                    filter.copyWith(
                  from: picked.start,
                  to: picked.end,
                );
              }
            },
          ),
          if (!filter.isEmpty)
            TextButton.icon(
              icon: const Icon(Icons.clear, size: 14),
              label: const Text('Clear filters'),
              onPressed: () {
                ref.read(activityFilterProvider.notifier).state =
                    const ActivityFilter();
              },
            ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color tint;
  final bool active;
  final VoidCallback onTap;
  const _FilterPill({
    required this.label,
    required this.icon,
    required this.tint,
    required this.active,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: active ? tint.withValues(alpha: 0.16) : palette.surface2,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 14, color: active ? tint : palette.muted),
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: active ? tint : palette.muted,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

class _StaffDropdown extends StatelessWidget {
  final List<StaffMember> staff;
  final String? currentUserId;
  final ValueChanged<String?> onChanged;
  const _StaffDropdown({
    required this.staff,
    required this.currentUserId,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: currentUserId,
          hint: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.person_outline, size: 14),
              SizedBox(width: 6),
              Text('Any staff',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700)),
            ],
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Any staff',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700)),
            ),
            for (final s in staff)
              DropdownMenuItem<String?>(
                value: s.id,
                child: Text(s.name,
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700)),
              ),
          ],
          onChanged: onChanged,
          isDense: true,
        ),
      ),
    );
  }
}

/// ─── Single entry tile ──────────────────────────────────────
class _EntryTile extends StatelessWidget {
  final ActivityEntry entry;
  const _EntryTile({required this.entry});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tint = _sevColor(entry.severity);
    final fmt = DateFormat('d MMM, HH:mm');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: palette.surface,
          border: Border.all(
            color: entry.severity == ActivitySeverity.alert
                ? tint.withValues(alpha: 0.45)
                : palette.border,
            width: entry.severity == ActivitySeverity.alert ? 1.0 : 0.6,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(_kindIcon(entry.kind), size: 18, color: tint),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _sevLabel(entry.severity).toUpperCase(),
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: tint,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(_humanKind(entry.kind),
                          style: TextStyle(
                              fontSize: 11,
                              color: palette.muted,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(entry.summary,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      )),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.person_outline,
                          size: 12, color: palette.muted),
                      const SizedBox(width: 3),
                      Text(entry.userName ?? '—',
                          style: TextStyle(
                              fontSize: 11.5, color: palette.muted)),
                      if (entry.branchName != null) ...[
                        const SizedBox(width: 12),
                        Icon(Icons.storefront_outlined,
                            size: 12, color: palette.muted),
                        const SizedBox(width: 3),
                        Text(entry.branchName!,
                            style: TextStyle(
                                fontSize: 11.5,
                                color: palette.muted)),
                      ],
                      const Spacer(),
                      Text(fmt.format(entry.createdAt.toLocal()),
                          style: TextStyle(
                              fontSize: 11,
                              color: palette.muted,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ─── Severity / kind helpers ────────────────────────────────
String _sevLabel(ActivitySeverity s) => switch (s) {
      ActivitySeverity.info => 'Info',
      ActivitySeverity.warn => 'Warn',
      ActivitySeverity.alert => 'Alert',
    };
IconData _sevIcon(ActivitySeverity s) => switch (s) {
      ActivitySeverity.info => Icons.history_rounded,
      ActivitySeverity.warn => Icons.error_outline_rounded,
      ActivitySeverity.alert => Icons.warning_rounded,
    };
Color _sevColor(ActivitySeverity s) => switch (s) {
      ActivitySeverity.info => const Color(0xFF06B6D4),
      ActivitySeverity.warn => const Color(0xFFF59E0B),
      ActivitySeverity.alert => const Color(0xFFEF4444),
    };

IconData _kindIcon(String kind) => switch (kind) {
      'INVOICE_CREATE' => Icons.receipt_long_outlined,
      'INVOICE_VOID' => Icons.cancel_outlined,
      'INVOICE_REPRINT' => Icons.print_outlined,
      'EXCHANGE_CREATE' => Icons.swap_horiz_rounded,
      'RETURN_CREATE' => Icons.assignment_return_outlined,
      'UNUSUAL_DISCOUNT' => Icons.local_offer_outlined,
      'STOCK_AUDIT_OPEN' => Icons.fact_check_outlined,
      'STOCK_AUDIT_CLOSE' => Icons.task_alt_rounded,
      'STOCK_MISMATCH' => Icons.warning_amber_rounded,
      'STOCK_ADJUSTMENT' => Icons.tune_rounded,
      'EXPENSE_CREATE' || 'EXPENSE_DELETE' => Icons.payments_outlined,
      'INCOME_CREATE' || 'INCOME_DELETE' => Icons.savings_outlined,
      'PURCHASE_CREATE' => Icons.local_shipping_outlined,
      'SUPPLIER_PAYMENT' => Icons.account_balance_wallet_outlined,
      'USED_PHONE_PAYMENT' => Icons.phone_android,
      'SALARY_PAYMENT' => Icons.person_pin_outlined,
      'STAFF_CREATE' => Icons.person_add_alt_1,
      'STAFF_DEACTIVATE' => Icons.person_off_outlined,
      'ROLE_CHANGE' => Icons.shield_moon_outlined,
      'PASSWORD_CHANGE' => Icons.password_rounded,
      'LOGIN' => Icons.login_rounded,
      'BRANCH_CREATE' => Icons.add_business_outlined,
      'BRANCH_ENTER' => Icons.travel_explore,
      'BRANCH_EXIT' => Icons.logout_rounded,
      'SETTINGS_CHANGE' => Icons.tune,
      _ => Icons.event_note_outlined,
    };

String _humanKind(String kind) {
  // Convert "INVOICE_VOID" → "Invoice void"
  final s = kind.replaceAll('_', ' ').toLowerCase();
  if (s.isEmpty) return s;
  return s[0].toUpperCase() + s.substring(1);
}

class _ErrorBox extends StatelessWidget {
  final String text;
  const _ErrorBox({required this.text});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(text,
            style: const TextStyle(color: Color(0xFFEF4444))),
      ),
    );
  }
}
