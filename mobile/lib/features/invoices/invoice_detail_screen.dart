import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:dio/dio.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import '../print/print_models.dart';
import '../print/print_preview_screen.dart';
import '../shop_settings/shop_settings_api.dart';
import 'invoices_api.dart';

/// Full-screen wrapper around [InvoiceDetailPanel].
///
/// Kept for backwards compatibility with places that still push the detail
/// as its own route (Customer detail → recent invoice row). New callers
/// should embed [InvoiceDetailPanel] directly as an inline panel or a
/// modal bottom sheet.
class InvoiceDetailScreen extends ConsumerWidget {
  final String invoiceId;
  const InvoiceDetailScreen({super.key, required this.invoiceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.bg,
      body: InvoiceDetailPanel(
        invoiceId: invoiceId,
        onClose: () => Navigator.of(context).pop(),
      ),
    );
  }
}

/// Reusable invoice detail panel — renders the status hero, shop header,
/// customer / line-items / totals / payments / notes cards.
///
/// Can be hosted in three ways:
///   • Full-screen via [InvoiceDetailScreen] (the old behaviour).
///   • As the right-hand pane of the Invoices list on wide screens.
///   • Inside a modal bottom sheet on narrow screens.
///
/// When hosted outside a Scaffold pass [onClose] to render an inline close
/// button on the hero (instead of leaning on a route-level back button).
class InvoiceDetailPanel extends ConsumerWidget {
  final String invoiceId;
  final VoidCallback? onClose;
  const InvoiceDetailPanel({
    super.key,
    required this.invoiceId,
    this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final invAsync = ref.watch(invoiceDetailProvider(invoiceId));
    final shopAsync = ref.watch(myShopProvider);

    return Container(
      color: palette.surface,
      child: invAsync.when(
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
        data: (inv) => RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(invoiceDetailProvider(invoiceId)),
          child: ListView(
            padding: const EdgeInsets.all(20),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _DetailHeaderActions(
                invoiceNo: inv.summary.invoiceNo,
                isVoid: inv.summary.status == 'CANCELLED',
                onPrint: () => _openPrintPreview(
                  context,
                  ref,
                  invoiceId: invoiceId,
                  shopAsync: shopAsync,
                ),
                onVoid: () => _confirmVoid(
                  context,
                  ref,
                  invoiceId: invoiceId,
                  invoiceNo: inv.summary.invoiceNo,
                ),
                onClose: onClose,
              ),
              const SizedBox(height: 12),
              _StatusHero(inv: inv),
              const SizedBox(height: 14),
              shopAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
                data: (b) => _ShopHeaderCard(shop: b.shop, inv: inv),
              ),
              const SizedBox(height: 14),
              _CustomerCard(inv: inv),
              const SizedBox(height: 14),
              _LinesCard(inv: inv),
              const SizedBox(height: 14),
              _TotalsCard(inv: inv),
              const SizedBox(height: 14),
              _PaymentsCard(inv: inv),
              if (inv.notes != null && inv.notes!.isNotEmpty) ...[
                const SizedBox(height: 14),
                _NotesCard(notes: inv.notes!),
              ],
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact action bar shown at the top of the detail panel — invoice
/// number (copyable), Print button, and optional Close.
class _DetailHeaderActions extends ConsumerWidget {
  final String invoiceNo;
  final bool isVoid;
  final VoidCallback onPrint;
  final VoidCallback onVoid;
  final VoidCallback? onClose;
  const _DetailHeaderActions({
    required this.invoiceNo,
    required this.isVoid,
    required this.onPrint,
    required this.onVoid,
    this.onClose,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final canVoid = auth is AuthSignedIn &&
        auth.user.permissions.contains('invoice.void');
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: VybixColors.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: VybixColors.primary.withValues(alpha: 0.25),
              width: 0.7,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.tag,
                  size: 13, color: VybixColors.primary),
              const SizedBox(width: 5),
              Text(invoiceNo,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'monospace',
                    color: VybixColors.primary,
                    letterSpacing: 0.2,
                  )),
            ],
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          tooltip: 'Copy invoice number',
          iconSize: 16,
          icon: Icon(Icons.copy, color: palette.muted),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: invoiceNo));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Invoice number copied'),
                behavior: SnackBarBehavior.floating,
                duration: Duration(seconds: 1),
              ),
            );
          },
        ),
        const Spacer(),
        if (canVoid && !isVoid) ...[
          OutlinedButton.icon(
            onPressed: onVoid,
            icon: const Icon(Icons.cancel_outlined,
                size: 16, color: Color(0xFFEF4444)),
            label: const Text('Void',
                style: TextStyle(
                  color: Color(0xFFEF4444),
                  fontWeight: FontWeight.w700,
                )),
            style: OutlinedButton.styleFrom(
              side:
                  const BorderSide(color: Color(0xFFEF4444), width: 1.0),
            ),
          ),
          const SizedBox(width: 8),
        ],
        FilledButton.icon(
          onPressed: onPrint,
          icon: const Icon(Icons.print_outlined, size: 16),
          label: const Text('Print'),
        ),
        if (onClose != null) ...[
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close, size: 20),
            onPressed: onClose,
          ),
        ],
      ],
    );
  }
}

