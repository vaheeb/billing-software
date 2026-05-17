import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';

/// "Log this as Expense / Income?" confirmation dialog.
///
/// Used right before saving any cash-flow record (used-phone payouts,
/// salary payments, supplier purchases, sales-return refunds, exchange
/// refunds, …). The cashier sees the amount + payment mode + a one-line
/// hint of what will land in the books, and chooses Yes / No / Cancel.
///
/// Returns:
///   true   — record as the proposed ledger entry (caller sets the
///            corresponding `recordAsExpense`/`recordAsIncome` flag)
///   false  — skip the ledger entry, just save the source row
///   null   — cashier dismissed (treat as cancel everywhere we use it)
///
/// Usage:
///   final ans = await showLedgerConfirmDialog(
///     context,
///     kind: LedgerKind.expense,
///     amount: 1500,
///     paymentMode: 'CASH',
///     category: 'Salary',
///     summary: 'Salary paid to Ravi for 2026-04',
///   );
///   if (ans == null) return; // cancel — abort save
///   final body = { ..., 'recordAsExpense': ans };
enum LedgerKind { expense, income }

Future<bool?> showLedgerConfirmDialog(
  BuildContext context, {
  required LedgerKind kind,
  required double amount,
  required String paymentMode,
  required String category,
  required String summary,
  String? extraHint,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LedgerConfirmDialog(
      kind: kind,
      amount: amount,
      paymentMode: paymentMode,
      category: category,
      summary: summary,
      extraHint: extraHint,
    ),
  );
}

class _LedgerConfirmDialog extends StatelessWidget {
  final LedgerKind kind;
  final double amount;
  final String paymentMode;
  final String category;
  final String summary;
  final String? extraHint;

  const _LedgerConfirmDialog({
    required this.kind,
    required this.amount,
    required this.paymentMode,
    required this.category,
    required this.summary,
    this.extraHint,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final isExpense = kind == LedgerKind.expense;

    // Color theme & headline differ for in-vs-out.
    final headerColors = isExpense
        ? const [Color(0xFFEF4444), Color(0xFFF97316)]
        : const [Color(0xFF10B981), Color(0xFF06B6D4)];
    final accentColor = isExpense
        ? const Color(0xFFEF4444)
        : const Color(0xFF10B981);
    final accentDarker = isExpense
        ? const Color(0xFFDC2626)
        : const Color(0xFF059669);
    final headerIcon = isExpense
        ? Icons.payments_outlined
        : Icons.savings_outlined;
    final headerTitle =
        isExpense ? 'Log as Expense?' : 'Log as Income?';
    final headerSubtitle = isExpense
        ? "Cash is going out — should this also show up under Expenses?"
        : "Cash is coming in — should this also show up under Income?";

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: EdgeInsets.zero,
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      title: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: headerColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35), width: 0.6),
              ),
              child: Icon(headerIcon, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(headerTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      )),
                  const SizedBox(height: 2),
                  Text(headerSubtitle,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        height: 1.3,
                      )),
                ],
              ),
            ),
          ],
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          // Amount + payment mode tile
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                  color: accentColor.withValues(alpha: 0.25), width: 0.6),
            ),
            child: Row(
              children: [
                Icon(headerIcon, size: 18, color: accentDarker),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(category,
                          style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4)),
                      const SizedBox(height: 1),
                      Text(summary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.palette.muted,
                            height: 1.35,
                          )),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(fmt.format(amount),
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: accentDarker,
                          letterSpacing: -0.4,
                        )),
                    Text(paymentMode.replaceAll('_', ' '),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                          color: context.palette.muted,
                        )),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Builder(builder: (context) {
            final palette = context.palette;
            return Text(
              extraHint ??
                  (isExpense
                      ? "Tap Yes and we'll add ${fmt.format(amount)} under "
                          "the $category category, paid by ${paymentMode.replaceAll('_', ' ')}, "
                          "and link it to this transaction. Tap No to skip the "
                          "Expense entry."
                      : "Tap Yes and we'll add ${fmt.format(amount)} under "
                          "the $category category as Income. Tap No to skip "
                          "the Income entry."),
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: palette.muted,
              ),
            );
          }),
          const SizedBox(height: 8),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop<bool>(context, false),
          child: Text(isExpense ? 'No, skip Expense' : 'No, skip Income'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop<bool>(context, true),
          icon: const Icon(Icons.check_circle_outline, size: 18),
          label: Text(
              isExpense ? 'Yes, log as Expense' : 'Yes, log as Income'),
        ),
      ],
    );
  }
}
