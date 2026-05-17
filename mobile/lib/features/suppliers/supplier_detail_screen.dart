import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../_shared/ledger_confirm_dialog.dart';
import '../auth/auth_controller.dart';
import 'suppliers_api.dart';

class SupplierDetailScreen extends ConsumerWidget {
  final String supplierId;
  const SupplierDetailScreen({super.key, required this.supplierId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final canManage = auth is AuthSignedIn &&
        auth.user.permissions.contains('supplier.manage');
    final async = ref.watch(supplierLedgerProvider(supplierId));

    return Scaffold(
      backgroundColor: palette.bg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: async.maybeWhen(
          data: (d) => Text(d.supplier.name,
              style: const TextStyle(fontSize: 16)),
          orElse: () => const Text('Supplier'),
        ),
        actions: canManage
            ? [
                IconButton(
                  tooltip: 'Record purchase',
                  icon: const Icon(Icons.add_shopping_cart),
                  onPressed: () async {
                    await async.maybeWhen(
                      data: (d) async {
                        await _openNewPurchase(context, ref, d.supplier);
                        ref.invalidate(supplierLedgerProvider(supplierId));
                        ref.invalidate(suppliersListProvider);
                      },
                      orElse: () async {},
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Record payment',
                  icon: const Icon(Icons.payments_outlined),
                  onPressed: () async {
                    await async.maybeWhen(
                      data: (d) async {
                        await _openRecordPayment(
                            context, ref, d.supplier, d.totals);
                        ref.invalidate(supplierLedgerProvider(supplierId));
                        ref.invalidate(suppliersListProvider);
                      },
                      orElse: () async {},
                    );
                  },
                ),
              ]
            : null,
      ),
      body: RefreshIndicator(
        onRefresh: () async =>
            ref.invalidate(supplierLedgerProvider(supplierId)),
        child: async.when(
          loading: () => const Center(
            child: CircularProgressIndicator(
                strokeWidth: 2, color: VybixColors.primary),
          ),
          error: (e, _) => Center(child: Text('$e')),
          data: (d) => ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _SummaryCard(supplier: d.supplier, totals: d.totals),
              const SizedBox(height: 16),
              if (d.supplier.phone != null ||
                  d.supplier.address != null ||
                  d.supplier.gstin != null)
                _ContactCard(supplier: d.supplier),
              const SizedBox(height: 16),
              const _SectionTitle(label: 'Ledger', icon: Icons.receipt_long),
              const SizedBox(height: 10),
              if (d.events.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(Icons.inbox_outlined,
                              size: 36, color: palette.muted),
                          const SizedBox(height: 8),
                          Text('No transactions yet',
                              style: TextStyle(color: palette.muted)),
                          const SizedBox(height: 2),
                          Text('Record a purchase to begin tracking.',
                              style: TextStyle(
                                  fontSize: 12, color: palette.muted)),
                        ],
                      ),
                    ),
                  ),
                )
              else
                Column(
                  children: [
                    for (final e in d.events.reversed) ...[
                      _EventRow(event: e),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final Supplier supplier;
  final SupplierTotals totals;
  const _SummaryCard({required this.supplier, required this.totals});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final bal = totals.balance;
    final owing = bal > 0.0001;
    final settled = bal.abs() < 0.01;

    final gradient = settled
        ? const LinearGradient(
            colors: [Color(0xFF9CA3AF), Color(0xFF6B7280)],
          )
        : (owing
            ? const LinearGradient(
                colors: [Color(0xFFEF4444), Color(0xFFF59E0B)],
              )
            : const LinearGradient(
                colors: [Color(0xFF22C55E), Color(0xFF10B981)],
              ));

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: gradient,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            settled
                ? 'Settled'
                : (owing ? 'You owe' : 'Credit from supplier'),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            fmt.format(bal.abs()),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _pill(Icons.shopping_cart,
                  'Purchased ${fmt.format(totals.purchased)}'),
              const SizedBox(width: 8),
              _pill(Icons.check_circle_outline,
                  'Paid ${fmt.format(totals.paid)}'),
              if (totals.openingBalance != 0) ...[
                const SizedBox(width: 8),
                _pill(Icons.history,
                    'Opening ${fmt.format(totals.openingBalance)}'),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Text(text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              )),
        ],
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  final Supplier supplier;
  const _ContactCard({required this.supplier});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (supplier.contactName != null &&
                supplier.contactName!.isNotEmpty)
              _kv(context, Icons.person_outline, 'Contact',
                  supplier.contactName!),
            if (supplier.phone != null && supplier.phone!.isNotEmpty)
              _kv(context, Icons.phone_outlined, 'Phone', supplier.phone!),
            if (supplier.email != null && supplier.email!.isNotEmpty)
              _kv(context, Icons.email_outlined, 'Email', supplier.email!),
            if (supplier.address != null ||
                supplier.city != null)
              _kv(
                context,
                Icons.location_on_outlined,
                'Address',
                [
                  supplier.address ?? '',
                  supplier.city ?? '',
                ].where((s) => s.isNotEmpty).join(', '),
              ),
            if (supplier.gstin != null && supplier.gstin!.isNotEmpty)
              _kv(context, Icons.description_outlined, 'GSTIN',
                  supplier.gstin!),
          ],
        ),
      ),
    );
  }

  Widget _kv(
      BuildContext context, IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: context.palette.muted),
          const SizedBox(width: 8),
          SizedBox(
            width: 80,
            child: Text(label,
                style: TextStyle(
                    fontSize: 12,
                    color: context.palette.muted,
                    fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;
  final IconData icon;
  const _SectionTitle({required this.label, required this.icon});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: context.palette.muted),
        const SizedBox(width: 8),
        Text(label,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  final LedgerEvent event;
  const _EventRow({required this.event});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final isPayment = event.kind == 'payment';
    final isOpening = event.kind == 'opening';
    final color = isPayment
        ? const Color(0xFF22C55E)
        : (isOpening
            ? const Color(0xFF9CA3AF)
            : const Color(0xFF6366F1));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isPayment
                    ? Icons.payments
                    : isOpening
                        ? Icons.history
                        : Icons.shopping_cart,
                color: color,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isPayment
                        ? 'Payment made'
                        : isOpening
                            ? 'Opening balance'
                            : 'Purchase',
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('d MMM yyyy · HH:mm').format(event.date) +
                        _subtitle(event),
                    style: TextStyle(
                        fontSize: 11.5, color: context.palette.muted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  (isPayment ? '-' : '+') + fmt.format(event.amount),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text('Balance ${fmt.format(event.runningBalance)}',
                    style: TextStyle(
                        fontSize: 10.5,
                        color: context.palette.muted,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _subtitle(LedgerEvent e) {
    final d = e.data;
    if (d == null) return '';
    if (e.kind == 'purchase') {
      final inv = d['supplierInvoiceNo'] as String?;
      final items = (d['items'] as List?) ?? [];
      final count = items.length;
      final desc = items.isNotEmpty
          ? (items.first as Map)['description'] as String? ?? ''
          : '';
      return '  ·  ${inv != null ? "Inv $inv · " : ""}$count item${count == 1 ? "" : "s"}${desc.isNotEmpty ? " · $desc${count > 1 ? " +${count - 1}" : ""}" : ""}';
    }
    if (e.kind == 'payment') {
      final mode = d['mode'] as String?;
      return mode != null ? '  ·  $mode' : '';
    }
    return '';
  }
}

/// ─── New Purchase dialog ───────────────────────────────────────
Future<void> _openNewPurchase(
    BuildContext context, WidgetRef ref, Supplier supplier) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _NewPurchaseDialog(supplier: supplier),
  );
}

class _NewPurchaseDialog extends ConsumerStatefulWidget {
  final Supplier supplier;
  const _NewPurchaseDialog({required this.supplier});
  @override
  ConsumerState<_NewPurchaseDialog> createState() =>
      _NewPurchaseDialogState();
}

class _NewPurchaseDialogState extends ConsumerState<_NewPurchaseDialog> {
  final _invoiceNo = TextEditingController();
  DateTime? _invoiceDate = DateTime.now();
  final _tax = TextEditingController(text: '0');
  final _discount = TextEditingController(text: '0');
  final _advance = TextEditingController();
  final _notes = TextEditingController();
  String _payMode = 'CASH';
  bool _loading = false;
  final List<_LineInputState> _lines = [_LineInputState()];

  @override
  void dispose() {
    _invoiceNo.dispose();
    _tax.dispose();
    _discount.dispose();
    _advance.dispose();
    _notes.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  double get _subtotal {
    double s = 0;
    for (final l in _lines) {
      final q = double.tryParse(l.qty.text) ?? 0;
      final c = double.tryParse(l.cost.text) ?? 0;
      s += q * c;
    }
    return s;
  }

  double get _total {
    final tax = double.tryParse(_tax.text) ?? 0;
    final disc = double.tryParse(_discount.text) ?? 0;
    return _subtotal + tax - disc;
  }

  Future<void> _submit() async {
    final validLines = _lines
        .where((l) => l.desc.text.trim().isNotEmpty)
        .toList();
    if (validLines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one line item')),
      );
      return;
    }

    // Auto-Expense prompt — only when there's an actual advance payout.
    final advanceAmt = _advance.text.trim().isEmpty
        ? null
        : double.tryParse(_advance.text);
    bool recordAsExpense = false;
    if (advanceAmt != null && advanceAmt > 0) {
      final ans = await showLedgerConfirmDialog(
        context,
        kind: LedgerKind.expense,
        amount: advanceAmt,
        paymentMode: _payMode,
        category: 'Purchase',
        summary: 'Advance to ${widget.supplier.name}'
            '${_invoiceNo.text.trim().isNotEmpty ? " (inv ${_invoiceNo.text.trim()})" : ""}',
      );
      if (ans == null) return;
      recordAsExpense = ans;
    }

    setState(() => _loading = true);
    try {
      await ref.read(suppliersApiProvider).createPurchase(
            CreatePurchaseRequest(
              supplierId: widget.supplier.id,
              supplierInvoiceNo: _invoiceNo.text.trim().isEmpty
                  ? null
                  : _invoiceNo.text.trim(),
              supplierInvoiceDate: _invoiceDate,
              items: [
                for (final l in validLines)
                  PurchaseItemInput(
                    description: l.desc.text.trim(),
                    quantity: double.tryParse(l.qty.text) ?? 1,
                    unitCost: double.tryParse(l.cost.text) ?? 0,
                    notes:
                        l.itemNotes.text.trim().isEmpty ? null : l.itemNotes.text.trim(),
                  ),
              ],
              taxAmount: double.tryParse(_tax.text) ?? 0,
              discount: double.tryParse(_discount.text) ?? 0,
              amountPaidNow: advanceAmt,
              paymentMode: _payMode,
              notes: _notes.text.trim().isEmpty
                  ? null
                  : _notes.text.trim(),
              recordAsExpense: recordAsExpense,
            ),
          );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Purchase recorded')),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed to save purchase';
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
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.add_shopping_cart, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('New purchase from ${widget.supplier.name}',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800),
                        overflow: TextOverflow.ellipsis),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _row([
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _Label('Supplier invoice no.'),
                            const SizedBox(height: 6),
                            TextField(
                                controller: _invoiceNo,
                                decoration: const InputDecoration(
                                    hintText: 'e.g. SUP-2442')),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _Label('Invoice date'),
                            const SizedBox(height: 6),
                            InkWell(
                              onTap: () async {
                                final d = await showDatePicker(
                                  context: context,
                                  initialDate:
                                      _invoiceDate ?? DateTime.now(),
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2100),
                                );
                                if (d != null) {
                                  setState(() => _invoiceDate = d);
                                }
                              },
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  suffixIcon: Icon(Icons.calendar_today,
                                      size: 18),
                                ),
                                child: Text(
                                  _invoiceDate == null
                                      ? 'Pick date'
                                      : DateFormat('d MMM yyyy')
                                          .format(_invoiceDate!),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ]),
                      const SizedBox(height: 14),
                      const _Label('Items *'),
                      const SizedBox(height: 6),
                      for (int i = 0; i < _lines.length; i++)
                        _LineRow(
                          index: i + 1,
                          state: _lines[i],
                          onChanged: () => setState(() {}),
                          onRemove: _lines.length > 1
                              ? () => setState(() =>
                                  _lines.removeAt(i))
                              : null,
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => setState(
                              () => _lines.add(_LineInputState())),
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Add item'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _row([
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _Label('Tax (₹)'),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _tax,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setState(() {}),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _Label('Discount (₹)'),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _discount,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setState(() {}),
                            ),
                          ],
                        ),
                      ]),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.palette.surface2,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          children: [
                            _kvRow('Subtotal', fmt.format(_subtotal)),
                            _kvRow('Tax',
                                fmt.format(double.tryParse(_tax.text) ?? 0)),
                            _kvRow(
                                'Discount',
                                '- ${fmt.format(
                                        double.tryParse(_discount.text) ??
                                            0)}'),
                            Divider(
                                color: context.palette.border, height: 14),
                            _kvRow('Total', fmt.format(_total),
                                emphasize: true),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _row([
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _Label('Advance paid now (₹)'),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _advance,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _Label('Payment mode'),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              initialValue: _payMode,
                              items: const [
                                DropdownMenuItem(
                                    value: 'CASH', child: Text('Cash')),
                                DropdownMenuItem(
                                    value: 'UPI', child: Text('UPI')),
                                DropdownMenuItem(
                                    value: 'BANK_TRANSFER',
                                    child: Text('Bank transfer')),
                                DropdownMenuItem(
                                    value: 'CHEQUE',
                                    child: Text('Cheque')),
                                DropdownMenuItem(
                                    value: 'OTHER',
                                    child: Text('Other')),
                              ],
                              onChanged: (v) =>
                                  setState(() => _payMode = v ?? 'CASH'),
                            ),
                          ],
                        ),
                      ]),
                      const SizedBox(height: 12),
                      const _Label('Notes'),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _notes,
                        maxLines: 2,
                      ),
                    ],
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
                  label: Text(_loading ? 'Saving…' : 'Save purchase'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kvRow(String k, String v, {bool emphasize = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                fontSize: emphasize ? 13 : 12,
                color: emphasize ? null : context.palette.muted,
                fontWeight:
                    emphasize ? FontWeight.w700 : FontWeight.w600,
              )),
          Text(v,
              style: TextStyle(
                fontSize: emphasize ? 15 : 12.5,
                fontWeight: FontWeight.w800,
                color: emphasize ? VybixColors.primary : null,
              )),
        ],
      ),
    );
  }

  Widget _row(List<Widget> children) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 440) return Column(children: children);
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

