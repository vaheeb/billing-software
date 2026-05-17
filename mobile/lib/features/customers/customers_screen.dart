import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import '../invoices/invoice_detail_screen.dart';
import 'customers_api.dart';

enum _Tab { all, owing, vip, recent }

const _tabColors = <_Tab, Color>{
  _Tab.all: VybixColors.primary,
  _Tab.owing: Color(0xFFEF4444),
  _Tab.vip: Color(0xFFF59E0B),
  _Tab.recent: Color(0xFF22C55E),
};

/// Currently-open customer id (or null → empty right panel).
/// Lifted to Riverpod so any child widget can request selection.
class _SelectedCustomer extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? id) => state = id;
}

final _selectedCustomerIdProvider =
    NotifierProvider<_SelectedCustomer, String?>(_SelectedCustomer.new);

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String? _search;
  Timer? _debounce;
  final _searchCtrl = TextEditingController();
  _Tab _tab = _Tab.all;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearch);
  }

  @override
  void dispose() {
    _searchCtrl.removeListener(_onSearch);
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 260), () {
      setState(() {
        _search =
            _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim();
      });
    });
  }

  List<Customer> _applyTab(List<Customer> all) {
    switch (_tab) {
      case _Tab.owing:
        final list = all
            .where((c) => (c.totals?.outstanding ?? 0) > 0)
            .toList()
          ..sort((a, b) => (b.totals?.outstanding ?? 0)
              .compareTo(a.totals?.outstanding ?? 0));
        return list;
      case _Tab.vip:
        final list = all
            .where((c) => (c.totals?.purchased ?? 0) >= 50000)
            .toList()
          ..sort((a, b) => (b.totals?.purchased ?? 0)
              .compareTo(a.totals?.purchased ?? 0));
        return list;
      case _Tab.recent:
        final now = DateTime.now();
        return all.where((c) {
          final d = c.totals?.lastPurchaseAt ?? c.createdAt;
          return now.difference(d).inDays <= 30;
        }).toList()
          ..sort((a, b) {
            final aD = a.totals?.lastPurchaseAt ?? a.createdAt;
            final bD = b.totals?.lastPurchaseAt ?? b.createdAt;
            return bD.compareTo(aD);
          });
      case _Tab.all:
        return [...all]
          ..sort((a, b) =>
              a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
  }

  int _tabCount(List<Customer> all, _Tab tab) {
    final now = DateTime.now();
    switch (tab) {
      case _Tab.owing:
        return all.where((c) => (c.totals?.outstanding ?? 0) > 0).length;
      case _Tab.vip:
        return all.where((c) => (c.totals?.purchased ?? 0) >= 50000).length;
      case _Tab.recent:
        return all.where((c) {
          final d = c.totals?.lastPurchaseAt ?? c.createdAt;
          return now.difference(d).inDays <= 30;
        }).length;
      case _Tab.all:
        return all.length;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final canCreate = auth is AuthSignedIn &&
        auth.user.permissions.contains('customer.create');
    final canEdit = auth is AuthSignedIn &&
        auth.user.permissions.contains('customer.edit');
    final async = ref.watch(customersListProvider(_search));

    return Container(
      color: palette.bg,
      child: async.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
              strokeWidth: 2, color: VybixColors.primary),
        ),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$e',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.muted)),
          ),
        ),
        data: (allRows) {
          final filtered = _applyTab(allRows);
          final counts = {
            for (final t in _Tab.values) t: _tabCount(allRows, t),
          };
          final newThisMonth = _newThisMonth(allRows);
          final isWide = MediaQuery.of(context).size.width >= 980;

          // If the currently-selected customer isn't in filtered list,
          // clear the selection so the panel doesn't show stale data.
          final selectedId = ref.watch(_selectedCustomerIdProvider);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (selectedId != null &&
                allRows.every((c) => c.id != selectedId)) {
              ref.read(_selectedCustomerIdProvider.notifier).set(null);
            }
          });

          final list = _ListPane(
            hero: _StatsHero(
              total: allRows.length,
              vip: counts[_Tab.vip] ?? 0,
              owing: counts[_Tab.owing] ?? 0,
              owingTotal: _totalOwing(allRows),
              newThisMonth: newThisMonth,
            ),
            searchCtrl: _searchCtrl,
            selectedTab: _tab,
            onTab: (t) => setState(() => _tab = t),
            counts: counts,
            canCreate: canCreate,
            onAdd: () async {
              await showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => const CustomerFormDialog(),
              );
              ref.invalidate(customersListProvider);
            },
            rows: filtered,
            hasSearchOrFilter: _search != null || _tab != _Tab.all,
            fillPaneWithDetail: isWide, // list fixed-width on wide layout
            onPickCustomer: (c) {
              ref.read(_selectedCustomerIdProvider.notifier).set(c.id);
              // Narrow screens → open modal bottom sheet
              if (!isWide) {
                _openDetailSheet(context, ref, c.id, canEdit: canEdit);
              }
            },
          );

          if (!isWide) return list;

          // Wide layout: list on the left, detail panel on the right.
          // crossAxisAlignment.stretch so the SizedBox gets a tight height;
          // otherwise Column+Expanded(ListView) inside collapses to zero.
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 440, child: list),
              Container(width: 1, color: palette.border),
              Expanded(
                child: selectedId == null
                    ? const _EmptyDetailHint()
                    : CustomerDetailPanel(
                        key: ValueKey(selectedId),
                        customerId: selectedId,
                        canEdit: canEdit,
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  int _newThisMonth(List<Customer> rows) {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    return rows.where((c) => c.createdAt.isAfter(monthStart)).length;
  }

  double _totalOwing(List<Customer> rows) {
    var sum = 0.0;
    for (final c in rows) {
      sum += (c.totals?.outstanding ?? 0);
    }
    return sum;
  }

  void _openDetailSheet(
    BuildContext context,
    WidgetRef ref,
    String customerId, {
    required bool canEdit,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.92,
        child: CustomerDetailPanel(customerId: customerId, canEdit: canEdit),
      ),
    );
  }
}

