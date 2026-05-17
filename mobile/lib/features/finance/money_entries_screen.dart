import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import 'finance_api.dart';

/// Generic screen that handles both expenses and incomes.
/// Variant picked via [isExpense].
class MoneyEntriesScreen extends ConsumerStatefulWidget {
  final bool isExpense;
  const MoneyEntriesScreen({super.key, required this.isExpense});
  @override
  ConsumerState<MoneyEntriesScreen> createState() =>
      _MoneyEntriesScreenState();
}

class _MoneyEntriesScreenState extends ConsumerState<MoneyEntriesScreen> {
  String? _search;
  String _category = 'ALL';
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
        _search =
            _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isExpense = widget.isExpense;
    final title = isExpense ? 'Expenses' : 'Income';
    final subtitle = isExpense
        ? 'Track rent, salaries, bills, and purchase costs.'
        : 'Non-sales earnings — repairs, services, refunds, commissions.';
    final accent = isExpense
        ? const Color(0xFFEF4444)
        : const Color(0xFF22C55E);

    final bundleAsync = isExpense
        ? ref.watch(expensesProvider((q: _search, category: _category)))
        : ref.watch(incomesProvider((q: _search, category: _category)));

    return Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(expensesProvider);
          ref.invalidate(incomesProvider);
        },
        child: ListView(
          padding: const EdgeInsets.all(24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style: TextStyle(
                              fontSize: 13, color: palette.muted)),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    await showDialog<void>(
                      context: context,
                      builder: (_) => _EntryFormDialog(isExpense: isExpense),
                    );
                    ref.invalidate(expensesProvider);
                    ref.invalidate(incomesProvider);
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(isExpense ? 'Record expense' : 'Record income'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            bundleAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (bundle) => _SummaryHero(
                bundle: bundle,
                accent: accent,
                isExpense: isExpense,
              ),
            ),
            const SizedBox(height: 16),
            bundleAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (bundle) {
                if (bundle.totalsByCategory.isEmpty) return const SizedBox.shrink();
                return _CategoryFilter(
                  totals: bundle.totalsByCategory,
                  selected: _category,
                  onSelected: (v) => setState(() => _category = v),
                  accent: accent,
                );
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                hintText: 'Search by category or note',
                prefixIcon: Icon(Icons.search, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            bundleAsync.when(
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
              data: (bundle) {
                if (bundle.entries.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              isExpense
                                  ? Icons.payments_outlined
                                  : Icons.savings_outlined,
                              size: 40,
                              color: palette.muted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                                _search == null && _category == 'ALL'
                                    ? (isExpense
                                        ? 'No expenses recorded yet'
                                        : 'No income recorded yet')
                                    : 'Nothing matches your filters',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: palette.muted,
                                )),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final e in bundle.entries) ...[
                      _EntryCard(
                          entry: e,
                          accent: accent,
                          isExpense: isExpense,
                          onDelete: () async {
                            final api = ref.read(financeApiProvider);
                            if (isExpense) {
                              await api.deleteExpense(e.id);
                            } else {
                              await api.deleteIncome(e.id);
                            }
                            ref.invalidate(expensesProvider);
                            ref.invalidate(incomesProvider);
                          }),
                      const SizedBox(height: 8),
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

class _SummaryHero extends StatelessWidget {
  final EntryBundle bundle;
  final Color accent;
  final bool isExpense;
  const _SummaryHero({
    required this.bundle,
    required this.accent,
    required this.isExpense,
  });
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    double total = 0;
    double thisMonth = 0;
    for (final e in bundle.entries) {
      total += e.amount;
      if (e.at.isAfter(monthStart)) thisMonth += e.amount;
    }
    // Top category
    bundle.totalsByCategory.sort((a, b) => b.total.compareTo(a.total));
    final topCat = bundle.totalsByCategory.isEmpty
        ? null
        : bundle.totalsByCategory.first;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isExpense
              ? const [
                  Color(0xFFEF4444),
                  Color(0xFFF59E0B),
                ]
              : const [
                  Color(0xFF22C55E),
                  Color(0xFF10B981),
                ],
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 560;
        final cells = [
          _cell(
              Icons.account_balance_wallet,
              isExpense ? 'Total spent' : 'Total received',
              fmt.format(total),
              '${bundle.entries.length} entries'),
          _cell(Icons.calendar_today_outlined, 'This month',
              fmt.format(thisMonth), ''),
          _cell(
            Icons.category_outlined,
            'Top category',
            topCat?.category ?? '—',
            topCat != null ? fmt.format(topCat.total) : '',
          ),
        ];
        if (wide) {
          return Row(children: [
            for (int i = 0; i < cells.length; i++) ...[
              Expanded(child: cells[i]),
              if (i < cells.length - 1)
                Container(
                  width: 1,
                  height: 46,
                  color: Colors.white.withValues(alpha: 0.2),
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                ),
            ],
          ]);
        }
        return Column(
          children: [
            for (int i = 0; i < cells.length; i++) ...[
              cells[i],
              if (i < cells.length - 1)
                Divider(
                    color: Colors.white.withValues(alpha: 0.2), height: 18),
            ],
          ],
        );
      }),
    );
  }

  Widget _cell(IconData icon, String label, String value, String sub) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, color: Colors.white, size: 16),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  )),
              const SizedBox(height: 3),
              Text(value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis),
              if (sub.isNotEmpty)
                Text(sub,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 10)),
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryFilter extends StatelessWidget {
  final List<CategoryTotal> totals;
  final String selected;
  final ValueChanged<String> onSelected;
  final Color accent;
  const _CategoryFilter({
    required this.totals,
    required this.selected,
    required this.onSelected,
    required this.accent,
  });
  @override
  Widget build(BuildContext context) {
    final sorted = [...totals]..sort((a, b) => b.total.compareTo(a.total));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('All'),
            selected: selected == 'ALL',
            onSelected: (_) => onSelected('ALL'),
            selectedColor: accent.withValues(alpha: 0.15),
          ),
          const SizedBox(width: 6),
          for (final c in sorted) ...[
            ChoiceChip(
              label: Text('${c.category}  ·  ${c.count}'),
              selected: selected == c.category,
              onSelected: (_) => onSelected(c.category),
              selectedColor: accent.withValues(alpha: 0.15),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  final MoneyEntry entry;
  final Color accent;
  final bool isExpense;
  final Future<void> Function() onDelete;
  const _EntryCard({
    required this.entry,
    required this.accent,
    required this.isExpense,
    required this.onDelete,
  });
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final palette = context.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isExpense ? Icons.trending_down : Icons.trending_up,
                color: accent,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(entry.category,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800),
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(Icons.schedule, size: 11, color: palette.muted),
                      const SizedBox(width: 4),
                      Text(
                          DateFormat('d MMM yyyy · HH:mm').format(entry.at),
                          style: TextStyle(
                              fontSize: 11.5, color: palette.muted)),
                      const SizedBox(width: 10),
                      Icon(Icons.payment,
                          size: 11, color: palette.muted),
                      const SizedBox(width: 4),
                      Text(entry.paymentMode.replaceAll('_', ' '),
                          style: TextStyle(
                              fontSize: 11.5, color: palette.muted)),
                      if (entry.byUserName != null) ...[
                        const SizedBox(width: 10),
                        Icon(Icons.person_outline,
                            size: 11, color: palette.muted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(entry.byUserName!,
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.muted),
                              overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ],
                  ),
                  if (entry.note != null && entry.note!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(entry.note!,
                        style: TextStyle(
                            fontSize: 12, color: palette.muted)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              (isExpense ? '- ' : '+ ') + fmt.format(entry.amount),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
            const SizedBox(width: 4),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert,
                  size: 18, color: palette.muted),
              onSelected: (v) async {
                if (v == 'delete') {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const Text('Delete entry?'),
                      content: const Text('This cannot be undone.'),
                      actions: [
                        TextButton(
                          onPressed: () =>
                              Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () =>
                              Navigator.pop(context, true),
                          style: FilledButton.styleFrom(
                              backgroundColor:
                                  const Color(0xFFEF4444)),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await onDelete();
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'delete',
                    child: Row(children: [
                      Icon(Icons.delete_outline,
                          color: Color(0xFFEF4444), size: 16),
                      SizedBox(width: 8),
                      Text('Delete'),
                    ])),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryFormDialog extends ConsumerStatefulWidget {
  final bool isExpense;
  const _EntryFormDialog({required this.isExpense});
  @override
  ConsumerState<_EntryFormDialog> createState() => _EntryFormDialogState();
}

class _EntryFormDialogState extends ConsumerState<_EntryFormDialog> {
  final _category = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  String _mode = 'CASH';
  bool _loading = false;

  List<String> _suggestions() {
    return widget.isExpense
        ? const [
            'Rent',
            'Electricity',
            'Salary',
            'Purchase',
            'Transport',
            'Internet',
            'Repairs',
            'Marketing',
            'Other',
          ]
        : const [
            'Repair',
            'Service Charge',
            'Commission',
            'Refund',
            'Other',
          ];
  }

  @override
  void dispose() {
    _category.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_category.text.trim().isEmpty || _amount.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter category and amount')),
      );
      return;
    }
    final amt = double.tryParse(_amount.text.trim());
    if (amt == null || amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid amount')),
      );
      return;
    }
    setState(() => _loading = true);
    final body = {
      'category': _category.text.trim(),
      'amount': amt,
      'paymentMode': _mode,
      if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      (widget.isExpense ? 'spentAt' : 'receivedAt'): _date.toIso8601String(),
    };
    try {
      if (widget.isExpense) {
        await ref.read(financeApiProvider).createExpense(body);
      } else {
        await ref.read(financeApiProvider).createIncome(body);
      }
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(widget.isExpense
                ? 'Expense recorded'
                : 'Income recorded')),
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
    final palette = context.palette;
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      widget.isExpense
                          ? Icons.trending_down
                          : Icons.trending_up,
                      size: 20,
                      color: widget.isExpense
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF22C55E),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      widget.isExpense
                          ? 'Record expense'
                          : 'Record income',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => Navigator.pop(context)),
                  ],
                ),
                const SizedBox(height: 10),
                Text('Category',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in _suggestions())
                      InputChip(
                        label: Text(c),
                        selected: _category.text.trim() == c,
                        onSelected: (_) {
                          setState(() {
                            _category.text = c;
                          });
                        },
                        selectedColor: VybixColors.primary
                            .withValues(alpha: 0.15),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _category,
                  decoration: const InputDecoration(
                    hintText: 'Or type a category',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Text('Amount (₹) *',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted)),
                const SizedBox(height: 6),
                TextField(
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(prefixText: '₹ '),
                ),
                const SizedBox(height: 12),
                Text('Payment mode',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in const [
                      ('CASH', 'Cash'),
                      ('UPI', 'UPI'),
                      ('CARD', 'Card'),
                      ('BANK_TRANSFER', 'Bank'),
                      ('CREDIT', 'Credit'),
                    ])
                      ChoiceChip(
                        label: Text(m.$2),
                        selected: _mode == m.$1,
                        onSelected: (_) => setState(() => _mode = m.$1),
                        selectedColor: VybixColors.primary
                            .withValues(alpha: 0.15),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text('Date',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted)),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setState(() => _date = d);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      suffixIcon: Icon(Icons.calendar_today, size: 18),
                    ),
                    child: Text(DateFormat('d MMM yyyy').format(_date)),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Notes (optional)',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted)),
                const SizedBox(height: 6),
                TextField(controller: _note, maxLines: 2),
                const SizedBox(height: 18),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _submit,
                    icon: _loading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check),
                    label: Text(_loading ? 'Saving…' : 'Save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
