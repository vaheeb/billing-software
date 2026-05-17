import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import '../billing/billing_subscription_api.dart' as billing;
import '../billing/plan_lock_chip.dart';
import 'supplier_detail_screen.dart';
import 'suppliers_api.dart';

class SuppliersScreen extends ConsumerStatefulWidget {
  const SuppliersScreen({super.key});
  @override
  ConsumerState<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends ConsumerState<SuppliersScreen> {
  String? _search;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final canManage = auth is AuthSignedIn &&
        auth.user.permissions.contains('supplier.manage');
    final async = ref.watch(suppliersListProvider(_search));
    final unlocked = isPlanAtLeast(ref, billing.ShopPlan.business);

    return PlanGateOverlay(
      isLocked: !unlocked,
      requiredPlan: 'Business',
      child: RefreshIndicator(
      onRefresh: () async =>
          ref.invalidate(suppliersListProvider(_search)),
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
                    const Text('Suppliers',
                        style: TextStyle(
                            fontSize: 24, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      'Track purchases from your wholesalers and pending balances.',
                      style: TextStyle(
                          fontSize: 13, color: palette.muted),
                    ),
                  ],
                ),
              ),
              if (canManage)
                FilledButton.icon(
                  onPressed: () => _openAddSupplier(context, ref),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add supplier'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            onChanged: (v) =>
                setState(() => _search = v.isEmpty ? null : v),
            decoration: const InputDecoration(
              hintText: 'Search by name / phone / contact',
              prefixIcon: Icon(Icons.search, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          async.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary)),
            ),
            error: (e, _) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text('$e'),
              ),
            ),
            data: (suppliers) {
              if (suppliers.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(Icons.local_shipping_outlined,
                              size: 40, color: palette.muted),
                          const SizedBox(height: 10),
                          Text('No suppliers yet',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: palette.muted)),
                          const SizedBox(height: 4),
                          Text('Add your first wholesaler to start tracking.',
                              style: TextStyle(
                                  fontSize: 12.5, color: palette.muted)),
                        ],
                      ),
                    ),
                  ),
                );
              }
              // Top summary
              double totalDue = 0;
              double totalPurchased = 0;
              double totalPaid = 0;
              for (final s in suppliers) {
                if (s.totals != null) {
                  totalDue += s.totals!.balance;
                  totalPurchased += s.totals!.purchased;
                  totalPaid += s.totals!.paid;
                }
              }
              final fmt =
                  NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
              return Column(
                children: [
                  _OverallCard(
                    purchased: fmt.format(totalPurchased),
                    paid: fmt.format(totalPaid),
                    balance: fmt.format(totalDue),
                    balanceAmount: totalDue,
                  ),
                  const SizedBox(height: 16),
                  for (final s in suppliers) ...[
                    _SupplierCard(supplier: s),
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

class _OverallCard extends StatelessWidget {
  final String purchased;
  final String paid;
  final String balance;
  final double balanceAmount;
  const _OverallCard({
    required this.purchased,
    required this.paid,
    required this.balance,
    required this.balanceAmount,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [VybixColors.primary, Color(0xFF7C3AED), VybixColors.accent],
        ),
        boxShadow: [
          BoxShadow(
            color: VybixColors.primary.withValues(alpha: 0.3),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 560;
        final cells = <Widget>[
          _cell('Total purchased', purchased, Icons.shopping_cart_outlined),
          _cell('Paid to date', paid, Icons.check_circle_outline),
          _cell(
            balanceAmount >= 0
                ? 'You owe suppliers'
                : 'Supplier credit',
            balance,
            Icons.account_balance_wallet_outlined,
            emphasize: true,
          ),
        ];
        if (wide) {
          return Row(
            children: [
              for (int i = 0; i < cells.length; i++) ...[
                Expanded(child: cells[i]),
                if (i < cells.length - 1)
                  Container(
                    width: 1,
                    height: 54,
                    color: Colors.white.withValues(alpha: 0.2),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                  ),
              ],
            ],
          );
        }
        return Column(
          children: [
            for (int i = 0; i < cells.length; i++) ...[
              cells[i],
              if (i < cells.length - 1)
                Divider(
                    height: 20,
                    color: Colors.white.withValues(alpha: 0.2)),
            ],
          ],
        );
      }),
    );
  }

  Widget _cell(String label, String value, IconData icon,
      {bool emphasize = false}) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: Colors.white, size: 18),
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
                    letterSpacing: 0.3,
                  )),
              const SizedBox(height: 4),
              Text(value,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: emphasize ? 18 : 15,
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ],
    );
  }
}

