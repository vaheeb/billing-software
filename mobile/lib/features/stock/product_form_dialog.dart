import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import 'stock_api.dart';

class ProductFormDialog extends ConsumerStatefulWidget {
  final StockProduct? existing;
  const ProductFormDialog({super.key, this.existing});
  @override
  ConsumerState<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<ProductFormDialog> {
  final _form = GlobalKey<FormState>();
  late final _sku = TextEditingController(text: widget.existing?.sku);
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _brand = TextEditingController(text: widget.existing?.brand);
  late final _model = TextEditingController(text: widget.existing?.model);
  late final _barcode =
      TextEditingController(text: widget.existing?.barcode);
  late final _hsn = TextEditingController(text: widget.existing?.hsnCode);
  late final _unitPrice = TextEditingController(
      text: widget.existing?.unitPrice.toStringAsFixed(0));
  late final _wholesale = TextEditingController(
      text: widget.existing?.wholesalePrice?.toStringAsFixed(0) ?? '');
  late final _cost = TextEditingController(
      text: widget.existing?.costPrice?.toStringAsFixed(0) ?? '');
  late final _tax = TextEditingController(
      text: widget.existing?.taxRatePct.toStringAsFixed(0) ?? '18');
  late final _warranty = TextEditingController(
      text: widget.existing?.warrantyMonths?.toString() ?? '');
  late String _category = widget.existing?.category ?? 'PHONE';
  late bool _serialized = widget.existing?.isSerialized ?? true;
  late bool _active = widget.existing?.active ?? true;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [
      _sku, _name, _brand, _model, _barcode, _hsn,
      _unitPrice, _wholesale, _cost, _tax, _warranty,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final body = <String, dynamic>{
      'sku': _sku.text.trim(),
      'name': _name.text.trim(),
      if (_brand.text.trim().isNotEmpty) 'brand': _brand.text.trim(),
      if (_model.text.trim().isNotEmpty) 'model': _model.text.trim(),
      'category': _category,
      if (_hsn.text.trim().isNotEmpty) 'hsnCode': _hsn.text.trim(),
      'taxRatePct': double.tryParse(_tax.text) ?? 18,
      'unitPrice': double.tryParse(_unitPrice.text) ?? 0,
      if (_wholesale.text.trim().isNotEmpty)
        'wholesalePrice': double.tryParse(_wholesale.text),
      if (_cost.text.trim().isNotEmpty)
        'costPrice': double.tryParse(_cost.text),
      if (_barcode.text.trim().isNotEmpty) 'barcode': _barcode.text.trim(),
      'isSerialized': _serialized,
      'warrantyMonths': _warranty.text.trim().isEmpty
          ? null
          : int.tryParse(_warranty.text.trim()),
      'active': _active,
    };
    try {
      StockProduct? created;
      if (widget.existing == null) {
        created = await ref.read(stockApiProvider).create(body);
      } else {
        await ref.read(stockApiProvider).update(widget.existing!.id, body);
      }
      if (!mounted) return;
      // Pop the form, returning the new product (if any) so the parent
      // Stock screen can launch the barcode save → print flow against
      // its still-alive context.
      Navigator.pop(context, created);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(widget.existing == null
                ? 'Product added'
                : 'Product updated')),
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
    final isEdit = widget.existing != null;
    final canChangeSerialized = !isEdit;
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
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
                      const Icon(Icons.inventory_2, size: 20),
                      const SizedBox(width: 8),
                      Text(isEdit ? 'Edit product' : 'Add product',
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _label('Category'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final c in const [
                        ('PHONE', 'Phone', Icons.smartphone),
                        ('COMPUTER', 'Computer', Icons.laptop_mac),
                        ('ACCESSORY', 'Accessory', Icons.cable),
                        ('SIM', 'SIM', Icons.sim_card),
                        ('REPAIR_SERVICE', 'Repair', Icons.build),
                        ('OTHER', 'Other', Icons.inventory_2),
                      ])
                        ChoiceChip(
                          avatar: Icon(c.$3,
                              size: 14,
                              color: _category == c.$1
                                  ? VybixColors.primary
                                  : null),
                          label: Text(c.$2),
                          selected: _category == c.$1,
                          onSelected: (_) {
                            setState(() {
                              _category = c.$1;
                              // Phones/computers default to serialized
                              if (canChangeSerialized) {
                                _serialized = c.$1 == 'PHONE' || c.$1 == 'COMPUTER';
                              }
                            });
                          },
                          selectedColor:
                              VybixColors.primary.withValues(alpha: 0.15),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _row([
                    _fld('Product name *', _name, required: true),
                    _fld('SKU *', _sku, required: true, hint: 'e.g. IPH15-128'),
                  ]),
                  _row([
                    _fld('Brand', _brand, hint: 'Apple / Samsung'),
                    _fld('Model', _model, hint: 'iPhone 15'),
                  ]),
                  _row([
                    _fld('Barcode', _barcode),
                    _fld('HSN code', _hsn,
                        keyboardType: TextInputType.number),
                  ]),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.palette.surface2,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: context.palette.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Pricing'),
                        const SizedBox(height: 8),
                        _row([
                          _fld('Retail price (₹) *', _unitPrice,
                              required: true, number: true),
                          _fld('Wholesale price (₹)', _wholesale,
                              number: true,
                              hint: 'Visible to partner shops'),
                          _fld('Cost price (₹)', _cost, number: true,
                              hint: 'Internal only'),
                        ]),
                        _row([
                          _fld('GST %', _tax, number: true, hint: '18'),
                          _fld('Warranty (months)', _warranty,
                              number: true,
                              hint: 'e.g. 12 for 1 year, blank for none'),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _serialized,
                    onChanged: canChangeSerialized
                        ? (v) => setState(() => _serialized = v)
                        : null,
                    title: const Text('Serialized (IMEI / serial)',
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      _serialized
                          ? 'Each unit is tracked by IMEI or serial number.'
                          : 'Tracked as quantity per branch.',
                      style: TextStyle(
                          fontSize: 11.5, color: context.palette.muted),
                    ),
                  ),
                  if (!canChangeSerialized)
                    Padding(
                      padding: const EdgeInsets.only(top: 2, bottom: 8),
                      child: Text(
                        'Serialization cannot be changed after units are added.',
                        style: TextStyle(
                            fontSize: 11, color: context.palette.muted),
                      ),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _active,
                    onChanged: (v) => setState(() => _active = v),
                    title: const Text('Active',
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      _active
                          ? 'Shown in New Bill and Partners.'
                          : 'Hidden from billing. Stock preserved.',
                      style: TextStyle(
                          fontSize: 11.5, color: context.palette.muted),
                    ),
                  ),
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
                      label: Text(_loading
                          ? 'Saving…'
                          : (isEdit ? 'Save changes' : 'Add product')),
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

  Widget _label(String t) => Text(t,
      style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: context.palette.muted));

  Widget _fld(
    String label,
    TextEditingController ctrl, {
    bool required = false,
    bool number = false,
    String? hint,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(label),
          const SizedBox(height: 6),
          TextFormField(
            controller: ctrl,
            keyboardType: keyboardType ??
                (number
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : null),
            validator: required
                ? (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null
                : null,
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
