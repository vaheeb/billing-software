import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import 'product_form_dialog.dart';
import 'stock_api.dart';

class ProductDetailScreen extends ConsumerWidget {
  final String productId;
  const ProductDetailScreen({super.key, required this.productId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final canEdit = auth is AuthSignedIn &&
        auth.user.permissions.contains('product.edit');
    final async = ref.watch(productDetailProvider(productId));
    return Scaffold(
      backgroundColor: palette.bg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: async.maybeWhen(
          data: (d) => Text(d.product.name,
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800)),
          orElse: () => const Text('Product'),
        ),
        actions: [
          if (canEdit)
            async.maybeWhen(
              data: (d) => IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit),
                onPressed: () async {
                  await showDialog<void>(
                    context: context,
                    builder: (_) => ProductFormDialog(existing: d.product),
                  );
                  ref.invalidate(productDetailProvider(productId));
                  ref.invalidate(stockListProvider);
                },
              ),
              orElse: () => const SizedBox.shrink(),
            ),
        ],
      ),
      body: async.when(
        loading: () => const Center(
            child: CircularProgressIndicator(
                strokeWidth: 2, color: VybixColors.primary)),
        error: (e, _) => Center(child: Text('$e')),
        data: (d) => RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(productDetailProvider(productId)),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _ProductHero(product: d.product),
              const SizedBox(height: 14),
              _InfoCard(product: d.product),
              const SizedBox(height: 14),
              if (d.product.isSerialized)
                _UnitsCard(
                  productId: d.product.id,
                  units: d.units,
                  canEdit: canEdit,
                )
              else
                _NonSerializedCard(
                  product: d.product,
                  branches: d.branchStock,
                  canEdit: canEdit,
                ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductHero extends StatelessWidget {
  final StockProduct product;
  const _ProductHero({required this.product});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final gradient = product.isSerialized
        ? const LinearGradient(
            colors: [VybixColors.primary, Color(0xFF7C3AED)])
        : const LinearGradient(
            colors: [Color(0xFF06B6D4), VybixColors.primary]);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: gradient,
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              _icon(product.category),
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(
                  [product.brand, product.model, product.sku]
                      .where((e) => e != null && e.isNotEmpty)
                      .join(' · '),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _pill(Icons.inventory_2_outlined,
                        '${product.inStock} in stock'),
                    _pill(Icons.local_offer_outlined,
                        fmt.format(product.unitPrice)),
                    if (product.isSerialized)
                      _pill(Icons.qr_code_2, 'Serialized'),
                    if (!product.active) _pill(Icons.block, 'Inactive'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 11),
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

  IconData _icon(String c) {
    return switch (c) {
      'PHONE' => Icons.smartphone,
      'COMPUTER' => Icons.laptop_mac,
      'ACCESSORY' => Icons.cable,
      'SIM' => Icons.sim_card,
      'REPAIR_SERVICE' => Icons.build,
      _ => Icons.inventory_2,
    };
  }
}

class _InfoCard extends StatelessWidget {
  final StockProduct product;
  const _InfoCard({required this.product});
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
            const Text('Details',
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            _kv(palette, 'Retail price', fmt.format(product.unitPrice)),
            if (product.wholesalePrice != null)
              _kv(palette, 'Wholesale price',
                  fmt.format(product.wholesalePrice!)),
            if (product.costPrice != null)
              _kv(palette, 'Cost price', fmt.format(product.costPrice!)),
            _kv(palette, 'GST',
                '${product.taxRatePct.toStringAsFixed(0)}%'),
            if (product.hsnCode != null)
              _kv(palette, 'HSN', product.hsnCode!),
            if (product.barcode != null)
              _kv(palette, 'Barcode', product.barcode!),
            _kv(palette, 'Category',
                _categoryLabel(product.category)),
          ],
        ),
      ),
    );
  }

  Widget _kv(VybixPalette palette, String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(k,
                style: TextStyle(
                    fontSize: 12, color: palette.muted,
                    fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: Text(v,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  String _categoryLabel(String c) {
    return switch (c) {
      'PHONE' => 'Phone',
      'COMPUTER' => 'Computer',
      'ACCESSORY' => 'Accessory',
      'SIM' => 'SIM',
      'REPAIR_SERVICE' => 'Repair Service',
      _ => c,
    };
  }
}

/// ─── Serialized units card ──────────────────────────────────
class _UnitsCard extends ConsumerWidget {
  final String productId;
  final List<StockUnit> units;
  final bool canEdit;
  const _UnitsCard({
    required this.productId,
    required this.units,
    required this.canEdit,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final byStatus = <String, int>{};
    for (final u in units) {
      byStatus[u.status] = (byStatus[u.status] ?? 0) + 1;
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.qr_code_2, size: 16),
                const SizedBox(width: 6),
                Text('Units · ${units.length}',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800)),
                const Spacer(),
                if (canEdit)
                  TextButton.icon(
                    onPressed: () async {
                      await showDialog<void>(
                        context: context,
                        builder: (_) =>
                            AddUnitDialog(productId: productId),
                      );
                      ref.invalidate(productDetailProvider(productId));
                      ref.invalidate(stockListProvider);
                    },
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add unit'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _statusChip('In stock',
                    byStatus['IN_STOCK'] ?? 0, const Color(0xFF22C55E)),
                _statusChip('Sold', byStatus['SOLD'] ?? 0,
                    const Color(0xFF9CA3AF)),
                _statusChip('Reserved',
                    byStatus['RESERVED'] ?? 0, const Color(0xFFF59E0B)),
                _statusChip('Returned',
                    byStatus['RETURNED'] ?? 0, const Color(0xFF06B6D4)),
                _statusChip('Exchanged-in',
                    byStatus['EXCHANGED_IN'] ?? 0, const Color(0xFF8B5CF6)),
                _statusChip('Damaged',
                    byStatus['DAMAGED'] ?? 0, const Color(0xFFEF4444)),
              ],
            ),
            const SizedBox(height: 10),
            if (units.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.qr_code_2,
                          size: 36, color: palette.muted),
                      const SizedBox(height: 8),
                      Text('No units added yet.',
                          style: TextStyle(
                              fontSize: 12.5, color: palette.muted)),
                    ],
                  ),
                ),
              )
            else
              for (int i = 0; i < units.length; i++) ...[
                _UnitRow(
                  productId: productId,
                  unit: units[i],
                  canEdit: canEdit,
                ),
                if (i < units.length - 1)
                  Divider(color: palette.border, height: 12),
              ],
          ],
        ),
      ),
    );
  }

  Widget _statusChip(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$count',
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: color)),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: color)),
        ],
      ),
    );
  }
}

