import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import 'invoice_detail_screen.dart';
import 'invoices_api.dart';

/// Status filters — each has its own accent colour so the pill row reads
/// at a glance and status badges anywhere else in the screen can reuse it.
enum _Status {
  all('ALL', 'All', VybixColors.primary),
  paid('PAID', 'Paid', Color(0xFF22C55E)),
  partial('PARTIALLY_PAID', 'Partially paid', Color(0xFFF59E0B)),
  issued('ISSUED', 'Issued', Color(0xFF06B6D4)),
  cancelled('CANCELLED', 'Cancelled', Color(0xFF94A3B8));

  final String wire;
  final String label;
  final Color color;
  const _Status(this.wire, this.label, this.color);
}

/// Currently-open invoice id (or null → empty right panel).
class _SelectedInvoice extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? id) => state = id;
}

final _selectedInvoiceIdProvider =
    NotifierProvider<_SelectedInvoice, String?>(_SelectedInvoice.new);

class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key});
  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen> {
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
    final palette = context.palette;
    final q = InvoicesQuery(search: _search, status: _status.wire);
    final async = ref.watch(invoicesListProvider(q));
    final isWide = MediaQuery.of(context).size.width >= 1100;
    final selectedId = ref.watch(_selectedInvoiceIdProvider);

    // Clear stale selection if the filtered list no longer contains it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final rows = async.whenOrNull(data: (r) => r);
      if (rows != null &&
          selectedId != null &&
          rows.every((r) => r.id != selectedId)) {
        ref.read(_selectedInvoiceIdProvider.notifier).set(null);
      }
    });

    final list = _ListPane(
      async: async,
      query: q,
      searchCtrl: _searchCtrl,
      search: _search,
      status: _status,
      onStatus: (s) => setState(() => _status = s),
      isWide: isWide,
      onPickInvoice: (inv) {
        ref.read(_selectedInvoiceIdProvider.notifier).set(inv.id);
        if (!isWide) {
          _openDetailSheet(context, inv.id);
        }
      },
    );

    if (!isWide) return Container(color: palette.bg, child: list);

    return Container(
      color: palette.bg,
      child: Row(
        // Stretch so the SizedBox gets TIGHT height (= row height).
        // Without this, the SizedBox only constrains width, passes a loose
        // 0..∞ height down, and the inner Column's Expanded(ListView)
        // collapses to zero height → invoice rows render invisibly.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 480, child: list),
          Container(width: 1, color: palette.border),
          Expanded(
            child: selectedId == null
                ? const _EmptyDetailHint()
                : InvoiceDetailPanel(
                    key: ValueKey(selectedId),
                    invoiceId: selectedId,
                    onClose: () => ref
                        .read(_selectedInvoiceIdProvider.notifier)
                        .set(null),
                  ),
          ),
        ],
      ),
    );
  }

  void _openDetailSheet(BuildContext context, String invoiceId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.92,
        child: InvoiceDetailPanel(
          invoiceId: invoiceId,
          onClose: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }
}

