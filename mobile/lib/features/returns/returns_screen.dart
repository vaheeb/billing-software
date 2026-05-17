import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../_shared/ledger_confirm_dialog.dart';
import '../auth/auth_controller.dart';
import 'returns_api.dart';

class ReturnsScreen extends ConsumerStatefulWidget {
  const ReturnsScreen({super.key});
  @override
  ConsumerState<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends ConsumerState<ReturnsScreen> {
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
    final auth = ref.watch(authControllerProvider);
    final canCreate = auth is AuthSignedIn &&
        auth.user.permissions.contains('return.create');
    final async = ref.watch(returnsListProvider(_search));

    return Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async => ref.invalidate(returnsListProvider(_search)),
        child: ListView(
          padding: const EdgeInsets.all(24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            // ── Title row ──
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Sales Returns',
                          style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4)),
                      const SizedBox(height: 2),
                      Text(
                        'Take items back, refund the customer, restock if usable.',
                        style:
                            TextStyle(fontSize: 13, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                if (canCreate)
                  FilledButton.icon(
                    onPressed: () async {
                      await showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => const NewReturnDialog(),
                      );
                      ref.invalidate(returnsListProvider);
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('New return'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            async.when(
              loading: () => const _HeroSkeleton(),
              error: (_, _) => const SizedBox.shrink(),
              data: (rows) => _ReturnsHero(rows: rows),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText:
                    'Search return no, invoice, customer name or phone',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () => _searchCtrl.clear(),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 16),
            async.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary),
                ),
              ),
              error: (e, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('$e'),
                ),
              ),
              data: (rows) {
                if (rows.isEmpty) {
                  return _EmptyReturns(hasSearch: _search != null);
                }
                return Column(
                  children: [
                    for (final r in rows) ...[
                      _ReturnCard(row: r),
                      const SizedBox(height: 10),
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

/// ─── Hero with totals ────────────────────────────────────────
class _ReturnsHero extends StatelessWidget {
  final List<SalesReturnSummary> rows;
  const _ReturnsHero({required this.rows});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.compactCurrency(locale: 'en_IN', symbol: '₹');
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    var thisMonth = 0;
    var totalRefunded = 0.0;
    var thisMonthRefund = 0.0;
    final reasons = <String, int>{};
    for (final r in rows) {
      totalRefunded += r.totalRefund;
      reasons[r.reason] = (reasons[r.reason] ?? 0) + 1;
      if (r.createdAt.isAfter(monthStart)) {
        thisMonth++;
        thisMonthRefund += r.totalRefund;
      }
    }
    String topReason = 'None yet';
    if (reasons.isNotEmpty) {
      final top = reasons.entries
          .reduce((a, b) => a.value >= b.value ? a : b);
      topReason = _humanizeReason(top.key);
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFEF4444),
            Color(0xFFF97316),
            Color(0xFFF59E0B),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEF4444).withValues(alpha: 0.3),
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
                child: Icon(Icons.assignment_return_rounded,
                    size: 160, color: Colors.white),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: LayoutBuilder(builder: (_, c) {
                final wide = c.maxWidth > 720;
                final tiles = [
                  _tile(Icons.assignment_return_rounded, 'Returns',
                      '${rows.length}', '$thisMonth this month'),
                  _tile(Icons.payments_outlined, 'Refunded',
                      fmt.format(totalRefunded), 'all-time'),
                  _tile(Icons.calendar_month_rounded, 'This month',
                      fmt.format(thisMonthRefund), 'refunded'),
                  _tile(Icons.help_outline_rounded, 'Top reason',
                      topReason, 'most common'),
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

  Widget _tile(IconData icon, String label, String value, String sub) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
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
          ],
        ),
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
}

String _humanizeReason(String wire) => switch (wire) {
      'CHANGE_OF_MIND' => 'Change of mind',
      'DEFECTIVE' => 'Defective',
      'WRONG_ITEM' => 'Wrong item',
      'WARRANTY_REPLACEMENT' => 'Warranty',
      _ => 'Other',
    };

class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();
  @override
  Widget build(BuildContext context) => Container(
        height: 120,
        decoration: BoxDecoration(
          color: const Color(0xFFEF4444).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
        ),
      );
}

class _EmptyReturns extends StatelessWidget {
  final bool hasSearch;
  const _EmptyReturns({required this.hasSearch});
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
              color: const Color(0xFFEF4444).withValues(alpha: 0.12),
            ),
            child: const Icon(Icons.assignment_return_rounded,
                size: 36, color: Color(0xFFEF4444)),
          ),
          const SizedBox(height: 12),
          Text(hasSearch ? 'Nothing matches' : 'No returns yet',
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            hasSearch
                ? 'Try clearing the search.'
                : 'When a customer brings something back, hit "New return" to refund and restock.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: palette.muted),
          ),
        ],
      ),
    );
  }
}