/// ────────────────────────────────────────────────────────────
/// LEFT PANE  (hero + search + filter pills + list)
/// ────────────────────────────────────────────────────────────
class _ListPane extends StatelessWidget {
  final Widget hero;
  final TextEditingController searchCtrl;
  final _Tab selectedTab;
  final ValueChanged<_Tab> onTab;
  final Map<_Tab, int> counts;
  final bool canCreate;
  final VoidCallback onAdd;
  final List<Customer> rows;
  final bool hasSearchOrFilter;
  final bool fillPaneWithDetail;
  final ValueChanged<Customer> onPickCustomer;

  const _ListPane({
    required this.hero,
    required this.searchCtrl,
    required this.selectedTab,
    required this.onTab,
    required this.counts,
    required this.canCreate,
    required this.onAdd,
    required this.rows,
    required this.hasSearchOrFilter,
    required this.fillPaneWithDetail,
    required this.onPickCustomer,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sticky top block: hero + search + tabs
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Customers',
                        style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4)),
                  ),
                  if (canCreate)
                    FilledButton.icon(
                      onPressed: onAdd,
                      icon: const Icon(Icons.person_add_alt_1, size: 18),
                      label: const Text('Add'),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              hero,
              const SizedBox(height: 14),
              TextField(
                controller: searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Search by name, phone, email…',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () => searchCtrl.clear(),
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 12),
                ),
              ),
              const SizedBox(height: 10),
              _FilterPills(
                selected: selectedTab,
                counts: counts,
                onSelect: onTab,
              ),
            ],
          ),
        ),
        Container(
          height: 1,
          color: palette.border,
          margin: const EdgeInsets.symmetric(horizontal: 20),
        ),
        // Scrollable list
        Expanded(
          child: rows.isEmpty
              ? _EmptyList(
                  filtered: hasSearchOrFilter,
                  tab: selectedTab,
                  onAdd: canCreate ? onAdd : null,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 30),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (_, i) => _CustomerRow(
                    customer: rows[i],
                    onTap: () => onPickCustomer(rows[i]),
                  ),
                ),
        ),
      ],
    );
  }
}

/// ────────────────────────────────────────────────────────────
/// HERO — gradient card with 4 colored stat tiles
/// ────────────────────────────────────────────────────────────
class _StatsHero extends StatelessWidget {
  final int total;
  final int vip;
  final int owing;
  final double owingTotal;
  final int newThisMonth;