/// ─── Left pane: hero + search + filter pills + list ─────────
class _ListPane extends StatelessWidget {
  final AsyncValue<List<InvoiceSummary>> async;
  final InvoicesQuery query;
  final TextEditingController searchCtrl;
  final String? search;
  final _Status status;
  final ValueChanged<_Status> onStatus;
  final bool isWide;
  final ValueChanged<InvoiceSummary> onPickInvoice;
  const _ListPane({
    required this.async,
    required this.query,
    required this.searchCtrl,
    required this.search,
    required this.status,
    required this.onStatus,
    required this.isWide,
    required this.onPickInvoice,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(11),
                      gradient: const LinearGradient(colors: [
                        Color(0xFF6366F1),
                        Color(0xFF8B5CF6),
                      ]),
                      boxShadow: [
                        BoxShadow(
                          color: VybixColors.primary
                              .withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.list_alt,
                        color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Text('Invoices',
                            style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4)),
                        SizedBox(height: 1),
                        Text('Tap any row to see the bill detail — no new page.',
                            style: TextStyle(fontSize: 12, height: 1.3)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              async.when(
                loading: () => const _HeroSkeleton(),
                error: (_, _) => const SizedBox.shrink(),
                data: (rows) => _SummaryStrip(invoices: rows),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Search invoice / customer / phone',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            searchCtrl.clear();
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
                    for (final s in _Status.values)
                      _FilterPill(
                        label: s.label,
                        color: s.color,
                        count: _count(rows, s),
                        active: status == s,
                        onTap: () => onStatus(s),
                      ),
                  ],
                ),
                orElse: () => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        Container(
            height: 1,
            color: palette.border,
            margin: const EdgeInsets.symmetric(horizontal: 22)),
        Expanded(
          child: async.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: VybixColors.primary),
              ),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(20),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('$e'),
                ),
              ),
            ),
            data: (rows) {
              if (rows.isEmpty) {
                return _EmptyList(
                  filtered: search != null || status != _Status.all,
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _InvoiceRow(
                  invoice: rows[i],
                  onTap: () => onPickInvoice(rows[i]),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  int _count(List<InvoiceSummary> all, _Status s) {
    if (s == _Status.all) return all.length;
    return all.where((i) => i.status == s.wire).length;
  }
}

/// ─── Hero: 4 gradient stat tiles ────────────────────────────
class _SummaryStrip extends StatelessWidget {
  final List<InvoiceSummary> invoices;
  const _SummaryStrip({required this.invoices});

  @override
  Widget build(BuildContext context) {
    double total = 0;
    double paid = 0;
    double pending = 0;
    int paidCount = 0;
    int pendingCount = 0;
    for (final i in invoices) {
      total += i.total;
      paid += i.amountPaid;
      pending += i.balance;
      if (i.status == 'PAID') paidCount++;
      if ((i.status == 'PARTIALLY_PAID' || i.status == 'ISSUED') &&
          i.balance > 0) {
        pendingCount++;
      }
    }
    final fmt = NumberFormat.compactCurrency(locale: 'en_IN', symbol: '₹');
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF6366F1),
            Color(0xFF8B5CF6),
            Color(0xFF06B6D4),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: VybixColors.primary.withValues(alpha: 0.3),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            const Positioned(
              right: -10,
              top: -10,
              child: Opacity(
                opacity: 0.15,
                child: Icon(Icons.receipt_long,
                    size: 160, color: Colors.white),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(builder: (_, c) {
                final wide = c.maxWidth > 420;
                final tiles = [
                  _tile(Icons.receipt_long, 'Invoices',
                      '${invoices.length}', 'shown'),
                  _tile(Icons.currency_rupee, 'Value',
                      fmt.format(total), 'of bills'),
                  _tile(Icons.check_circle_outline, 'Paid',
                      fmt.format(paid), '$paidCount invoices'),
                  _tile(Icons.hourglass_bottom, 'Pending',
                      fmt.format(pending),
                      pendingCount == 1 ? '1 due' : '$pendingCount due'),
                ];
                if (wide) {
                  return Row(
                    children: [
                      for (int i = 0; i < tiles.length; i++) ...[
                        Expanded(child: tiles[i]),
                        if (i < tiles.length - 1)
                          Container(
                            width: 1,
                            height: 44,
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            color:
                                Colors.white.withValues(alpha: 0.22),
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
                    const SizedBox(height: 12),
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
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                    width: 0.6),
              ),
              child: Icon(icon, size: 14, color: Colors.white),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  )),
            ),
          ]),
          const SizedBox(height: 6),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              )),
          const SizedBox(height: 1),
          Text(sub,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              )),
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
          borderRadius: BorderRadius.circular(18),
        ),
      );
}

/// ─── Filter pill ────────────────────────────────────────────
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

