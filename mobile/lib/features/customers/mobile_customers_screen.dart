import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/mobile_ui.dart';
import '../auth/auth_controller.dart';
import 'customers_api.dart';
import 'customers_screen.dart' show CustomerFormDialog, CustomerDetailPanel;

/// Mobile-first Customers list. Search → filter pills (All / Owes /
/// Top buyer / New) → letter-avatar cards with stats. Tap → detail
/// in modal bottom sheet. + button = new customer dialog.
class MobileCustomersScreen extends ConsumerStatefulWidget {
  const MobileCustomersScreen({super.key});
  @override
  ConsumerState<MobileCustomersScreen> createState() =>
      _MobileCustomersScreenState();
}

enum _Tab { all, owes, topBuyer, newCust }

class _MobileCustomersScreenState
    extends ConsumerState<MobileCustomersScreen> {
  String? _search;
  _Tab _tab = _Tab.all;
  Timer? _debounce;
  final _searchCtrl = TextEditingController();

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
        _search = _searchCtrl.text.trim().isEmpty
            ? null
            : _searchCtrl.text.trim();
      });
    });
  }

  bool _matches(Customer c, _Tab tab) {
    final t = c.totals;
    switch (tab) {
      case _Tab.all:
        return true;
      case _Tab.owes:
        return (t?.outstanding ?? 0) > 0.5;
      case _Tab.topBuyer:
        return (t?.purchased ?? 0) >= 50000;
      case _Tab.newCust:
        final now = DateTime.now();
        final since = DateTime(now.year, now.month, 1);
        return c.createdAt.isAfter(since);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(customersListProvider(_search));
    final auth = ref.watch(authControllerProvider);
    final canCreate = auth is AuthSignedIn &&
        auth.user.permissions.contains('customer.manage');
    final canEdit = canCreate;

    void openAdd() async {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const CustomerFormDialog(),
      );
      ref.invalidate(customersListProvider);
    }

    void openDetail(String id) {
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
          child: CustomerDetailPanel(customerId: id, canEdit: canEdit),
        ),
      );
    }

    return Stack(
      children: [
        MobileScaffold(
          title: 'Customers',
          subtitle: 'Search, view dues, call or message in one tap.',
          onRefresh: () async => ref.invalidate(customersListProvider),
          body: Column(
            children: [
              MobileSearchBar(
                controller: _searchCtrl,
                hint: 'Search by name / phone / GSTIN',
              ),
              MobilePillFilters<_Tab>(
                options: _tabOptions(async),
                value: _tab,
                onChanged: (t) => setState(() => _tab = t),
              ),
              const SizedBox(height: 8),
              async.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Center(
                    child: CircularProgressIndicator(
                        color: VybixColors.primary),
                  ),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Could not load: $e',
                      style: TextStyle(color: context.palette.muted)),
                ),
                data: (rows) {
                  final filtered =
                      rows.where((c) => _matches(c, _tab)).toList();
                  if (filtered.isEmpty) {
                    return MobileEmptyState(
                      icon: Icons.people_alt_rounded,
                      title: _search != null
                          ? 'No customers match'
                          : _tab == _Tab.all
                              ? 'No customers yet'
                              : 'No customers in this filter',
                      message: _search == null && _tab == _Tab.all
                          ? 'Add your first customer to start tracking purchases & dues.'
                          : 'Try another search or filter.',
                      ctaLabel: canCreate && _tab == _Tab.all
                          ? 'Add customer'
                          : null,
                      onCta: canCreate && _tab == _Tab.all ? openAdd : null,
                    );
                  }
                  return Padding(
                    padding:
                        const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: Column(
                      children: [
                        for (final c in filtered) ...[
                          _CustomerCard(
                            customer: c,
                            onTap: () => openDetail(c.id),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        if (canCreate)
          Positioned(
            right: 16,
            bottom: 12,
            child: MobileGradientFab(
              icon: Icons.person_add_alt_1_rounded,
              label: 'Add',
              onTap: openAdd,
            ),
          ),
      ],
    );
  }

  List<PillOption<_Tab>> _tabOptions(AsyncValue<List<Customer>> async) {
    final all = async.whenOrNull(data: (r) => r) ?? const <Customer>[];
    int count(_Tab t) => all.where((c) => _matches(c, t)).length;
    return [
      PillOption(
          key: _Tab.all,
          label: 'All',
          color: VybixColors.primary,
          icon: Icons.people_alt_rounded,
          badge: count(_Tab.all)),
      PillOption(
          key: _Tab.owes,
          label: 'Owes',
          color: const Color(0xFFF59E0B),
          icon: Icons.account_balance_wallet_rounded,
          badge: count(_Tab.owes)),
      PillOption(
          key: _Tab.topBuyer,
          label: 'Top buyer',
          color: const Color(0xFF22C55E),
          icon: Icons.workspace_premium_rounded,
          badge: count(_Tab.topBuyer)),
      PillOption(
          key: _Tab.newCust,
          label: 'New',
          color: const Color(0xFFEC4899),
          icon: Icons.fiber_new_rounded,
          badge: count(_Tab.newCust)),
    ];
  }
}

class _CustomerCard extends StatelessWidget {
  final Customer customer;
  final VoidCallback onTap;
  const _CustomerCard({required this.customer, required this.onTap});

  String _money(num v) =>
      NumberFormat.decimalPattern('en_IN').format(v.round());

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final t = customer.totals;
    final owes = (t?.outstanding ?? 0) > 0.5;
    final lastP = t?.lastPurchaseAt;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: owes
                  ? const Color(0xFFF59E0B).withValues(alpha: 0.30)
                  : palette.border,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              MobileLetterAvatar(name: customer.name),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(Icons.phone_rounded,
                            size: 11, color: palette.muted),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            lastP != null
                                ? '${customer.phone}  ·  ${_ago(lastP)}'
                                : customer.phone,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: palette.muted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (owes)
                          MobileStatusPill(
                            label: 'Owes ₹${_money(t!.outstanding)}',
                            color: const Color(0xFFF59E0B),
                            icon: Icons.warning_amber_rounded,
                          ),
                        if (!owes && (t?.purchased ?? 0) > 0)
                          MobileStatusPill(
                            label:
                                'Bought ₹${_money(t!.purchased)}',
                            color: const Color(0xFF22C55E),
                            icon: Icons.shopping_bag_rounded,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _ActionIcon(
                icon: Icons.call_rounded,
                color: const Color(0xFF22C55E),
                onTap: () => launchUrl(Uri.parse('tel:${customer.phone}')),
              ),
              const SizedBox(width: 4),
              _ActionIcon(
                icon: Icons.chat_rounded,
                color: const Color(0xFF22C55E),
                onTap: () => launchUrl(Uri.parse(
                    'https://wa.me/${customer.phone.replaceAll(RegExp(r'[^0-9]'), '')}')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _ActionIcon(
      {required this.icon, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.14),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          child: Icon(icon, size: 17, color: color),
        ),
      ),
    );
  }
}

String _ago(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inDays < 1) return 'today';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
  return DateFormat('d MMM').format(d);
}