  const _StatsHero({
    required this.total,
    required this.vip,
    required this.owing,
    required this.owingTotal,
    required this.newThisMonth,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.compactCurrency(locale: 'en_IN', symbol: '₹');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF6366F1),
            Color(0xFF8B5CF6),
            Color(0xFFEC4899),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _tile(Icons.people_alt_outlined, '$total',
                total == 1 ? 'customer' : 'customers'),
          ),
          _divider(),
          Expanded(
              child: _tile(Icons.workspace_premium, '$vip', 'VIP')),
          _divider(),
          Expanded(
              child: _tile(
                  Icons.hourglass_bottom_outlined,
                  owingTotal > 0 ? fmt.format(owingTotal) : '0',
                  owing == 1 ? '1 owes' : '$owing owe')),
          _divider(),
          Expanded(
              child: _tile(Icons.fiber_new, '$newThisMonth', 'new / month')),
        ],
      ),
    );
  }

  Widget _divider() => Container(
        width: 1,
        height: 36,
        color: Colors.white.withValues(alpha: 0.25),
      );

  Widget _tile(IconData icon, String value, String sub) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.white.withValues(alpha: 0.92)),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              )),
          const SizedBox(height: 1),
          Text(sub,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 10,
                fontWeight: FontWeight.w600,
              )),
        ],
      );
}

/// ────────────────────────────────────────────────────────────
/// FILTER PILLS
/// ────────────────────────────────────────────────────────────
class _FilterPills extends StatelessWidget {
  final _Tab selected;
  final Map<_Tab, int> counts;
  final ValueChanged<_Tab> onSelect;
  const _FilterPills({
    required this.selected,
    required this.counts,
    required this.onSelect,
  });
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _pill('All', _Tab.all),
        _pill('Owing', _Tab.owing),
        _pill('VIP', _Tab.vip),
        _pill('Recent', _Tab.recent),
      ],
    );
  }

  Widget _pill(String label, _Tab tab) {
    final active = selected == tab;
    final color = _tabColors[tab]!;
    return _PillChip(
      label: label,
      count: counts[tab] ?? 0,
      active: active,
      color: color,
      onTap: () => onSelect(tab),
    );
  }
}

class _PillChip extends StatelessWidget {
  final String label;
  final int count;
  final bool active;
  final Color color;
  final VoidCallback onTap;
  const _PillChip({
    required this.label,
    required this.count,
    required this.active,
    required this.color,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: active
          ? color.withValues(alpha: 0.15)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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

/// ────────────────────────────────────────────────────────────
/// LIST ROW — compact chat-style, gradient avatar, tier badge
/// ────────────────────────────────────────────────────────────
class _CustomerRow extends ConsumerWidget {
  final Customer customer;
  final VoidCallback onTap;
  const _CustomerRow({required this.customer, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final t = customer.totals;
    final outstanding = t?.outstanding ?? 0;
    final spent = t?.purchased ?? 0;
    final tier = _tier(spent);
    final (c1, c2) = _avatarPalette(customer.id);
    final isSelected =
        ref.watch(_selectedCustomerIdProvider) == customer.id;

    final owing = outstanding > 0.01;

    return Material(
      color: isSelected
          ? VybixColors.primary.withValues(alpha: 0.10)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: isSelected
                ? Border.all(color: VybixColors.primary, width: 1.2)
                : null,
          ),
          child: Row(
            children: [
              // Avatar
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: [c1, c2]),
                      boxShadow: [
                        BoxShadow(
                          color: c1.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _initials(customer.name),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  if (tier.isNotEmpty)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: _tierColor(tier),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 11),
              // Name + phone
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            customer.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (tier.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          _tierPill(tier),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.call_outlined,
                            size: 11, color: palette.muted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(customer.phone,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.muted,
                                  fontWeight: FontWeight.w500)),
                        ),
                        if (t != null) ...[
                          const SizedBox(width: 8),
                          Icon(Icons.receipt_long_outlined,
                              size: 11, color: palette.muted),
                          const SizedBox(width: 3),
                          Text('${t.invoiceCount}',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: palette.muted,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Right: spend or outstanding
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (owing)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(fmt.format(outstanding),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFDC2626),
                          )),
                    )
                  else
                    Text(fmt.format(spent),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: palette.muted,
                        )),
                  const SizedBox(height: 2),
                  Text(owing ? 'due' : 'spent',
                      style: TextStyle(
                          fontSize: 9.5,
                          letterSpacing: 0.5,
                          fontWeight: FontWeight.w700,
                          color: palette.muted)),
                ],
              ),
            ],
          ),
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