class _UnitRow extends ConsumerWidget {
  final String productId;
  final StockUnit unit;
  final bool canEdit;
  const _UnitRow({
    required this.productId,
    required this.unit,
    required this.canEdit,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final (label, color) = switch (unit.status) {
      'IN_STOCK' => ('In stock', const Color(0xFF22C55E)),
      'SOLD' => ('Sold', const Color(0xFF9CA3AF)),
      'RESERVED' => ('Reserved', const Color(0xFFF59E0B)),
      'RETURNED' => ('Returned', const Color(0xFF06B6D4)),
      'EXCHANGED_IN' => ('Exchanged-in', const Color(0xFF8B5CF6)),
      'DAMAGED' => ('Damaged', const Color(0xFFEF4444)),
      _ => (unit.status, const Color(0xFF9CA3AF)),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(Icons.qr_code_2, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(unit.identifier,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'monospace',
                          ),
                          overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(label,
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: color)),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (unit.storageGb != null) '${unit.storageGb}GB',
                    if (unit.color != null) unit.color!,
                    if (unit.condition != 'NEW') unit.condition,
                  ].join(' · '),
                  style:
                      TextStyle(fontSize: 11.5, color: palette.muted),
                ),
              ],
            ),
          ),
          if (canEdit && unit.status != 'SOLD')
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert,
                  color: palette.muted, size: 18),
              onSelected: (v) async {
                try {
                  await ref
                      .read(stockApiProvider)
                      .updateUnit(productId, unit.id, {'status': v});
                  ref.invalidate(productDetailProvider(productId));
                  ref.invalidate(stockListProvider);
                } on DioException catch (e) {
                  final msg = (e.response?.data is Map &&
                          (e.response!.data['message'] is String))
                      ? e.response!.data['message'] as String
                      : 'Update failed';
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(msg)));
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'IN_STOCK',
                    child: Text('Mark in stock')),
                PopupMenuItem(
                    value: 'DAMAGED', child: Text('Mark damaged')),
                PopupMenuItem(
                    value: 'RESERVED', child: Text('Reserve')),
                PopupMenuItem(
                    value: 'RETURNED',
                    child: Text('Mark returned')),
              ],
            ),
        ],
      ),
    );
  }
}