/// ─── Status hero ───────────────────────────────────────────
class _StatusHero extends StatelessWidget {
  final InvoiceFull inv;
  const _StatusHero({required this.inv});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final s = inv.summary;
    final (label, gradient) = switch (s.status) {
      'PAID' => (
        'PAID',
        const LinearGradient(
            colors: [Color(0xFF22C55E), Color(0xFF10B981)])
      ),
      'PARTIALLY_PAID' => (
        'PARTIALLY PAID',
        const LinearGradient(
            colors: [Color(0xFFF59E0B), Color(0xFFEF4444)])
      ),
      'ISSUED' => (
        'ISSUED',
        const LinearGradient(colors: [VybixColors.primary, Color(0xFF7C3AED)])
      ),
      'CANCELLED' => (
        'CANCELLED',
        const LinearGradient(colors: [Color(0xFF9CA3AF), Color(0xFF6B7280)])
      ),
      'REFUNDED' => (
        'REFUNDED',
        const LinearGradient(colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)])
      ),
      _ => (
        s.status,
        const LinearGradient(colors: [Color(0xFF9CA3AF), Color(0xFF6B7280)])
      ),
    };
    final due = s.balance;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: gradient,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    )),
              ),
              const SizedBox(width: 10),
              Text(
                DateFormat('d MMM yyyy · h:mm a').format(s.issuedAt),
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(fmt.format(s.total),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
              )),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _pill(Icons.check_circle_outline,
                  'Paid ${fmt.format(s.amountPaid)}'),
              if (due > 0)
                _pill(Icons.hourglass_empty, 'Due ${fmt.format(due)}'),
              _pill(Icons.payment, s.paymentMode.replaceAll('_', ' ')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 12),
          const SizedBox(width: 4),
          Text(label,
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

/// ─── Shop header ───────────────────────────────────────────
class _ShopHeaderCard extends StatelessWidget {
  final MyShop shop;
  final InvoiceFull inv;
  const _ShopHeaderCard({required this.shop, required this.inv});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final logoUrl = absoluteUrl(shop.logoUrl);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                gradient: logoUrl == null
                    ? const LinearGradient(colors: [
                        VybixColors.primary,
                        VybixColors.accent,
                      ])
                    : null,
                color: logoUrl == null ? null : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: logoUrl != null
                  ? Image.network(logoUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Center(
                          child: Text(shop.name[0].toUpperCase(),
                              style: const TextStyle(
                                  color: VybixColors.primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 22))))
                  : Center(
                      child: Text(shop.name[0].toUpperCase(),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800)),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shop.name,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                  if (shop.addressLine != null)
                    Text(shop.addressLine!,
                        style: TextStyle(
                            fontSize: 12, color: palette.muted)),
                  Text(
                    [shop.city, shop.state, shop.pincode]
                        .where((e) => e != null && e.isNotEmpty)
                        .join(' · '),
                    style:
                        TextStyle(fontSize: 12, color: palette.muted),
                  ),
                  if (shop.gstin != null) ...[
                    const SizedBox(height: 4),
                    Text('GSTIN: ${shop.gstin}',
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3)),
                  ],
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Text('TAX INVOICE',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    )),
                const SizedBox(height: 2),
                Text(inv.summary.invoiceNo,
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w800)),
                if (inv.createdByName != null) ...[
                  const SizedBox(height: 2),
                  Text('Cashier: ${inv.createdByName!}',
                      style: TextStyle(
                          fontSize: 10.5, color: palette.muted)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// ─── Customer ───────────────────────────────────────────────
class _CustomerCard extends StatelessWidget {
  final InvoiceFull inv;
  const _CustomerCard({required this.inv});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final s = inv.summary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: VybixColors.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.person_outline,
                  color: VybixColors.primary, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('CUSTOMER',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: palette.muted,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      )),
                  const SizedBox(height: 2),
                  Text(s.displayCustomer,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800)),
                  if (s.customerPhone != null)
                    Text(s.customerPhone!,
                        style: TextStyle(
                            fontSize: 12, color: palette.muted)),
                  if (inv.customerCity != null ||
                      inv.customerAddress != null)
                    Text(
                      [inv.customerAddress, inv.customerCity]
                          .where((e) => e != null && e.isNotEmpty)
                          .join(', '),
                      style: TextStyle(
                          fontSize: 11.5, color: palette.muted),
                    ),
                  if (inv.customerGstin != null)
                    Text('GSTIN ${inv.customerGstin}',
                        style: TextStyle(
                            fontSize: 11, color: palette.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ─── Line items ─────────────────────────────────────────────
class _LinesCard extends StatelessWidget {
  final InvoiceFull inv;
  const _LinesCard({required this.inv});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.shopping_bag_outlined, size: 16),
                const SizedBox(width: 6),
                Text('Items · ${inv.lines.length}',
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < inv.lines.length; i++) ...[
              _LineRow(line: inv.lines[i]),
              if (i < inv.lines.length - 1)
                Divider(color: palette.border, height: 18),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.surface2,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.functions, size: 14, color: palette.muted),
                  const SizedBox(width: 6),
                  Text('Subtotal',
                      style: TextStyle(
                          fontSize: 12, color: palette.muted)),
                  const Spacer(),
                  Text(fmt.format(inv.summary.subtotal),
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  final InvoiceLine line;
  const _LineRow({required this.line});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final qty = line.quantity == line.quantity.round()
        ? line.quantity.toInt().toString()
        : line.quantity.toStringAsFixed(2);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(line.description,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Wrap(
                spacing: 8,
                children: [
                  Text('$qty × ${fmt.format(line.unitPrice)}',
                      style: TextStyle(
                          fontSize: 11.5, color: palette.muted)),
                  if (line.discount > 0)
                    Text('Disc ${fmt.format(line.discount)}',
                        style: TextStyle(
                            fontSize: 11.5, color: palette.muted)),
                  if (line.hsnCode != null)
                    Text('HSN ${line.hsnCode}',
                        style: TextStyle(
                            fontSize: 11.5, color: palette.muted)),
                  if (line.taxRatePct > 0)
                    Text(
                        'GST ${line.taxRatePct.toStringAsFixed(line.taxRatePct == line.taxRatePct.roundToDouble() ? 0 : 2)}% (${fmt.format(line.taxAmount)})',
                        style: TextStyle(
                            fontSize: 11.5, color: palette.muted)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(fmt.format(line.lineTotal),
            style: const TextStyle(
                fontSize: 13.5, fontWeight: FontWeight.w800)),
      ],
    );
  }
}

/// ─── Totals ─────────────────────────────────────────────────
class _TotalsCard extends StatelessWidget {
  final InvoiceFull inv;
  const _TotalsCard({required this.inv});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final s = inv.summary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _row(context, 'Subtotal', fmt.format(s.subtotal)),
            if (inv.cgst > 0) _row(context, 'CGST', fmt.format(inv.cgst)),
            if (inv.sgst > 0) _row(context, 'SGST', fmt.format(inv.sgst)),
            if (inv.igst > 0) _row(context, 'IGST', fmt.format(inv.igst)),
            if (inv.discount > 0)
              _row(context, 'Discount', '- ${fmt.format(inv.discount)}'),
            if (inv.roundOff != 0)
              _row(
                context,
                'Round off',
                inv.roundOff < 0
                    ? '- ${fmt.format(inv.roundOff.abs())}'
                    : fmt.format(inv.roundOff),
              ),
            const SizedBox(height: 4),
            Divider(color: context.palette.border),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('TOTAL',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    )),
                Text(fmt.format(s.total),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: VybixColors.primary,
                    )),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                  fontSize: 12.5,
                  color: context.palette.muted,
                  fontWeight: FontWeight.w600)),
          Text(v,
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// ─── Payments ───────────────────────────────────────────────
class _PaymentsCard extends StatelessWidget {
  final InvoiceFull inv;
  const _PaymentsCard({required this.inv});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.payments_outlined, size: 16),
                const SizedBox(width: 6),
                const Text('Payments',
                    style: TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w800)),
                const Spacer(),
                Text('Paid ${fmt.format(inv.summary.amountPaid)}',
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF22C55E))),
              ],
            ),
            const SizedBox(height: 8),
            if (inv.payments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text('No payments recorded yet.',
                    style: TextStyle(color: palette.muted, fontSize: 12.5)),
              )
            else
              for (int i = 0; i < inv.payments.length; i++) ...[
                _PaymentRow(payment: inv.payments[i]),
                if (i < inv.payments.length - 1)
                  Divider(color: palette.border, height: 12),
              ],
          ],
        ),
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  final InvoicePayment payment;
  const _PaymentRow({required this.payment});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final icon = switch (payment.mode) {
      'CASH' => Icons.payments,
      'UPI' => Icons.qr_code,
      'CARD' => Icons.credit_card,
      'BANK_TRANSFER' => Icons.account_balance,
      'CREDIT' => Icons.schedule,
      'MIXED' => Icons.layers,
      _ => Icons.attach_money,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: palette.surface2,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 16, color: palette.muted),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(payment.mode.replaceAll('_', ' '),
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700)),
                Text(
                    '${DateFormat('d MMM · h:mm a').format(payment.paidAt)}${payment.reference != null ? "  ·  ref ${payment.reference}" : ""}',
                    style:
                        TextStyle(fontSize: 11, color: palette.muted)),
              ],
            ),
          ),
          Text(fmt.format(payment.amount),
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// ─── Notes ──────────────────────────────────────────────────
class _NotesCard extends StatelessWidget {
  final String notes;
  const _NotesCard({required this.notes});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.sticky_note_2_outlined, size: 15),
                SizedBox(width: 6),
                Text('Notes',
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            Text(notes,
                style: const TextStyle(fontSize: 13, height: 1.45)),
          ],
        ),
      ),
    );
  }
}

