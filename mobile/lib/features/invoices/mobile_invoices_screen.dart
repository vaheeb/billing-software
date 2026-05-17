import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/mobile_ui.dart';
import '../auth/auth_controller.dart';
import '../billing/new_bill_screen.dart';
import 'invoice_detail_screen.dart';
import 'invoices_api.dart';

/// Mobile-first Invoices list. Header → search → status pill row →
/// glass list cards. Tapping a card pushes the existing
/// InvoiceDetailScreen.
class MobileInvoicesScreen extends ConsumerStatefulWidget {
  const MobileInvoicesScreen({super.key});
  @override
  ConsumerState<MobileInvoicesScreen> createState() =>
      _MobileInvoicesScreenState();
}

enum _Status {
  all('ALL', 'All', VybixColors.primary, Icons.list_alt_rounded),
  paid('PAID', 'Paid', Color(0xFF22C55E), Icons.check_circle_rounded),
  partial('PARTIALLY_PAID', 'Partial', Color(0xFFF59E0B),
      Icons.hourglass_bottom_rounded),
  issued('ISSUED', 'Pending', Color(0xFF06B6D4), Icons.schedule_rounded),
  cancelled('CANCELLED', 'Cancelled', Color(0xFF94A3B8),
      Icons.cancel_rounded);

  final String wire;
  final String label;
  final Color color;
  final IconData icon;
  const _Status(this.wire, this.label, this.color, this.icon);
}

class _MobileInvoicesScreenState
    extends ConsumerState<MobileInvoicesScreen> {
  _Status _status = _Status.all;
  String? _search;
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

  @override
  Widget build(BuildContext context) {
    final q = InvoicesQuery(search: _search, status: _status.wire);
    final async = ref.watch(invoicesListProvider(q));
    final auth = ref.watch(authControllerProvider);
    final canCreate = auth is AuthSignedIn &&
        auth.user.permissions.contains('invoice.create');

    return Stack(
      children: [
        MobileScaffold(
          title: 'Invoices',
          subtitle: 'Tap an invoice for details, reprint or share.',
          onRefresh: () async => ref.invalidate(invoicesListProvider(q)),
          body: Column(
            children: [
              MobileSearchBar(
                controller: _searchCtrl,
                hint: 'Search by invoice no / customer / phone',
              ),
              MobilePillFilters<_Status>(
                options: [
                  for (final s in _Status.values)
                    PillOption<_Status>(
                      key: s,
                      label: s.label,
                      color: s.color,
                      icon: s.icon,
                    ),
                ],
                value: _status,
                onChanged: (k) => setState(() => _status = k),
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
                  child: Text(
                    'Could not load invoices: $e',
                    style: TextStyle(color: context.palette.muted),
                  ),
                ),
                data: (rows) {
                  if (rows.isEmpty) {
                    return MobileEmptyState(
                      icon: Icons.receipt_long_rounded,
                      title: _search != null
                          ? 'No invoices match "$_search"'
                          : 'No invoices yet',
                      message: _search == null
                          ? 'Create your first bill from the + button below.'
                          : 'Try a different search term.',
                      ctaLabel: canCreate && _search == null
                          ? 'New bill'
                          : null,
                      onCta: canCreate && _search == null
                          ? () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => const NewBillScreen()),
                              )
                          : null,
                    );
                  }
                  return Padding(
                    padding:
                        const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: Column(
                      children: [
                        for (final r in rows) ...[
                          _InvoiceCard(invoice: r),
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
              icon: Icons.add_rounded,
              label: 'New bill',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => const NewBillScreen()),
              ),
            ),
          ),
      ],
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  final InvoiceSummary invoice;
  const _InvoiceCard({required this.invoice});

  Color _statusColor() {
    switch (invoice.status) {
      case 'PAID':
        return const Color(0xFF22C55E);
      case 'PARTIALLY_PAID':
        return const Color(0xFFF59E0B);
      case 'ISSUED':
        return const Color(0xFF06B6D4);
      case 'CANCELLED':
        return const Color(0xFF94A3B8);
    }
    return VybixColors.primary;
  }

  String _statusLabel() {
    switch (invoice.status) {
      case 'PAID':
        return 'Paid';
      case 'PARTIALLY_PAID':
        return 'Partial';
      case 'ISSUED':
        return 'Pending';
      case 'CANCELLED':
        return 'Cancelled';
    }
    return invoice.status;
  }

  IconData _statusIcon() {
    switch (invoice.status) {
      case 'PAID':
        return Icons.check_circle_rounded;
      case 'PARTIALLY_PAID':
        return Icons.hourglass_bottom_rounded;
      case 'ISSUED':
        return Icons.schedule_rounded;
      case 'CANCELLED':
        return Icons.cancel_rounded;
    }
    return Icons.receipt_long_rounded;
  }

  String _money(num v) =>
      NumberFormat.decimalPattern('en_IN').format(v.round());

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = _statusColor();
    final timeAgo = _timeAgo(invoice.issuedAt);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
              builder: (_) => InvoiceDetailScreen(invoiceId: invoice.id)),
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: color.withValues(alpha: 0.30), width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: customer + amount.
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MobileLetterAvatar(
                    name: invoice.displayCustomer,
                    size: 38,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          invoice.displayCustomer,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(Icons.tag_rounded,
                                size: 11, color: palette.muted),
                            const SizedBox(width: 2),
                            Expanded(
                              child: Text(
                                '${invoice.invoiceNo}  ·  $timeAgo',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '₹${_money(invoice.total)}',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      MobileStatusPill(
                        label: _statusLabel(),
                        color: color,
                        icon: _statusIcon(),
                      ),
                    ],
                  ),
                ],
              ),
              if (invoice.balance > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color:
                        const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 13,
                        color: Color(0xFFF59E0B),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Balance due',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFF59E0B),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '₹${_money(invoice.balance)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFF59E0B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _timeAgo(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return DateFormat('d MMM').format(dt);
}