class _LineInputState {
  final desc = TextEditingController();
  final qty = TextEditingController(text: '1');
  final cost = TextEditingController();
  final itemNotes = TextEditingController();
  void dispose() {
    desc.dispose();
    qty.dispose();
    cost.dispose();
    itemNotes.dispose();
  }
}

class _LineRow extends StatelessWidget {
  final int index;
  final _LineInputState state;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;
  const _LineRow({
    required this.index,
    required this.state,
    required this.onChanged,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final q = double.tryParse(state.qty.text) ?? 0;
    final c = double.tryParse(state.cost.text) ?? 0;
    final line = q * c;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor:
                    VybixColors.primary.withValues(alpha: 0.18),
                child: Text('$index',
                    style: const TextStyle(
                      color: VybixColors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    )),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: state.desc,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Item description (e.g. iPhone 15 128GB)',
                  ),
                ),
              ),
              if (onRemove != null)
                IconButton(
                  onPressed: onRemove,
                  icon: const Icon(Icons.close, size: 16),
                  tooltip: 'Remove',
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: state.qty,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true),
                  onChanged: (_) => onChanged(),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Qty',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: state.cost,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true),
                  onChanged: (_) => onChanged(),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Unit cost (₹)',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  NumberFormat.currency(locale: 'en_IN', symbol: '₹ ')
                      .format(line),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// ─── Record payment dialog ─────────────────────────────────────