  static String _tier(double spent) {
    if (spent >= 200000) return 'DIAMOND';
    if (spent >= 50000) return 'VIP';
    if (spent >= 10000) return 'GOLD';
    return '';
  }

  static Color _tierColor(String tier) => switch (tier) {
        'DIAMOND' => const Color(0xFF06B6D4),
        'VIP' => const Color(0xFFF59E0B),
        'GOLD' => const Color(0xFFEAB308),
        _ => const Color(0xFF64748B),
      };

  static Widget _tierPill(String tier) {
    final color = _tierColor(tier);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        tier,
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: color,
        ),
      ),
    );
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
}

/// ────────────────────────────────────────────────────────────
/// DETAIL PANEL (inline on wide, bottom-sheet on narrow)
/// ────────────────────────────────────────────────────────────
class CustomerDetailPanel extends ConsumerWidget {
  final String customerId;
  final bool canEdit;
  const CustomerDetailPanel({
    super.key,
    required this.customerId,
    required this.canEdit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerDetailProvider(customerId));
    final palette = context.palette;
    return Container(
      color: palette.surface,
      child: async.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
              strokeWidth: 2, color: VybixColors.primary),
        ),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$e',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.muted)),
          ),
        ),
        data: (d) => _DetailBody(
          detail: d,
          canEdit: canEdit,
          onClose: () {
            // On narrow screens the panel is in a bottom sheet.
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              ref.read(_selectedCustomerIdProvider.notifier).set(null);
            }
          },
          onEdit: () async {
            await showDialog<void>(
              context: context,
              builder: (_) =>
                  CustomerFormDialog(existing: d.customer),
            );
            ref.invalidate(customerDetailProvider(customerId));
            ref.invalidate(customersListProvider);
          },
        ),
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  final CustomerDetail detail;
  final bool canEdit;
  final VoidCallback onClose;
  final VoidCallback onEdit;
  const _DetailBody({
    required this.detail,
    required this.canEdit,
    required this.onClose,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final c = detail.customer;
    final t = detail.totals;
    final (c1, c2) = _CustomerRow._avatarPalette(c.id);
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final tier = _CustomerRow._tier(t.purchased);

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 22, 18, 18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [c1, c2],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    // Big avatar
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.2),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4),
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _CustomerRow._initials(c.name),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(c.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              )),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              if (tier.isNotEmpty) ...[
                                _whiteChip(
                                    Icons.star_rounded, tier),
                                const SizedBox(width: 6),
                              ],
                              _whiteChip(
                                Icons.receipt_long_outlined,
                                '${t.invoiceCount} '
                                '${t.invoiceCount == 1 ? 'bill' : 'bills'}',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: onClose,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        // Body
        SliverPadding(
          padding: const EdgeInsets.all(18),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              // 4 stat tiles
              LayoutBuilder(builder: (_, c) {
                final twoRow = c.maxWidth < 540;
                final tiles = [
                  _stat('Purchased', fmt.format(t.purchased),
                      Icons.shopping_bag_outlined, VybixColors.primary),
                  _stat('Paid', fmt.format(t.paid),
                      Icons.payments_outlined,
                      const Color(0xFF22C55E)),
                  _stat('Outstanding', fmt.format(t.outstanding),
                      Icons.hourglass_bottom,
                      t.outstanding > 0
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF10B981)),
                  _stat('Invoices', '${t.invoiceCount}',
                      Icons.receipt_long,
                      const Color(0xFF8B5CF6)),
                ];
                if (twoRow) {
                  return Column(
                    children: [
                      Row(
                          children: tiles
                              .take(2)
                              .map((t) => Expanded(child: t))
                              .expand((w) sync* {
                                yield w;
                                yield const SizedBox(width: 8);
                              })
                              .toList()
                            ..removeLast()),
                      const SizedBox(height: 8),
                      Row(
                          children: tiles
                              .skip(2)
                              .map((t) => Expanded(child: t))
                              .expand((w) sync* {
                                yield w;
                                yield const SizedBox(width: 8);
                              })
                              .toList()
                            ..removeLast()),
                    ],
                  );
                }
                return Row(
                  children: tiles
                      .map((t) => Expanded(child: t))
                      .expand((w) sync* {
                        yield w;
                        yield const SizedBox(width: 8);
                      })
                      .toList()
                    ..removeLast(),
                );
              }),
              const SizedBox(height: 16),
              // Contact
              _contactCard(context, c),
              const SizedBox(height: 16),
              // Actions
              Row(
                children: [
                  if (canEdit)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit'),
                      ),
                    ),
                  if (canEdit) const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: c.phone));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Phone copied'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Copy phone'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // Invoices
              Row(
                children: [
                  const Text('Recent invoices',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: palette.muted.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text('${detail.invoices.length}',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: palette.muted)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (detail.invoices.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 20),
                  decoration: BoxDecoration(
                    color: palette.muted.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: palette.border),
                  ),
                  child: Center(
                    child: Text('No invoices yet',
                        style: TextStyle(
                            fontSize: 13, color: palette.muted)),
                  ),
                )
              else
                ...detail.invoices.take(12).map(
                      (inv) => _invoiceRow(context, inv),
                    ),
              const SizedBox(height: 30),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _stat(String label, String value, IconData icon, Color color) =>
      Builder(builder: (context) {
        final palette = context.palette;
        return Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            color: palette.surface,
            border: Border.all(color: palette.border, width: 0.6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(icon, size: 14, color: color),
              ),
              const SizedBox(height: 8),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  )),
              const SizedBox(height: 1),
              Text(label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: palette.muted,
                  )),
            ],
          ),
        );
      });

  Widget _contactCard(BuildContext context, Customer c) {
    final palette = context.palette;
    final rows = <Widget>[];
    void add(IconData icon, String label, String? value) {
      if (value == null || value.isEmpty) return;
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 15, color: palette.muted),
            const SizedBox(width: 10),
            SizedBox(
              width: 70,
              child: Text(label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: palette.muted,
                  )),
            ),
            Expanded(
              child: Text(value,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ));
    }

    add(Icons.call, 'Phone', c.phone);
    add(Icons.call_outlined, 'Alt phone', c.altPhone);
    add(Icons.email_outlined, 'Email', c.email);
    add(Icons.account_balance_outlined, 'GSTIN', c.gstin);
    add(
      Icons.location_on_outlined,
      'Address',
      [
        if (c.address?.isNotEmpty == true) c.address,
        if (c.city?.isNotEmpty == true) c.city,
        if (c.pincode?.isNotEmpty == true) c.pincode,
      ].whereType<String>().join(', '),
    );
    add(Icons.notes_outlined, 'Notes', c.notes);

    if (rows.isEmpty) {
      rows.add(Text('No additional contact details.',
          style: TextStyle(fontSize: 12.5, color: palette.muted)));
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border, width: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );
  }

  Widget _invoiceRow(BuildContext context, CustomerInvoice inv) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dFmt = DateFormat('dd MMM yyyy');
    final (statusLabel, statusColor) = switch (inv.status) {
      'PAID' => ('Paid', const Color(0xFF22C55E)),
      'PARTIALLY_PAID' => ('Partial', const Color(0xFFF59E0B)),
      'ISSUED' => ('Open', const Color(0xFF6366F1)),
      'CANCELLED' => ('Void', const Color(0xFF94A3B8)),
      _ => (inv.status, palette.muted),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => InvoiceDetailScreen(invoiceId: inv.id),
          )),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              border: Border.all(color: palette.border, width: 0.6),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Icon(Icons.receipt_long,
                      size: 16, color: statusColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(inv.invoiceNo,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'monospace',
                          )),
                      const SizedBox(height: 1),
                      Text(
                        '${dFmt.format(inv.issuedAt)}  ·  ${inv.paymentMode}',
                        style: TextStyle(
                            fontSize: 11, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(fmt.format(inv.total),
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800)),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color:
                            statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(statusLabel,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: statusColor,
                          )),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _whiteChip(IconData icon, String label) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: Colors.white.withValues(alpha: 0.3), width: 0.6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: Colors.white),
            const SizedBox(width: 4),
            Text(label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                )),
          ],
        ),
      );
}