/// ─── Return card ─────────────────────────────────────────────
class _ReturnCard extends StatelessWidget {
  final SalesReturnSummary row;
  const _ReturnCard({required this.row});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final reasonColor = switch (row.reason) {
      'DEFECTIVE' => const Color(0xFFEF4444),
      'WRONG_ITEM' => const Color(0xFFF59E0B),
      'WARRANTY_REPLACEMENT' => const Color(0xFF06B6D4),
      'CHANGE_OF_MIND' => const Color(0xFF6366F1),
      _ => const Color(0xFF64748B),
    };
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border, width: 0.6),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header strip with reason color
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    reasonColor.withValues(alpha: 0.12),
                    reasonColor.withValues(alpha: 0.02),
                  ],
                ),
                border: Border(
                    bottom:
                        BorderSide(color: palette.border, width: 0.5)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: reasonColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(Icons.assignment_return_rounded,
                        color: reasonColor, size: 19),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(row.returnNo,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'monospace',
                                  )),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                color:
                                    reasonColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(_humanizeReason(row.reason),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                    color: reasonColor,
                                  )),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(Icons.receipt_long_outlined,
                                size: 11, color: palette.muted),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(row.invoiceNo,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w700,
                                    color: palette.muted,
                                  )),
                            ),
                            const SizedBox(width: 8),
                            Icon(Icons.schedule,
                                size: 11, color: palette.muted),
                            const SizedBox(width: 4),
                            Text(
                                DateFormat('d MMM, h:mm a')
                                    .format(row.createdAt),
                                style: TextStyle(
                                    fontSize: 11, color: palette.muted)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Body
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.person_outline,
                                size: 13, color: palette.muted),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(row.displayCustomer,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${row.itemCount} ${row.itemCount == 1 ? "item" : "items"}'
                          '   ·   refunded via ${row.refundMode}',
                          style: TextStyle(
                              fontSize: 11.5,
                              color: palette.muted,
                              fontWeight: FontWeight.w500),
                        ),
                        if (row.notes != null && row.notes!.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(row.notes!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.muted,
                                  fontStyle: FontStyle.italic)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444)
                              .withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.south_west_rounded,
                                size: 13, color: Color(0xFFDC2626)),
                            const SizedBox(width: 4),
                            Text(fmt.format(row.totalRefund),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFDC2626),
                                )),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text('refunded',
                          style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: palette.muted)),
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

/// ════════════════════════════════════════════════════════════
/// NEW RETURN DIALOG
/// ════════════════════════════════════════════════════════════
class NewReturnDialog extends ConsumerStatefulWidget {
  const NewReturnDialog({super.key});
  @override
  ConsumerState<NewReturnDialog> createState() => _NewReturnDialogState();
}