class AddUnitDialog extends ConsumerStatefulWidget {
  final String productId;
  const AddUnitDialog({super.key, required this.productId});
  @override
  ConsumerState<AddUnitDialog> createState() => _AddUnitDialogState();
}

class _AddUnitDialogState extends ConsumerState<AddUnitDialog> {
  final _imei = TextEditingController();
  final _imei2 = TextEditingController();
  final _serial = TextEditingController();
  final _color = TextEditingController();
  final _storage = TextEditingController();
  final _ram = TextEditingController();
  final _purchase = TextEditingController();
  final _selling = TextEditingController();
  String _condition = 'NEW';
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [
      _imei, _imei2, _serial, _color, _storage, _ram, _purchase, _selling,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    final body = <String, dynamic>{
      if (_imei.text.trim().isNotEmpty) 'imei1': _imei.text.trim(),
      if (_imei2.text.trim().isNotEmpty) 'imei2': _imei2.text.trim(),
      if (_serial.text.trim().isNotEmpty) 'serialNo': _serial.text.trim(),
      if (_color.text.trim().isNotEmpty) 'color': _color.text.trim(),
      if (_storage.text.trim().isNotEmpty)
        'storageGb': int.tryParse(_storage.text),
      if (_ram.text.trim().isNotEmpty) 'ramGb': int.tryParse(_ram.text),
      'condition': _condition,
      if (_purchase.text.trim().isNotEmpty)
        'purchasePrice': double.tryParse(_purchase.text),
      if (_selling.text.trim().isNotEmpty)
        'sellingPrice': double.tryParse(_selling.text),
    };
    try {
      await ref.read(stockApiProvider).addUnit(widget.productId, body);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unit added to stock')),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed to add unit';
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
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.add_box, size: 20),
                    const SizedBox(width: 8),
                    const Text('Add unit to stock',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _fld('IMEI 1', _imei, digits: true, maxLen: 20),
                _fld('IMEI 2 (optional)', _imei2,
                    digits: true, maxLen: 20),
                _fld('Serial no. (for laptops)', _serial),
                _row([
                  _fld('Color', _color, hint: 'Blue / Black'),
                  _fld('Storage GB', _storage,
                      keyboardType: TextInputType.number),
                ]),
                _row([
                  _fld('RAM GB', _ram, keyboardType: TextInputType.number),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Condition'),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final c in const [
                              ('NEW', 'New'),
                              ('USED', 'Used'),
                              ('REFURBISHED', 'Refurb'),
                            ])
                              ChoiceChip(
                                label: Text(c.$2),
                                selected: _condition == c.$1,
                                onSelected: (_) =>
                                    setState(() => _condition = c.$1),
                                selectedColor: VybixColors.primary
                                    .withValues(alpha: 0.15),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ]),
                _row([
                  _fld('Purchase price (₹)', _purchase, number: true),
                  _fld('Selling price (₹) — optional', _selling,
                      number: true),
                ]),
                const SizedBox(height: 14),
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
                    label: Text(_loading ? 'Adding…' : 'Add unit'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String t) => Text(t,
      style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: context.palette.muted));