/// ────────────────────────────────────────────────────────────
/// EMPTY STATES
/// ────────────────────────────────────────────────────────────
class _EmptyDetailHint extends StatelessWidget {
  const _EmptyDetailHint();
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      color: palette.surface,
      alignment: Alignment.center,
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    VybixColors.primary.withValues(alpha: 0.2),
                    const Color(0xFFEC4899).withValues(alpha: 0.2),
                  ],
                ),
              ),
              child: const Icon(Icons.person_search,
                  size: 48, color: VybixColors.primary),
            ),
            const SizedBox(height: 16),
            const Text('Pick a customer',
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(
                'Tap any row on the left to see their bills, '
                'outstanding balance and contact details — right here, '
                'without leaving the page.',
                textAlign: TextAlign.center,
                style:
                    TextStyle(fontSize: 13, color: palette.muted, height: 1.5)),
          ],
        ),
      ),
    );
  }
}

class _EmptyList extends StatelessWidget {
  final bool filtered;
  final _Tab tab;
  final VoidCallback? onAdd;
  const _EmptyList({
    required this.filtered,
    required this.tab,
    this.onAdd,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final title = filtered
        ? 'Nothing matches'
        : 'No customers yet';
    final sub = filtered
        ? switch (tab) {
            _Tab.owing => 'No one currently owes money. 🎉',
            _Tab.vip => 'No VIP customers yet — they hit VIP at ₹50k spend.',
            _Tab.recent =>
              'No customers have bought anything in the last 30 days.',
            _Tab.all => 'Try a different search term.',
          }
        : 'Add your first customer to start tracking bills, '
            'outstandings and lifetime spend.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.people_outline, size: 44, color: palette.muted),
            const SizedBox(height: 10),
            Text(title,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(sub,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12.5, color: palette.muted, height: 1.4)),
            if (onAdd != null && !filtered) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('Add customer'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// ────────────────────────────────────────────────────────────
/// CUSTOMER FORM DIALOG — unchanged from before
/// ────────────────────────────────────────────────────────────
class CustomerFormDialog extends ConsumerStatefulWidget {
  final Customer? existing;
  const CustomerFormDialog({super.key, this.existing});
  @override
  ConsumerState<CustomerFormDialog> createState() =>
      _CustomerFormDialogState();
}

class _CustomerFormDialogState extends ConsumerState<CustomerFormDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _phone = TextEditingController(text: widget.existing?.phone);
  late final _alt = TextEditingController(text: widget.existing?.altPhone);
  late final _email = TextEditingController(text: widget.existing?.email);
  late final _gstin = TextEditingController(text: widget.existing?.gstin);
  late final _address =
      TextEditingController(text: widget.existing?.address);
  late final _city = TextEditingController(text: widget.existing?.city);
  late final _pincode =
      TextEditingController(text: widget.existing?.pincode);
  late final _notes = TextEditingController(text: widget.existing?.notes);
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _alt,
      _email,
      _gstin,
      _address,
      _city,
      _pincode,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      if (_alt.text.trim().isNotEmpty) 'altPhone': _alt.text.trim(),
      if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
      if (_gstin.text.trim().isNotEmpty) 'gstin': _gstin.text.trim(),
      if (_address.text.trim().isNotEmpty) 'address': _address.text.trim(),
      if (_city.text.trim().isNotEmpty) 'city': _city.text.trim(),
      if (_pincode.text.trim().isNotEmpty) 'pincode': _pincode.text.trim(),
      if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
    };
    try {
      if (widget.existing == null) {
        await ref.read(customersApiProvider).create(body);
      } else {
        await ref.read(customersApiProvider).update(widget.existing!.id, body);
      }
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(widget.existing == null
                ? 'Customer added'
                : 'Customer updated')),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Save failed';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(widget.existing == null ? 'Add customer' : 'Edit customer'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextFormField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(12),
                      ],
                      decoration:
                          const InputDecoration(labelText: 'Phone *'),
                      validator: (v) => (v == null || v.trim().length < 6)
                          ? 'Enter a valid phone'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _alt,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(12),
                      ],
                      decoration: const InputDecoration(
                          labelText: 'Alt phone'),
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _gstin,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'GSTIN'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _address,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Address'),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextFormField(
                      controller: _city,
                      decoration:
                          const InputDecoration(labelText: 'City'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _pincode,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration:
                          const InputDecoration(labelText: 'PIN code'),
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: Text(_loading
              ? 'Saving…'
              : (widget.existing == null ? 'Add' : 'Save')),
        ),
      ],
    );
  }
}