/// Build the InvoicePrintData from the API and push the print preview.
/// Pre-fills size + template from the shop's saved preferences. The user
/// can override either inside the preview before printing.
Future<void> _openPrintPreview(
  BuildContext context,
  WidgetRef ref, {
  required String invoiceId,
  required AsyncValue<MyShopBundle> shopAsync,
}) async {
  final shop = shopAsync.whenOrNull(data: (b) => b.shop);
  if (shop == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Shop info not loaded yet — try again')),
    );
    return;
  }

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(
        child: CircularProgressIndicator(
            strokeWidth: 2, color: VybixColors.primary)),
  );
  try {
    final raw = await ref.read(invoicesApiProvider).getRaw(invoiceId);
    if (!context.mounted) return;
    Navigator.of(context).pop(); // close spinner
    final data = InvoicePrintData.fromApi(
      shopJson: shop.toJson(),
      invoiceJson: raw,
    );
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PrintPreviewScreen(
        data: data,
        initialSize: PrintSize.fromWire(shop.printSize),
        initialTemplate: PrintTemplate.fromWire(shop.printTemplate),
        title: 'Print invoice',
      ),
    ));
  } catch (e) {
    if (!context.mounted) return;
    Navigator.of(context).pop(); // close spinner
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not load invoice: $e')),
    );
  }
}