  Widget _fld(
    String label,
    TextEditingController ctrl, {
    String? hint,
    bool number = false,
    bool digits = false,
    int? maxLen,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(label),
          const SizedBox(height: 6),
          TextField(
            controller: ctrl,
            keyboardType: keyboardType ??
                (number
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : (digits ? TextInputType.number : null)),
            inputFormatters: [
              if (digits) FilteringTextInputFormatter.digitsOnly,
              if (maxLen != null) LengthLimitingTextInputFormatter(maxLen),
            ],
            decoration: InputDecoration(hintText: hint),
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

/// ─── Non-serialized card ───────────────────────────────────
class _NonSerializedCard extends ConsumerWidget {
  final StockProduct product;
  final List<BranchStockRow> branches;
  final bool canEdit;
  const _NonSerializedCard({
    required this.product,
    required this.branches,
    required this.canEdit,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.inventory_2_outlined, size: 16),
                const SizedBox(width: 6),
                const Text('Quantity by branch',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800)),
                const Spacer(),
                if (canEdit)
                  TextButton.icon(
                    onPressed: () async {
                      await showDialog<void>(
                        context: context,
                        builder: (_) => _AdjustDialog(
                            productId: product.id,
                            branchId:
                                branches.isNotEmpty ? branches.first.branchId : null),
                      );
                      ref.invalidate(productDetailProvider(product.id));
                      ref.invalidate(stockListProvider);
                    },
                    icon: const Icon(Icons.tune, size: 16),
                    label: const Text('Adjust'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (branches.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.inventory_2_outlined,
                          size: 36, color: palette.muted),
                      const SizedBox(height: 8),
                      Text('No stock recorded yet.',
                          style: TextStyle(
                              fontSize: 12.5, color: palette.muted)),
                      if (canEdit) ...[
                        const SizedBox(height: 6),
                        Text('Use "Adjust" to add stock.',
                            style: TextStyle(
                                fontSize: 11.5, color: palette.muted)),
                      ],
                    ],
                  ),
                ),
              )
            else
              for (int i = 0; i < branches.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color:
                              VybixColors.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(Icons.account_tree_outlined,
                            size: 18, color: VybixColors.primary),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(branches[i].branchName,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800)),
                            Text(branches[i].branchCode,
                                style: TextStyle(
                                    fontSize: 11,
                                    color: palette.muted,
                                    fontFamily: 'monospace')),
                          ],
                        ),
                      ),
                      Text('${branches[i].quantity}',
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                if (i < branches.length - 1)
                  Divider(color: palette.border, height: 1),
              ],
          ],
        ),
      ),
    );
  }
}

class _AdjustDialog extends ConsumerStatefulWidget {
  final String productId;
  final String? branchId;
  const _AdjustDialog({required this.productId, this.branchId});
  @override
  ConsumerState<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends ConsumerState<_AdjustDialog> {
  final _delta = TextEditingController();
  final _reason = TextEditingController();
  bool _add = true;
  bool _loading = false;

  @override
  void dispose() {
    _delta.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final v = int.tryParse(_delta.text.trim());
    if (v == null || v <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid quantity')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(stockApiProvider).adjustStock(
            widget.productId,
            delta: _add ? v : -v,
            reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
            branchId: widget.branchId,
          );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Stock ${_add ? "+" : "-"}$v')),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed';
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
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.tune, size: 20),
                  const SizedBox(width: 8),
                  const Text('Adjust stock',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                      value: true,
                      label: Text('Add'),
                      icon: Icon(Icons.add, size: 14)),
                  ButtonSegment(
                      value: false,
                      label: Text('Remove'),
                      icon: Icon(Icons.remove, size: 14)),
                ],
                selected: {_add},
                onSelectionChanged: (s) => setState(() => _add = s.first),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _delta,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Quantity',
                  hintText: 'e.g. 10',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _reason,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                  hintText: 'New stock from supplier / damaged / etc.',
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 46,
                child: FilledButton.icon(
                  onPressed: _loading ? null : _submit,
                  icon: _loading
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : Icon(_add ? Icons.add : Icons.remove),
                  label: Text(_add ? 'Add stock' : 'Remove stock'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