class _SupplierCard extends StatelessWidget {
  final Supplier supplier;
  const _SupplierCard({required this.supplier});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final t = supplier.totals;
    final balance = t?.balance ?? supplier.openingBalance;
    final isOwing = balance > 0;
    final isZero = balance.abs() < 0.01;
    final balColor = isZero
        ? const Color(0xFF9CA3AF)
        : (isOwing
            ? const Color(0xFFEF4444)
            : const Color(0xFF22C55E));

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => SupplierDetailScreen(supplierId: supplier.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: VybixColors.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.local_shipping,
                        color: VybixColors.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(supplier.name,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700),
                                  overflow: TextOverflow.ellipsis),
                            ),
                            if (supplier.category != null &&
                                supplier.category!.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              _Chip(
                                  label: supplier.category!,
                                  color: VybixColors.primary),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (supplier.contactName != null &&
                                supplier.contactName!.isNotEmpty)
                              supplier.contactName!,
                            if (supplier.phone != null)
                              supplier.phone!,
                            if (supplier.city != null &&
                                supplier.city!.isNotEmpty)
                              supplier.city!,
                          ].join(' · '),
                          style: TextStyle(
                              fontSize: 12, color: palette.muted),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 20),
                ],
              ),
              const SizedBox(height: 14),
              Divider(color: palette.border, height: 1),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _stat(
                      context,
                      'Purchased',
                      t == null ? '—' : fmt.format(t.purchased),
                      '${t?.purchaseCount ?? 0} order${(t?.purchaseCount ?? 0) == 1 ? '' : 's'}',
                      VybixColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _stat(
                      context,
                      'Paid',
                      t == null ? '—' : fmt.format(t.paid),
                      '',
                      const Color(0xFF22C55E),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _stat(
                      context,
                      isOwing
                          ? 'Balance due'
                          : (isZero ? 'Settled' : 'Credit'),
                      fmt.format(balance.abs()),
                      '',
                      balColor,
                      big: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(BuildContext context, String label, String value,
      String sub, Color color,
      {bool big = false}) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: palette.muted,
                letterSpacing: 0.3,
              )),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                fontSize: big ? 16 : 14,
                fontWeight: FontWeight.w800,
                color: color,
              ),
              overflow: TextOverflow.ellipsis),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sub,
                style: TextStyle(
                    fontSize: 10.5, color: palette.muted)),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color color;
  const _Chip({required this.label, required this.color});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color)),
    );
  }
}

/// ─── Add supplier dialog ────────────────────────────────────
Future<void> _openAddSupplier(BuildContext context, WidgetRef ref) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _AddSupplierDialog(),
  );
  ref.invalidate(suppliersListProvider);
}

class _AddSupplierDialog extends ConsumerStatefulWidget {
  const _AddSupplierDialog();
  @override
  ConsumerState<_AddSupplierDialog> createState() =>
      _AddSupplierDialogState();
}

class _AddSupplierDialogState extends ConsumerState<_AddSupplierDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _gstin = TextEditingController();
  final _category = TextEditingController();
  final _openingBalance = TextEditingController(text: '0');
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [
      _name, _contact, _phone, _email, _address, _city,
      _gstin, _category, _openingBalance,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref.read(suppliersApiProvider).create({
        'name': _name.text.trim(),
        if (_contact.text.trim().isNotEmpty)
          'contactName': _contact.text.trim(),
        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
        if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
        if (_address.text.trim().isNotEmpty)
          'address': _address.text.trim(),
        if (_city.text.trim().isNotEmpty) 'city': _city.text.trim(),
        if (_gstin.text.trim().isNotEmpty) 'gstin': _gstin.text.trim(),
        if (_category.text.trim().isNotEmpty)
          'category': _category.text.trim(),
        'openingBalance': double.tryParse(_openingBalance.text) ?? 0,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Supplier added')),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed to add supplier';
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
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.local_shipping, size: 20),
                      const SizedBox(width: 8),
                      const Text('Add supplier',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _fld('Supplier name *', _name, required: true),
                  _row([
                    _fld('Contact person', _contact),
                    _fldPhone('Phone', _phone),
                  ]),
                  _row([
                    _fld('Email', _email,
                        keyboardType: TextInputType.emailAddress),
                    _fld('Category', _category,
                        hint: 'Phones / Computers / Accessories'),
                  ]),
                  _fld('Address', _address),
                  _row([
                    _fld('City', _city),
                    _fld('GSTIN', _gstin),
                  ]),
                  _fld('Opening balance (₹) — pending before Vybix',
                      _openingBalance,
                      number: true),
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
                      label: Text(_loading ? 'Adding…' : 'Add supplier'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fld(
    String label,
    TextEditingController ctrl, {
    String? hint,
    bool required = false,
    bool number = false,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.palette.muted)),
          const SizedBox(height: 6),
          TextFormField(
            controller: ctrl,
            keyboardType: keyboardType ??
                (number
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : null),
            validator: required
                ? (v) =>
                    (v == null || v.trim().length < 2) ? 'Required' : null
                : null,
            decoration: InputDecoration(hintText: hint),
          ),
        ],
      ),
    );
  }

  Widget _fldPhone(String label, TextEditingController ctrl) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.palette.muted)),
          const SizedBox(height: 6),
          TextFormField(
            controller: ctrl,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(12),
            ],
          ),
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