Future<void> _openRecordPayment(
  BuildContext context,
  WidgetRef ref,
  Supplier supplier,
  SupplierTotals totals,
) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _RecordPaymentDialog(
      supplier: supplier,
      totals: totals,
    ),
  );
}

class _RecordPaymentDialog extends ConsumerStatefulWidget {
  final Supplier supplier;
  final SupplierTotals totals;
  const _RecordPaymentDialog(
      {required this.supplier, required this.totals});
  @override
  ConsumerState<_RecordPaymentDialog> createState() =>
      _RecordPaymentDialogState();
}

class _RecordPaymentDialogState
    extends ConsumerState<_RecordPaymentDialog> {
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  String _mode = 'CASH';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    final due = widget.totals.balance;
    if (due > 0) _amount.text = due.toStringAsFixed(0);
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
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
      category: 'Purchase',
      summary: 'Payment to ${widget.supplier.name}',
    );
    if (ans == null) return;
    setState(() => _loading = true);
    try {
      await ref.read(suppliersApiProvider).recordPayment(
            RecordPaymentRequest(
              supplierId: widget.supplier.id,
              amount: amt,
              mode: _mode,
              reference: _reference.text.trim().isEmpty
                  ? null
                  : _reference.text.trim(),
              notes: _notes.text.trim().isEmpty
                  ? null
                  : _notes.text.trim(),
              recordAsExpense: ans,
            ),
          );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text('Paid ₹${_amount.text} to ${widget.supplier.name}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
                  const Text('Record payment',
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
                  color: context.palette.surface2,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.local_shipping, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.supplier.name,
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700)),
                          Text(
                              'Current balance: ${fmt.format(widget.totals.balance.abs())} ${widget.totals.balance > 0 ? "(you owe)" : "(credit)"}',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: context.palette.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const _Label('Amount (₹) *'),
              const SizedBox(height: 6),
              TextField(
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(prefixText: '₹ '),
              ),
              const SizedBox(height: 12),
              const _Label('Payment mode'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in const [
                    ('CASH', 'Cash'),
                    ('UPI', 'UPI'),
                    ('BANK_TRANSFER', 'Bank'),
                    ('CHEQUE', 'Cheque'),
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
              const _Label('Reference (optional)'),
              const SizedBox(height: 6),
              TextField(
                controller: _reference,
                decoration: const InputDecoration(
                    hintText: 'UPI txn / cheque no. / bank ref'),
              ),
              const SizedBox(height: 12),
              const _Label('Notes'),
              const SizedBox(height: 6),
              TextField(controller: _notes, maxLines: 2),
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
            color: context.palette.muted));
  }
}