/// Confirms voiding the bill, asks for a reason (≥ 3 chars), then calls
/// `POST /invoices/:id/void`. On success the detail provider is
/// invalidated so the status hero flips to CANCELLED.
Future<void> _confirmVoid(
  BuildContext context,
  WidgetRef ref, {
  required String invoiceId,
  required String invoiceNo,
}) async {
  final reasonCtrl = TextEditingController();
  final busy = ValueNotifier<bool>(false);
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) {
      return ValueListenableBuilder<bool>(
          valueListenable: busy,
          builder: (ctx, isBusy, _) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.cancel_outlined,
                    color: Color(0xFFEF4444), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Void invoice $invoiceNo?',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'This will mark the invoice CANCELLED, restore the '
                  'stock and log the action against your account. '
                  'It cannot be undone.',
                  style: TextStyle(fontSize: 13, height: 1.5),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  autofocus: true,
                  maxLength: 500,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Reason (required)',
                    hintText:
                        'e.g. Wrong customer · Duplicate bill · Item taken back',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  isBusy ? null : () => Navigator.pop(dialogCtx, false),
              child: const Text('Keep invoice'),
            ),
            FilledButton.icon(
              onPressed: isBusy
                  ? null
                  : () async {
                      final reason = reasonCtrl.text.trim();
                      if (reason.length < 3) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content:
                                Text('Please enter a reason (≥ 3 chars)'),
                          ),
                        );
                        return;
                      }
                      busy.value = true;
                      try {
                        await ref
                            .read(invoicesApiProvider)
                            .voidInvoice(invoiceId, reason: reason);
                        if (!ctx.mounted) return;
                        Navigator.pop(dialogCtx, true);
                      } on DioException catch (e) {
                        busy.value = false;
                        final msg = (e.response?.data is Map &&
                                (e.response!.data['message'] is String))
                            ? e.response!.data['message'] as String
                            : 'Could not void invoice';
                        if (!ctx.mounted) return;
                        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                          content: Text(msg),
                          backgroundColor:
                              Theme.of(ctx).colorScheme.error,
                        ));
                      } catch (e) {
                        busy.value = false;
                        if (!ctx.mounted) return;
                        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                          content: Text('$e'),
                          backgroundColor:
                              Theme.of(ctx).colorScheme.error,
                        ));
                      }
                    },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
              ),
              icon: isBusy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.cancel_outlined, size: 16),
              label: Text(isBusy ? 'Voiding…' : 'Void invoice'),
            ),
          ],
        );
      });
    },
  );
  busy.dispose();
  if (ok == true) {
    ref.invalidate(invoiceDetailProvider(invoiceId));
    ref.invalidate(invoicesListProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Invoice $invoiceNo voided'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }
}