/// ─── Invoice row ────────────────────────────────────────────
class _InvoiceRow extends ConsumerWidget {
  final InvoiceSummary invoice;
  final VoidCallback onTap;
  const _InvoiceRow({required this.invoice, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final selected =
        ref.watch(_selectedInvoiceIdProvider) == invoice.id;

    final (statusLabel, statusColor) = switch (invoice.status) {
      'PAID' => ('Paid', const Color(0xFF22C55E)),
      'PARTIALLY_PAID' => ('Partial', const Color(0xFFF59E0B)),
      'ISSUED' => ('Issued', const Color(0xFF06B6D4)),
      'CANCELLED' => ('Cancelled', const Color(0xFF94A3B8)),
      'REFUNDED' => ('Refunded', const Color(0xFF8B5CF6)),
      _ => (invoice.status, palette.muted),
    };

    return Material(
      color: selected
          ? VybixColors.primary.withValues(alpha: 0.10)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        // Stack: the outer AnimatedContainer has a UNIFORM border (required
        // by Flutter whenever BorderRadius is set — a mixed-width Border
        // silently fails to paint and collapses the row to zero height).
        // The thick status-colour bar is painted on top as a Positioned
        // child.
        child: Stack(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected ? VybixColors.primary : palette.border,
                  width: selected ? 1.3 : 0.6,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 11, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        gradient: LinearGradient(colors: [
                          statusColor,
                          Color.lerp(
                              statusColor, Colors.white, 0.22)!,
                        ]),
                        boxShadow: [
                          BoxShadow(
                            color:
                                statusColor.withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.receipt_long,
                          color: Colors.white, size: 17),
                    ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(invoice.invoiceNo,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      fontFamily: 'monospace',
                                      letterSpacing: 0.2,
                                    ),
                                    overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 1.5),
                                Row(
                                  children: [
                                    Icon(Icons.person_outline,
                                        size: 11, color: palette.muted),
                                    const SizedBox(width: 3),
                                    Flexible(
                                      child: Text(
                                          invoice.displayCustomer,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: palette.muted,
                                          )),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(fmt.format(invoice.total),
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2)),
                              const SizedBox(height: 2),
                              _StatusPill(
                                  label: statusLabel, color: statusColor),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _MetaChip(
                            icon: Icons.schedule,
                            text: DateFormat('d MMM · h:mm a')
                                .format(invoice.issuedAt),
                          ),
                          const SizedBox(width: 6),
                          _MetaChip(
                            icon: _paymentIcon(invoice.paymentMode),
                            text: _paymentLabel(invoice.paymentMode),
                          ),
                          if (invoice.branchCode != null) ...[
                            const SizedBox(width: 6),
                            _MetaChip(
                              icon: Icons.account_tree_outlined,
                              text: invoice.branchCode!,
                            ),
                          ],
                          const Spacer(),
                          if (invoice.balance > 0 &&
                              invoice.status != 'CANCELLED')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                'Due ${fmt.format(invoice.balance)}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            // Status accent bar — painted over the left edge of the card.
            Positioned(
              left: 0,
              top: 6,
              bottom: 6,
              child: Container(
                width: 4,
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(3),
                    bottomLeft: Radius.circular(3),
                    topRight: Radius.circular(3),
                    bottomRight: Radius.circular(3),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _paymentIcon(String mode) => switch (mode) {
        'CASH' => Icons.payments,
        'UPI' => Icons.qr_code_2,
        'CARD' => Icons.credit_card,
        'BANK_TRANSFER' => Icons.account_balance,
        'CREDIT' => Icons.schedule,
        'MIXED' => Icons.layers,
        _ => Icons.attach_money,
      };

  String _paymentLabel(String m) => switch (m) {
        'CASH' => 'Cash',
        'UPI' => 'UPI',
        'CARD' => 'Card',
        'BANK_TRANSFER' => 'Bank',
        'CREDIT' => 'Credit',
        'MIXED' => 'Mixed',
        _ => m,
      };
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _MetaChip({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: palette.muted.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10.5, color: palette.muted),
          const SizedBox(width: 3),
          Text(text,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: palette.muted,
              )),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  const _StatusPill({required this.label, required this.color});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
            color: color,
          )),
    );
  }
}

/// ─── Empty states ──────────────────────────────────────────
class _EmptyList extends StatelessWidget {
  final bool filtered;
  const _EmptyList({required this.filtered});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [
                  VybixColors.primary.withValues(alpha: 0.2),
                  const Color(0xFF06B6D4).withValues(alpha: 0.2),
                ]),
              ),
              child: const Icon(Icons.receipt_long_outlined,
                  size: 32, color: VybixColors.primary),
            ),
            const SizedBox(height: 12),
            Text(filtered ? 'Nothing matches' : 'No invoices yet',
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              filtered
                  ? 'Try a different search or clear the status filter.'
                  : 'Create your first bill from Sales → New Bill.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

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
                    const Color(0xFF8B5CF6).withValues(alpha: 0.2),
                  ],
                ),
              ),
              child: const Icon(Icons.receipt_long,
                  size: 48, color: VybixColors.primary),
            ),
            const SizedBox(height: 16),
            const Text('Pick an invoice',
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(
                'Tap any row on the left to see the bill detail, '
                'line items, payments and print options — right here, '
                'without leaving this page.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13, color: palette.muted, height: 1.5)),
          ],
        ),
      ),
    );
  }
}