class _NewReturnDialogState extends ConsumerState<NewReturnDialog> {
  ReturnableInvoiceDetail? _detail;
  // line id → (selected, qty, refund, restock)
  final Map<String, _LineSelection> _selection = {};
  String _refundMode = 'CASH';
  String _reason = 'CHANGE_OF_MIND';
  final _notes = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickInvoice() async {
    final picked = await showDialog<ReturnableInvoice>(
      context: context,
      builder: (_) => const _InvoicePickerDialog(),
    );
    if (picked == null) return;
    try {
      final detail =
          await ref.read(returnsApiProvider).getReturnable(picked.id);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _selection.clear();
        for (final l in detail.lines) {
          _selection[l.id] = _LineSelection(
            selected: false,
            qty: l.remainingQty.clamp(0, 1).toDouble(),
            refund: l.refundPerUnit,
            restock: true,
          );
        }
      });
    } on DioException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load invoice: ${e.message}')),
      );
    }
  }

  double get _totalRefund {
    var sum = 0.0;
    for (final entry in _selection.entries) {
      if (entry.value.selected) {
        sum += entry.value.refund * entry.value.qty;
      }
    }
    return sum;
  }

  Future<void> _save() async {
    if (_detail == null) return;
    final items = <Map<String, dynamic>>[];
    for (final l in _detail!.lines) {
      final s = _selection[l.id]!;
      if (!s.selected || s.qty <= 0) continue;
      items.add({
        'invoiceLineId': l.id,
        'quantity': s.qty,
        'refundAmount': s.refund * s.qty,
        'restock': s.restock,
      });
    }
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick at least one line to return')),
      );
      return;
    }

    // Auto-Expense prompt — only when there's an actual cash refund.
    bool recordAsExpense = false;
    if (_totalRefund > 0.5) {
      final ans = await showLedgerConfirmDialog(
        context,
        kind: LedgerKind.expense,
        amount: _totalRefund,
        paymentMode: _refundMode,
        category: 'Refund',
        summary:
            'Sales return refund against ${_detail!.invoice.invoiceNo} (reason: $_reason)',
      );
      if (ans == null) return;
      recordAsExpense = ans;
    }

    setState(() => _saving = true);
    try {
      await ref.read(returnsApiProvider).create({
        'invoiceId': _detail!.invoice.id,
        'items': items,
        'refundMode': _refundMode,
        'reason': _reason,
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
        'recordAsExpense': recordAsExpense,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(recordAsExpense
              ? 'Return saved · refund logged as Expense'
              : 'Return saved + customer refunded'),
        ),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed to save return';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 700),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding:
                  const EdgeInsets.fromLTRB(20, 18, 14, 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFEF4444), Color(0xFFF59E0B)],
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.assignment_return_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('New sales return',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            )),
                        Text(
                            'Pick the original invoice, then mark which items came back.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            )),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed:
                        _saving ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            // Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Invoice picker / chip
                    _Section(
                      title: 'Original invoice',
                      child: _detail == null
                          ? OutlinedButton.icon(
                              onPressed: _pickInvoice,
                              icon: const Icon(Icons.search, size: 18),
                              label: const Text('Pick original invoice'),
                            )
                          : _InvoiceChip(
                              detail: _detail!,
                              onChange: _pickInvoice,
                            ),
                    ),
                    if (_detail != null) ...[
                      const SizedBox(height: 14),
                      _Section(
                        title: 'Items being returned',
                        child: Column(
                          children: [
                            for (final l in _detail!.lines)
                              _LineRow(
                                line: l,
                                state: _selection[l.id]!,
                                onChanged: () => setState(() {}),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _Section(
                        title: 'Reason',
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final r in const [
                              'CHANGE_OF_MIND',
                              'DEFECTIVE',
                              'WRONG_ITEM',
                              'WARRANTY_REPLACEMENT',
                              'OTHER',
                            ])
                              ChoiceChip(
                                label: Text(_humanizeReason(r)),
                                selected: _reason == r,
                                onSelected: (_) =>
                                    setState(() => _reason = r),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _Section(
                        title: 'Refund via',
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final m in const [
                              'CASH',
                              'UPI',
                              'CARD',
                              'BANK_TRANSFER',
                              'CREDIT',
                            ])
                              ChoiceChip(
                                label: Text(m.replaceAll('_', ' ')),
                                selected: _refundMode == m,
                                onSelected: (_) =>
                                    setState(() => _refundMode = m),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _Section(
                        title: 'Notes (optional)',
                        child: TextField(
                          controller: _notes,
                          maxLines: 2,
                          maxLength: 240,
                          decoration: const InputDecoration(
                            hintText:
                                'e.g. Customer reported screen flicker after 3 days.',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // Footer with totals + actions
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
              decoration: BoxDecoration(
                color: palette.muted.withValues(alpha: 0.06),
                border: Border(
                    top: BorderSide(color: palette.border, width: 0.6)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Refund total',
                            style: TextStyle(
                                fontSize: 11,
                                color: palette.muted,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4)),
                        const SizedBox(height: 2),
                        Text(fmt.format(_totalRefund),
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFDC2626),
                            )),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: (_detail == null || _totalRefund <= 0 || _saving)
                        ? null
                        : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save, size: 18),
                    label: Text(_saving ? 'Saving…' : 'Save & refund'),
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

class _LineSelection {
  bool selected;
  double qty;
  double refund;
  bool restock;
  _LineSelection({
    required this.selected,
    required this.qty,
    required this.refund,
    required this.restock,
  });
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title.toUpperCase(),
            style: TextStyle(
                fontSize: 10,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w800,
                color: palette.muted)),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

class _InvoiceChip extends StatelessWidget {
  final ReturnableInvoiceDetail detail;
  final VoidCallback onChange;
  const _InvoiceChip({required this.detail, required this.onChange});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final inv = detail.invoice;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VybixColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: VybixColors.primary.withValues(alpha: 0.25),
            width: 0.6),
      ),
      child: Row(
        children: [
          const Icon(Icons.receipt_long, color: VybixColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(inv.invoiceNo,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                    )),
                const SizedBox(height: 2),
                Text(
                  '${inv.displayCustomer}  ·  ${DateFormat('d MMM yyyy').format(inv.issuedAt)}  ·  ${fmt.format(inv.total)}',
                  style:
                      TextStyle(fontSize: 11.5, color: palette.muted),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onChange, child: const Text('Change')),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  final ReturnableLine line;
  final _LineSelection state;
  final VoidCallback onChanged;
  const _LineRow({
    required this.line,
    required this.state,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final fullyReturned = line.remainingQty <= 0;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: state.selected
            ? VybixColors.primary.withValues(alpha: 0.07)
            : null,
        border: Border.all(
          color: state.selected
              ? VybixColors.primary.withValues(alpha: 0.5)
              : palette.border,
          width: state.selected ? 1.2 : 0.7,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Checkbox(
                  value: state.selected,
                  onChanged: fullyReturned
                      ? null
                      : (v) {
                          state.selected = v ?? false;
                          if (state.selected && state.qty == 0) {
                            state.qty = line.isSerialized
                                ? 1
                                : line.remainingQty;
                          }
                          onChanged();
                        },
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(line.description,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            decoration: fullyReturned
                                ? TextDecoration.lineThrough
                                : null,
                            color: fullyReturned
                                ? palette.muted
                                : null,
                          )),
                      const SizedBox(height: 2),
                      Text(
                        fullyReturned
                            ? 'Fully returned already'
                            : 'Sold ${line.soldQty.toStringAsFixed(0)} '
                                '·  Returned ${line.returnedQty.toStringAsFixed(0)} '
                                '·  Left ${line.remainingQty.toStringAsFixed(0)}',
                        style: TextStyle(
                            fontSize: 11, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${fmt.format(line.refundPerUnit)} ea',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: palette.muted),
                ),
              ],
            ),
            if (state.selected) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Text('Qty',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(width: 8),
                        if (line.isSerialized)
                          Text('1 (serialized)',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: palette.muted))
                        else
                          SizedBox(
                            width: 80,
                            child: TextFormField(
                              initialValue: state.qty.toStringAsFixed(0),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (v) {
                                state.qty = (double.tryParse(v) ?? 0)
                                    .clamp(0, line.remainingQty)
                                    .toDouble();
                                onChanged();
                              },
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 8),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Row(
                      children: [
                        const Text('Refund/each',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 110,
                          child: TextFormField(
                            initialValue: state.refund.toStringAsFixed(0),
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            onChanged: (v) {
                              state.refund =
                                  double.tryParse(v) ?? state.refund;
                              onChanged();
                            },
                            decoration: const InputDecoration(
                              isDense: true,
                              prefixText: '₹ ',
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 8),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: state.restock,
                onChanged: (v) {
                  state.restock = v;
                  onChanged();
                },
                title: Text(
                  state.restock
                      ? 'Restock the item (good condition)'
                      : "Don't restock (damaged / unsellable)",
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// ─── Invoice picker dialog (search invoices) ─────────────────
class _InvoicePickerDialog extends ConsumerStatefulWidget {
  const _InvoicePickerDialog();
  @override
  ConsumerState<_InvoicePickerDialog> createState() =>
      _InvoicePickerDialogState();
}

class _InvoicePickerDialogState extends ConsumerState<_InvoicePickerDialog> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<ReturnableInvoice> _results = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onChange);
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onChange);
    _ctrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onChange() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final q = _ctrl.text.trim();
      if (q.length < 2) {
        setState(() => _results = []);
        return;
      }
      setState(() => _loading = true);
      try {
        final res = await ref.read(returnsApiProvider).lookupInvoices(q);
        if (!mounted) return;
        setState(() => _results = res);
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final palette = context.palette;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 520,
        height: 480,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: TextField(
                controller: _ctrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText:
                      'Search by invoice no., customer name or phone…',
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: VybixColors.primary),
                    )
                  : _results.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _ctrl.text.trim().length < 2
                                  ? 'Type at least 2 characters to search.'
                                  : 'No matching invoices.',
                              style: TextStyle(
                                  color: palette.muted, fontSize: 12.5),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: _results.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 6),
                          itemBuilder: (_, i) {
                            final inv = _results[i];
                            return Material(
                              color: palette.surface,
                              borderRadius: BorderRadius.circular(10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => Navigator.pop(context, inv),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                        color: palette.border, width: 0.6),
                                    borderRadius:
                                        BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: VybixColors.primary
                                              .withValues(alpha: 0.13),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: const Icon(
                                            Icons.receipt_long,
                                            color: VybixColors.primary,
                                            size: 18),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(inv.invoiceNo,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontFamily: 'monospace',
                                                  fontWeight:
                                                      FontWeight.w800,
                                                )),
                                            const SizedBox(height: 1),
                                            Text(
                                                '${inv.displayCustomer} · ${DateFormat('d MMM yyyy').format(inv.issuedAt)}',
                                                style: TextStyle(
                                                    fontSize: 11.5,
                                                    color:
                                                        palette.muted)),
                                          ],
                                        ),
                                      ),
                                      Text(fmt.format(inv.total),
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          )),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
