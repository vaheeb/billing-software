import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../invoices/invoices_api.dart';
import '../print/print_models.dart';
import '../print/print_preview_screen.dart';
import '../shop_settings/shop_settings_api.dart';
import 'bill_actions.dart';
import 'billing_api.dart';

/// "1 year warranty" / "6 months warranty" — used in cart line chips.
String _warrantyLabel(int months) {
  if (months <= 0) return '';
  if (months % 12 == 0) {
    final y = months ~/ 12;
    return y == 1 ? '1 yr warranty' : '$y yr warranty';
  }
  return months == 1 ? '1 mo warranty' : '$months mo warranty';
}

/// In-memory state for a single line in the cart.
class CartLine {
  final BillProduct product;
  PhoneUnit? phoneUnit; // selected serialized unit
  double quantity; // 1 for serialized
  double unitPrice; // editable
  double discount; // editable

  CartLine({
    required this.product,
    required this.quantity,
    required this.unitPrice,
    this.discount = 0,
    this.phoneUnit,
  });

  double get net => (quantity * unitPrice) - discount;
  double get tax => (net * product.taxRatePct) / 100;
  double get lineTotal => net + tax;

  /// Tax respecting the shop's master GST switch.
  double effectiveTax(bool gstEnabled) => gstEnabled ? tax : 0;
  double effectiveLineTotal(bool gstEnabled) =>
      net + effectiveTax(gstEnabled);
}

class NewBillScreen extends ConsumerStatefulWidget {
  const NewBillScreen({super.key});

  @override
  ConsumerState<NewBillScreen> createState() => _NewBillScreenState();
}

class _NewBillScreenState extends ConsumerState<NewBillScreen> {
  String _priceTier = 'RETAIL';
  BillCustomer? _customer;
  String? _walkInName;
  String? _walkInPhone;
  final List<CartLine> _cart = [];
  double _billDiscount = 0;
  double _roundOff = 0;
  String _paymentMode = 'CASH';
  final _amountPaid = TextEditingController();
  final _notes = TextEditingController();
  final _paymentRef = TextEditingController();
  bool _saving = false;

  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  List<BillProduct> _searchResults = [];
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
    _loadInitialProducts();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.removeListener(_onSearchChanged);
    _searchCtrl.dispose();
    _amountPaid.dispose();
    _notes.dispose();
    _paymentRef.dispose();
    super.dispose();
  }

  Future<void> _loadInitialProducts() async {
    setState(() => _searching = true);
    try {
      final items = await ref.read(billingApiProvider).products();
      if (mounted) setState(() => _searchResults = items);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _onSearchChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 260), () async {
      final q = _searchCtrl.text.trim();
      setState(() => _searching = true);
      try {
        final items =
            await ref.read(billingApiProvider).products(q: q.isEmpty ? null : q);
        if (mounted) setState(() => _searchResults = items);
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  /// Reads the shop's master GST switch from `myShopProvider`. If the
  /// provider hasn't loaded yet we assume ON — that matches the server
  /// default and avoids briefly hiding tax rows during bootstrap.
  bool get _gstEnabled {
    final async = ref.read(myShopProvider);
    final shop = async.whenOrNull(data: (b) => b.shop);
    return shop?.gstEnabled ?? true;
  }

  double get subtotal => _cart.fold(0.0, (a, l) => a + l.net);
  double get totalTax =>
      _gstEnabled ? _cart.fold(0.0, (a, l) => a + l.tax) : 0;
  double get cgst => totalTax / 2;
  double get sgst => totalTax - cgst;
  double get total =>
      subtotal + totalTax - _billDiscount + _roundOff;

  Future<void> _addProduct(BillProduct p) async {
    if (p.isSerialized) {
      final unit = await _pickPhoneUnit(p);
      if (unit == null) return;
      if (!mounted) return;
      // Prevent duplicate unit
      if (_cart.any((l) => l.phoneUnit?.id == unit.id)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That unit is already in the cart')),
        );
        return;
      }
      setState(() {
        _cart.add(CartLine(
          product: p,
          quantity: 1,
          unitPrice: p.priceFor(_priceTier),
          phoneUnit: unit,
        ));
      });
    } else {
      final existing = _cart.indexWhere(
          (l) => l.product.id == p.id && l.phoneUnit == null);
      setState(() {
        if (existing != -1) {
          _cart[existing].quantity += 1;
        } else {
          _cart.add(CartLine(
            product: p,
            quantity: 1,
            unitPrice: p.priceFor(_priceTier),
          ));
        }
      });
    }
  }

  Future<PhoneUnit?> _pickPhoneUnit(BillProduct p) async {
    try {
      final units = await ref.read(billingApiProvider).units(p.id);
      if (units.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No units in stock')),
          );
        }
        return null;
      }
      if (!mounted) return null;
      return await showDialog<PhoneUnit>(
        context: context,
        builder: (_) => _UnitPickerDialog(product: p, units: units),
      );
    } catch (e) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
      return null;
    }
  }

  void _changeTier(String v) {
    setState(() {
      _priceTier = v;
      // Update prices on cart lines that haven't been manually overridden
      for (final l in _cart) {
        l.unitPrice = l.product.priceFor(v);
      }
    });
  }

  /// Saves the bill. If [thenPrint] is true, opens the print preview
  /// (pre-filled with the shop's saved size + template) immediately
  /// after, instead of the success dialog.
  Future<void> _save({bool thenPrint = false}) async {
    if (_cart.isEmpty) return;
    setState(() => _saving = true);
    try {
      final amountPaidVal =
          double.tryParse(_amountPaid.text) ?? total;
      final res = await ref.read(billingApiProvider).createInvoice({
        'customerId': _customer?.id,
        'customerNameCache': _customer == null ? _walkInName : null,
        'customerPhoneCache': _customer == null ? _walkInPhone : null,
        'priceTier': _priceTier,
        'lines': [
          for (final l in _cart)
            {
              'productId': l.product.id,
              if (l.phoneUnit != null) 'phoneItemId': l.phoneUnit!.id,
              'quantity': l.quantity,
              'unitPrice': l.unitPrice,
              'discount': l.discount,
              // Server enforces this too, but send the right rate up so
              // the request audit log matches what the user saw on screen.
              'taxRatePct': _gstEnabled ? l.product.taxRatePct : 0,
              // Snapshot warranty: server falls back to product's default
              // when null, so we can just send the product's value.
              if (l.product.warrantyMonths != null)
                'warrantyMonths': l.product.warrantyMonths,
            },
        ],
        'discount': _billDiscount,
        'roundOff': _roundOff,
        'paymentMode': _paymentMode,
        'amountPaid': amountPaidVal,
        if (_paymentRef.text.trim().isNotEmpty)
          'paymentReference': _paymentRef.text.trim(),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      });
      if (!mounted) return;
      if (thenPrint) {
        await _openPrintForInvoice(res.id);
      } else {
        await _showSuccess(res);
      }
      _resetAll();
      _loadInitialProducts();
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed to save bill';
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

  /// Fetches the just-saved invoice + shop info, then pushes the print
  /// preview pre-filled with the shop's saved size + template.
  Future<void> _openPrintForInvoice(String invoiceId) async {
    try {
      final shopBundle = await ref.read(myShopProvider.future);
      final shop = shopBundle.shop;
      final raw = await ref.read(invoicesApiProvider).getRaw(invoiceId);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PrintPreviewScreen(
          data: InvoicePrintData.fromApi(
            shopJson: shop.toJson(),
            invoiceJson: raw,
          ),
          initialSize: PrintSize.fromWire(shop.printSize),
          initialTemplate: PrintTemplate.fromWire(shop.printTemplate),
          title: 'Print invoice',
        ),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved, but could not open print: $e')),
      );
    }
  }

  Future<void> _showSuccess(InvoiceCreated inv) async {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.check_circle,
                  color: Color(0xFF22C55E)),
            ),
            const SizedBox(width: 10),
            const Text('Bill saved'),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('Invoice',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(width: 6),
                  SelectableText(
                    inv.invoiceNo,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('Total: ',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  Text(fmt.format(inv.total),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Status: ${inv.status}',
                style: TextStyle(
                  color: inv.status == 'PAID'
                      ? const Color(0xFF22C55E)
                      : const Color(0xFFF59E0B),
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          // ── Quick actions row: Save PDF · Share · Print
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Save PDF to disk',
                icon: const Icon(Icons.picture_as_pdf_outlined),
                color: const Color(0xFFEF4444),
                onPressed: () =>
                    ref.read(billActionsProvider).savePdf(context, inv.id),
              ),
              IconButton(
                tooltip: 'Send on WhatsApp',
                icon: const Icon(Icons.chat_bubble_outline),
                color: const Color(0xFF22C55E),
                onPressed: () => ref
                    .read(billActionsProvider)
                    .shareToWhatsApp(context, inv.id),
              ),
              IconButton(
                tooltip: 'Share to other apps…',
                icon: const Icon(Icons.ios_share),
                color: VybixColors.primary,
                onPressed: () =>
                    ref.read(billActionsProvider).share(context, inv.id),
              ),
              IconButton(
                tooltip: 'Print invoice',
                icon: const Icon(Icons.print_outlined),
                color: const Color(0xFF06B6D4),
                onPressed: () async {
                  Navigator.pop(context);
                  await _openPrintForInvoice(inv.id);
                },
              ),
            ],
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.add_circle_outline, size: 18),
            label: const Text('New bill'),
          ),
        ],
      ),
    );
  }

  void _resetAll() {
    setState(() {
      _cart.clear();
      _customer = null;
      _walkInName = null;
      _walkInPhone = null;
      _billDiscount = 0;
      _roundOff = 0;
      _amountPaid.clear();
      _notes.clear();
      _paymentRef.clear();
      _paymentMode = 'CASH';
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isWide = MediaQuery.of(context).size.width >= 1100;

    final left = _LeftPane(
      searchCtrl: _searchCtrl,
      searching: _searching,
      results: _searchResults,
      onPick: _addProduct,
      priceTier: _priceTier,
    );
    final right = _RightPane(
      cart: _cart,
      gstEnabled: _gstEnabled,
      priceTier: _priceTier,
      onPriceTierChange: _changeTier,
      customer: _customer,
      walkInName: _walkInName,
      walkInPhone: _walkInPhone,
      onChangeCustomer: (c) => setState(() {
        _customer = c;
        _walkInName = null;
        _walkInPhone = null;
      }),
      onChangeWalkIn: (name, phone) => setState(() {
        _customer = null;
        _walkInName = name;
        _walkInPhone = phone;
      }),
      onClearCustomer: () => setState(() {
        _customer = null;
        _walkInName = null;
        _walkInPhone = null;
      }),
      billDiscount: _billDiscount,
      onDiscountChange: (v) => setState(() => _billDiscount = v),
      roundOff: _roundOff,
      onRoundOffChange: (v) => setState(() => _roundOff = v),
      subtotal: subtotal,
      cgst: cgst,
      sgst: sgst,
      total: total,
      paymentMode: _paymentMode,
      onPaymentMode: (v) => setState(() => _paymentMode = v),
      amountPaid: _amountPaid,
      paymentRef: _paymentRef,
      notes: _notes,
      saving: _saving,
      onSave: _cart.isEmpty ? null : () => _save(thenPrint: false),
      onSavePrint: _cart.isEmpty ? null : () => _save(thenPrint: true),
      onLineChanged: () => setState(() {}),
      onLineRemove: (i) => setState(() => _cart.removeAt(i)),
    );

    return Container(
      color: palette.bg,
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 4, child: left),
                VerticalDivider(width: 1, color: palette.border),
                Expanded(flex: 6, child: right),
              ],
            )
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                SizedBox(height: 600, child: left),
                Divider(height: 1, color: palette.border),
                right,
              ],
            ),
    );
  }
}

/// ─── Category → accent colour + icon map ────────────────────
class _CategoryMeta {
  final IconData icon;
  final Color accent;
  final String label;
  const _CategoryMeta(this.icon, this.accent, this.label);
}

const _kCategoryMeta = <String, _CategoryMeta>{
  'PHONE':
      _CategoryMeta(Icons.smartphone, Color(0xFF06B6D4), 'Phones'),
  'COMPUTER':
      _CategoryMeta(Icons.laptop_mac, Color(0xFF8B5CF6), 'Computers'),
  'ACCESSORY':
      _CategoryMeta(Icons.cable, Color(0xFFF59E0B), 'Accessories'),
  'SIM': _CategoryMeta(Icons.sim_card, Color(0xFF10B981), 'SIM'),
  'REPAIR_SERVICE':
      _CategoryMeta(Icons.build, Color(0xFF0EA5E9), 'Repair'),
  'OTHER':
      _CategoryMeta(Icons.inventory_2, Color(0xFF64748B), 'Other'),
};

_CategoryMeta _metaOf(String c) => _kCategoryMeta[c] ?? _kCategoryMeta['OTHER']!;

/// ─── Left: title + search + category chips + product cards ──
class _LeftPane extends StatefulWidget {
  final TextEditingController searchCtrl;
  final bool searching;
  final List<BillProduct> results;
  final Future<void> Function(BillProduct) onPick;
  final String priceTier;
  const _LeftPane({
    required this.searchCtrl,
    required this.searching,
    required this.results,
    required this.onPick,
    required this.priceTier,
  });

  @override
  State<_LeftPane> createState() => _LeftPaneState();
}

class _LeftPaneState extends State<_LeftPane> {
  String _category = 'ALL';

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final filtered = _category == 'ALL'
        ? widget.results
        : widget.results.where((p) => p.category == _category).toList();

    // Category tallies for the chip badges.
    final countByCat = <String, int>{'ALL': widget.results.length};
    for (final p in widget.results) {
      countByCat[p.category] = (countByCat[p.category] ?? 0) + 1;
    }
    final availableCategories =
        countByCat.keys.where((k) => k != 'ALL').toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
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
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF6366F1),
                          Color(0xFF8B5CF6),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: VybixColors.primary.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.receipt_long,
                        color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('New Bill',
                            style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3)),
                        SizedBox(height: 1),
                        Text(
                            'Scan or search a product — tap to add it to the cart.',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.3,
                            )),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: widget.searchCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Scan / search by name, brand, IMEI, barcode…',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: widget.searching
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : widget.searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                widget.searchCtrl.clear();
                                setState(() {});
                              },
                            )
                          : null,
                ),
              ),
              const SizedBox(height: 12),
              // Category chips — color per category like the sidebar.
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _catChip('ALL', 'All', VybixColors.primary,
                        countByCat['ALL'] ?? 0),
                    const SizedBox(width: 6),
                    for (final c in availableCategories) ...[
                      _catChip(c, _metaOf(c).label, _metaOf(c).accent,
                          countByCat[c] ?? 0),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          height: 1,
          color: palette.border,
          margin: const EdgeInsets.symmetric(horizontal: 20),
        ),
        Expanded(
          child: filtered.isEmpty
              ? _EmptyResults(
                  hasSearch: widget.searchCtrl.text.isNotEmpty,
                  searchTerm: widget.searchCtrl.text,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final p = filtered[i];
                    final price = p.priceFor(widget.priceTier);
                    final retailLabel = widget.priceTier == 'WHOLESALE' &&
                            p.wholesalePrice != null &&
                            p.wholesalePrice != p.unitPrice
                        ? 'retail ${fmt.format(p.unitPrice)}'
                        : null;
                    return _ProductTile(
                      product: p,
                      price: price,
                      retailLabel: retailLabel,
                      onPick: () => widget.onPick(p),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _catChip(String key, String label, Color color, int count) {
    final active = _category == key;
    final palette = context.palette;
    return Material(
      color: active ? color.withValues(alpha: 0.15) : Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => _category = key),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: active ? color : palette.border,
              width: active ? 1.3 : 0.8,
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
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: active
                      ? color.withValues(alpha: 0.2)
                      : palette.muted.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('$count',
                    style: TextStyle(
                      fontSize: 10,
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

/// Colored product row — the core "tap to add" surface.
class _ProductTile extends StatefulWidget {
  final BillProduct product;
  final double price;
  final String? retailLabel;
  final VoidCallback onPick;
  const _ProductTile({
    required this.product,
    required this.price,
    required this.retailLabel,
    required this.onPick,
  });

  @override
  State<_ProductTile> createState() => _ProductTileState();
}

class _ProductTileState extends State<_ProductTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final p = widget.product;
    final meta = _metaOf(p.category);
    final disabled = p.inStock <= 0;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          color: palette.surface,
          border: Border.all(
            color: disabled
                ? palette.border
                : (_hover ? meta.accent : palette.border),
            width: _hover && !disabled ? 1.4 : 0.7,
          ),
          boxShadow: _hover && !disabled
              ? [
                  BoxShadow(
                    color: meta.accent.withValues(alpha: 0.18),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            onTap: disabled ? null : widget.onPick,
            borderRadius: BorderRadius.circular(13),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
              child: Row(
                children: [
                  // Colored gradient icon square
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: disabled
                          ? null
                          : LinearGradient(
                              colors: [
                                meta.accent,
                                Color.lerp(meta.accent, Colors.white, 0.22)!,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                      color: disabled
                          ? meta.accent.withValues(alpha: 0.10)
                          : null,
                      boxShadow: disabled
                          ? null
                          : [
                              BoxShadow(
                                color: meta.accent.withValues(alpha: 0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                    ),
                    child: Icon(meta.icon,
                        size: 20,
                        color: disabled ? meta.accent : Colors.white),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(p.name,
                            style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: disabled ? palette.muted : null),
                            overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text(
                          [p.brand, p.model, p.sku]
                              .where((e) => e != null && e.isNotEmpty)
                              .join(' · '),
                          style: TextStyle(
                              fontSize: 11,
                              color: palette.muted,
                              fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (p.warrantyMonths != null &&
                            p.warrantyMonths! > 0) ...[
                          const SizedBox(height: 4),
                          _WarrantyChip(months: p.warrantyMonths!),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(fmt.format(widget.price),
                          style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: disabled ? palette.muted : null)),
                      if (widget.retailLabel != null)
                        Text(widget.retailLabel!,
                            style: TextStyle(
                                fontSize: 10, color: palette.muted)),
                      const SizedBox(height: 4),
                      _StockPill(inStock: p.inStock),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StockPill extends StatelessWidget {
  final int inStock;
  const _StockPill({required this.inStock});
  @override
  Widget build(BuildContext context) {
    final ok = inStock > 0;
    final low = inStock > 0 && inStock <= 3;
    final (label, color) = ok
        ? (low
            ? ('$inStock left', const Color(0xFFF59E0B))
            : ('$inStock in stock', const Color(0xFF22C55E)))
        : ('Out of stock', const Color(0xFFEF4444));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: color,
            letterSpacing: 0.3,
          )),
    );
  }
}

class _WarrantyChip extends StatelessWidget {
  final int months;
  const _WarrantyChip({required this.months});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF22C55E).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.verified_outlined,
              size: 10, color: Color(0xFF16A34A)),
          const SizedBox(width: 3),
          Text(_warrantyLabel(months),
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Color(0xFF16A34A),
              )),
        ],
      ),
    );
  }
}

class _EmptyResults extends StatelessWidget {
  final bool hasSearch;
  final String searchTerm;
  const _EmptyResults({required this.hasSearch, required this.searchTerm});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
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
              child: const Icon(Icons.inventory_2_outlined,
                  size: 32, color: VybixColors.primary),
            ),
            const SizedBox(height: 12),
            Text(
              hasSearch
                  ? 'Nothing matches "$searchTerm"'
                  : 'No products in this category',
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 3),
            Text(
              hasSearch
                  ? 'Try a shorter search or pick a different category.'
                  : 'Switch category or add products from the Stock screen.',
              style: TextStyle(fontSize: 12, color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// ─── Unit picker dialog ─────────────────────────────────────
class _UnitPickerDialog extends StatelessWidget {
  final BillProduct product;
  final List<PhoneUnit> units;
  const _UnitPickerDialog(
      {required this.product, required this.units});
  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.smartphone, size: 20),
                  const SizedBox(width: 8),
                  const Text('Pick a unit',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Text(product.name,
                  style: TextStyle(
                      fontSize: 12, color: context.palette.muted)),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: units.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final u = units[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.pop(context, u),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: context.palette.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.qr_code_2, size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(u.identifier,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        fontFamily: 'monospace',
                                      ),
                                      overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      if (u.storageGb != null)
                                        '${u.storageGb}GB',
                                      if (u.color != null) u.color!,
                                      if (u.condition != 'NEW')
                                        u.condition,
                                    ].join(' · '),
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: context.palette.muted),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right, size: 18),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ─── Right: customer + cart + totals + payment ────────────
class _RightPane extends StatelessWidget {
  final List<CartLine> cart;
  final bool gstEnabled;
  final String priceTier;
  final ValueChanged<String> onPriceTierChange;
  final BillCustomer? customer;
  final String? walkInName;
  final String? walkInPhone;
  final ValueChanged<BillCustomer> onChangeCustomer;
  final void Function(String name, String phone) onChangeWalkIn;
  final VoidCallback onClearCustomer;
  final double billDiscount;
  final ValueChanged<double> onDiscountChange;
  final double roundOff;
  final ValueChanged<double> onRoundOffChange;
  final double subtotal;
  final double cgst;
  final double sgst;
  final double total;
  final String paymentMode;
  final ValueChanged<String> onPaymentMode;
  final TextEditingController amountPaid;
  final TextEditingController paymentRef;
  final TextEditingController notes;
  final bool saving;
  final VoidCallback? onSave;
  final VoidCallback? onSavePrint;
  final VoidCallback onLineChanged;
  final void Function(int index) onLineRemove;

  const _RightPane({
    required this.cart,
    required this.gstEnabled,
    required this.priceTier,
    required this.onPriceTierChange,
    required this.customer,
    required this.walkInName,
    required this.walkInPhone,
    required this.onChangeCustomer,
    required this.onChangeWalkIn,
    required this.onClearCustomer,
    required this.billDiscount,
    required this.onDiscountChange,
    required this.roundOff,
    required this.onRoundOffChange,
    required this.subtotal,
    required this.cgst,
    required this.sgst,
    required this.total,
    required this.paymentMode,
    required this.onPaymentMode,
    required this.amountPaid,
    required this.paymentRef,
    required this.notes,
    required this.saving,
    required this.onSave,
    required this.onSavePrint,
    required this.onLineChanged,
    required this.onLineRemove,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final palette = context.palette;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            children: [
              _CustomerCard(
                customer: customer,
                walkInName: walkInName,
                walkInPhone: walkInPhone,
                onPickExisting: onChangeCustomer,
                onWalkIn: onChangeWalkIn,
                onClear: onClearCustomer,
              ),
              const SizedBox(height: 12),
              _PriceTierSwitch(
                value: priceTier,
                onChanged: onPriceTierChange,
              ),
              const SizedBox(height: 14),
              // ── Cart with gradient header ──
              _CartCard(
                cart: cart,
                gstEnabled: gstEnabled,
                subtotal: subtotal,
                onLineChanged: onLineChanged,
                onLineRemove: onLineRemove,
              ),
              const SizedBox(height: 12),
              // ── Totals card with gradient TOTAL banner ──
              _TotalsCard(
                subtotal: subtotal,
                cgst: cgst,
                sgst: sgst,
                total: total,
                billDiscount: billDiscount,
                onDiscountChange: onDiscountChange,
                roundOff: roundOff,
                onRoundOffChange: onRoundOffChange,
              ),
              const SizedBox(height: 12),
              _PaymentCard(
                paymentMode: paymentMode,
                onPaymentMode: onPaymentMode,
                amountPaid: amountPaid,
                paymentRef: paymentRef,
                notes: notes,
                total: total,
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        // ── Sticky bottom action bar ──
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border(
              top: BorderSide(color: palette.border, width: 0.6),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
          child: Row(
            children: [
              // "You owe" summary if customer pays less than total
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      cart.isEmpty
                          ? 'Add items to enable billing'
                          : '${cart.length} item${cart.length == 1 ? "" : "s"} · ${_totalQty(cart).toStringAsFixed(0)} qty',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 0.4,
                        fontWeight: FontWeight.w700,
                        color: palette.muted,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      fmt.format(total),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: cart.isEmpty
                            ? palette.muted
                            : VybixColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: saving ? null : onSave,
                  icon: saving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: VybixColors.primary),
                        )
                      : const Icon(Icons.check_circle_outline, size: 18),
                  label: Text(saving ? 'Saving…' : 'Save',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: saving ? null : onSavePrint,
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.print_outlined, size: 18),
                  label: Text(saving ? 'Saving…' : 'Save & Print',
                      style: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  double _totalQty(List<CartLine> cart) =>
      cart.fold(0, (a, l) => a + l.quantity);
}

/// ─── Cart card with gradient header + inline cart rows ──────
class _CartCard extends StatelessWidget {
  final List<CartLine> cart;
  final bool gstEnabled;
  final double subtotal;
  final VoidCallback onLineChanged;
  final void Function(int index) onLineRemove;
  const _CartCard({
    required this.cart,
    required this.gstEnabled,
    required this.subtotal,
    required this.onLineChanged,
    required this.onLineRemove,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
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
            // Gradient header
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.shopping_cart,
                        color: Colors.white, size: 16),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        'Cart · ${cart.length} item${cart.length == 1 ? "" : "s"}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w800)),
                  ),
                  Text(fmt.format(subtotal),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            if (cart.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_shopping_cart,
                          size: 28, color: palette.muted),
                      const SizedBox(height: 8),
                      Text('Cart is empty',
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: palette.muted)),
                      const SizedBox(height: 2),
                      Text('Tap a product on the left to add it.',
                          style: TextStyle(
                              fontSize: 11.5, color: palette.muted)),
                    ],
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  children: [
                    for (int i = 0; i < cart.length; i++) ...[
                      _CartLineRow(
                        line: cart[i],
                        gstEnabled: gstEnabled,
                        onChanged: onLineChanged,
                        onRemove: () => onLineRemove(i),
                      ),
                      if (i < cart.length - 1) const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// ─── Totals card with gradient TOTAL banner ─────────────────
class _TotalsCard extends StatelessWidget {
  final double subtotal;
  final double cgst;
  final double sgst;
  final double total;
  final double billDiscount;
  final ValueChanged<double> onDiscountChange;
  final double roundOff;
  final ValueChanged<double> onRoundOffChange;
  const _TotalsCard({
    required this.subtotal,
    required this.cgst,
    required this.sgst,
    required this.total,
    required this.billDiscount,
    required this.onDiscountChange,
    required this.roundOff,
    required this.onRoundOffChange,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                children: [
                  _kvRow('Subtotal', fmt.format(subtotal)),
                  if (cgst > 0) _kvRow('CGST', fmt.format(cgst)),
                  if (sgst > 0) _kvRow('SGST', fmt.format(sgst)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _InlineNumField(
                          label: 'Bill discount',
                          icon: Icons.local_offer_outlined,
                          color: const Color(0xFFEF4444),
                          value: billDiscount,
                          onChanged: onDiscountChange,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _InlineNumField(
                          label: 'Round off',
                          icon: Icons.toll,
                          color: const Color(0xFF06B6D4),
                          value: roundOff,
                          onChanged: onRoundOffChange,
                          signed: true,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Gradient TOTAL banner
            Container(
              padding:
                  const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF10B981), Color(0xFF06B6D4)],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
              child: Row(
                children: [
                  const Text('TOTAL',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                      )),
                  const Spacer(),
                  Text(fmt.format(total),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kvRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600)),
            Text(v,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700)),
          ],
        ),
      );
}

/// Small inline colored numeric field — used for Discount + Round off.
///
/// Owns its own controller so typing never causes the field to remount
/// and lose focus mid-keystroke. The external [value] is synced into the
/// controller only when it changes from a different parsed value (e.g.,
/// after the parent resets the cart), preventing the cursor from being
/// reset on every keystroke.
class _InlineNumField extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final double value;
  final ValueChanged<double> onChanged;
  final bool signed;
  const _InlineNumField({
    required this.label,
    required this.icon,
    required this.color,
    required this.value,
    required this.onChanged,
    this.signed = false,
  });

  @override
  State<_InlineNumField> createState() => _InlineNumFieldState();
}

class _InlineNumFieldState extends State<_InlineNumField> {
  late final TextEditingController _ctrl;

  String _format(double v) =>
      v == 0 ? '' : v.toStringAsFixed(widget.signed ? 2 : 0);

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _format(widget.value));
  }

  @override
  void didUpdateWidget(covariant _InlineNumField old) {
    super.didUpdateWidget(old);
    // Only sync the controller text when the parent value drifts away
    // from what the user has currently typed. Without this guard the
    // controller would be rewritten on every keystroke (cursor reset).
    final parsed = double.tryParse(_ctrl.text) ?? 0;
    if (parsed != widget.value) {
      final newText = _format(widget.value);
      if (_ctrl.text != newText) {
        _ctrl.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: newText.length),
        );
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
            color: widget.color.withValues(alpha: 0.22), width: 0.6),
      ),
      child: Row(
        children: [
          Icon(widget.icon, size: 14, color: widget.color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.label,
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 0.4,
                      fontWeight: FontWeight.w800,
                      color: palette.muted,
                    )),
                SizedBox(
                  height: 22,
                  child: TextField(
                    controller: _ctrl,
                    keyboardType: TextInputType.numberWithOptions(
                        decimal: true, signed: widget.signed),
                    onChanged: (v) =>
                        widget.onChanged(double.tryParse(v) ?? 0),
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800),
                    decoration: const InputDecoration(
                      prefixText: '₹ ',
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ─── Payment card (modernised) ──────────────────────────────
class _PaymentCard extends StatelessWidget {
  final String paymentMode;
  final ValueChanged<String> onPaymentMode;
  final TextEditingController amountPaid;
  final TextEditingController paymentRef;
  final TextEditingController notes;
  final double total;
  const _PaymentCard({
    required this.paymentMode,
    required this.onPaymentMode,
    required this.amountPaid,
    required this.paymentRef,
    required this.notes,
    required this.total,
  });

  static const _modes = <(String, String, IconData, Color)>[
    ('CASH', 'Cash', Icons.payments_outlined, Color(0xFF22C55E)),
    ('UPI', 'UPI', Icons.qr_code_2, Color(0xFF06B6D4)),
    ('CARD', 'Card', Icons.credit_card, Color(0xFF6366F1)),
    ('BANK_TRANSFER', 'Bank', Icons.account_balance, Color(0xFF8B5CF6)),
    ('CREDIT', 'Credit', Icons.schedule, Color(0xFFF59E0B)),
    ('MIXED', 'Mixed', Icons.shuffle, Color(0xFFEC4899)),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border, width: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.payments, size: 16),
              const SizedBox(width: 6),
              const Text('Payment',
                  style: TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in _modes)
                _PaymentModeChip(
                  wire: m.$1,
                  label: m.$2,
                  icon: m.$3,
                  color: m.$4,
                  active: paymentMode == m.$1,
                  onTap: () => onPaymentMode(m.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Amount paid',
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3)),
                    const SizedBox(height: 4),
                    TextField(
                      controller: amountPaid,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        prefixText: '₹ ',
                        hintText: total == 0 ? '0' : total.toStringAsFixed(0),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Reference',
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3)),
                    const SizedBox(height: 4),
                    TextField(
                      controller: paymentRef,
                      decoration: const InputDecoration(
                        hintText: 'UPI txn / card last 4',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('Notes',
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3)),
          const SizedBox(height: 4),
          TextField(
            controller: notes,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'Optional — appears on the printed bill.',
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentModeChip extends StatelessWidget {
  final String wire;
  final String label;
  final IconData icon;
  final Color color;
  final bool active;
  final VoidCallback onTap;
  const _PaymentModeChip({
    required this.wire,
    required this.label,
    required this.icon,
    required this.color,
    required this.active,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: active ? color.withValues(alpha: 0.15) : Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: active ? color : palette.border,
              width: active ? 1.3 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13,
                  color: active ? color : palette.muted),
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: active ? color : palette.muted,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

class _PriceTierSwitch extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _PriceTierSwitch({required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget seg(String wire, String label, IconData icon, Color color) {
      final active = value == wire;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onChanged(wire),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: active
                  ? LinearGradient(
                      colors: [
                        color,
                        Color.lerp(color, Colors.white, 0.22)!,
                      ],
                    )
                  : null,
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon,
                    size: 14,
                    color: active ? Colors.white : palette.muted),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: active ? Colors.white : palette.muted,
                    )),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: palette.border, width: 0.6),
      ),
      child: Row(
        children: [
          seg('RETAIL', 'Retail', Icons.storefront,
              const Color(0xFF6366F1)),
          const SizedBox(width: 4),
          seg('WHOLESALE', 'Wholesale', Icons.handshake,
              const Color(0xFF06B6D4)),
        ],
      ),
    );
  }
}

class _CartLineRow extends StatelessWidget {
  final CartLine line;
  final bool gstEnabled;
  final VoidCallback onChanged;
  final VoidCallback onRemove;
  const _CartLineRow({
    required this.line,
    required this.gstEnabled,
    required this.onChanged,
    required this.onRemove,
  });
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final palette = context.palette;
    final meta = _metaOf(line.product.category);
    return Container(
      decoration: BoxDecoration(
        color: meta.accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
            color: meta.accent.withValues(alpha: 0.35), width: 0.8),
      ),
      // IntrinsicHeight is required so the colored accent bar on the left
      // can stretch to match the column's height. Without it, Row+stretch
      // collapses to zero cross-axis size in some layouts, causing the
      // entire cart line to render with no visible content (only the
      // gradient header shows up above an empty rectangle).
      child: IntrinsicHeight(
        child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Colored accent bar on the left
          Container(
            width: 3,
            decoration: BoxDecoration(
              color: meta.accent,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(11),
                bottomLeft: Radius.circular(11),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title row
                  Row(
                    children: [
                      Icon(meta.icon, size: 13, color: meta.accent),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(line.product.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800)),
                      ),
                      Text(fmt.format(line.effectiveLineTotal(gstEnabled)),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: meta.accent)),
                      const SizedBox(width: 2),
                      InkWell(
                        onTap: onRemove,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.close,
                              size: 16, color: palette.muted),
                        ),
                      ),
                    ],
                  ),
                  // Metadata row (IMEI / color / warranty / tax)
                  if (line.phoneUnit != null ||
                      (line.product.warrantyMonths ?? 0) > 0) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (line.phoneUnit != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: palette.muted.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.qr_code_2,
                                    size: 10, color: palette.muted),
                                const SizedBox(width: 3),
                                Text(line.phoneUnit!.identifier,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: 'monospace',
                                      color: palette.muted,
                                    )),
                                if (line.phoneUnit!.color != null) ...[
                                  const SizedBox(width: 4),
                                  Text('· ${line.phoneUnit!.color}',
                                      style: TextStyle(
                                          fontSize: 10,
                                          color: palette.muted)),
                                ],
                              ],
                            ),
                          ),
                        if ((line.product.warrantyMonths ?? 0) > 0)
                          _WarrantyChip(
                              months: line.product.warrantyMonths!),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  // Controls row: qty/price/discount
                  Row(
                    children: [
                      if (!line.product.isSerialized) ...[
                        _QtyButton(
                          icon: Icons.remove,
                          onTap: line.quantity <= 1
                              ? null
                              : () {
                                  line.quantity -= 1;
                                  onChanged();
                                },
                        ),
                        Container(
                          width: 28,
                          alignment: Alignment.center,
                          child: Text(line.quantity.toInt().toString(),
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800)),
                        ),
                        _QtyButton(
                          icon: Icons.add,
                          onTap: () {
                            line.quantity += 1;
                            onChanged();
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: SizedBox(
                          height: 32,
                          child: TextFormField(
                            key: ValueKey(
                                'price-${line.product.id}-${line.phoneUnit?.id ?? ''}'),
                            initialValue:
                                line.unitPrice.toStringAsFixed(0),
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            onChanged: (v) {
                              line.unitPrice = double.tryParse(v) ?? 0;
                              onChanged();
                            },
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700),
                            decoration: const InputDecoration(
                              prefixText: '₹ ',
                              labelText: 'Price',
                              isDense: true,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 84,
                        height: 32,
                        child: TextFormField(
                          key: ValueKey(
                              'disc-${line.product.id}-${line.phoneUnit?.id ?? ''}'),
                          initialValue: line.discount == 0
                              ? ''
                              : line.discount.toStringAsFixed(0),
                          keyboardType:
                              const TextInputType.numberWithOptions(
                                  decimal: true),
                          onChanged: (v) {
                            line.discount = double.tryParse(v) ?? 0;
                            onChanged();
                          },
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700),
                          decoration: const InputDecoration(
                            prefixText: '₹ ',
                            labelText: 'Disc',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (gstEnabled && line.tax > 0) ...[
                    const SizedBox(height: 3),
                    Text(
                      'incl. tax ${fmt.format(line.tax)} · net ${fmt.format(line.net)}',
                      style:
                          TextStyle(fontSize: 10.5, color: palette.muted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _QtyButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _QtyButton({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 28,
      child: Material(
        borderRadius: BorderRadius.circular(6),
        color: context.palette.surface2,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Icon(icon,
              size: 16,
              color: onTap == null
                  ? context.palette.muted
                  : Theme.of(context).colorScheme.onSurface),
        ),
      ),
    );
  }
}

/// ─── Customer card ───────────────────────────────────────────
class _CustomerCard extends ConsumerStatefulWidget {
  final BillCustomer? customer;
  final String? walkInName;
  final String? walkInPhone;
  final ValueChanged<BillCustomer> onPickExisting;
  final void Function(String name, String phone) onWalkIn;
  final VoidCallback onClear;
  const _CustomerCard({
    required this.customer,
    required this.walkInName,
    required this.walkInPhone,
    required this.onPickExisting,
    required this.onWalkIn,
    required this.onClear,
  });

  @override
  ConsumerState<_CustomerCard> createState() => _CustomerCardState();
}

class _CustomerCardState extends ConsumerState<_CustomerCard> {
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final c = widget.customer;
    final hasSomeone =
        c != null || (widget.walkInName != null && widget.walkInPhone != null);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: VybixColors.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.person_outline,
                  color: VybixColors.primary, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: hasSomeone
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          c?.name ?? widget.walkInName ?? '',
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          c != null
                              ? '${c.phone}${c.city != null ? " · ${c.city}" : ""}'
                              : (widget.walkInPhone ?? ''),
                          style: TextStyle(
                              fontSize: 11.5, color: palette.muted),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    )
                  : Text('Walk-in customer',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: palette.muted)),
            ),
            if (hasSomeone)
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: widget.onClear,
                tooltip: 'Remove customer',
              ),
            TextButton.icon(
              onPressed: () => _openCustomerPicker(context),
              icon: const Icon(Icons.edit, size: 16),
              label: Text(hasSomeone ? 'Change' : 'Select'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCustomerPicker(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _CustomerPickerDialog(
        onPickExisting: widget.onPickExisting,
        onWalkIn: widget.onWalkIn,
      ),
    );
  }
}

class _CustomerPickerDialog extends ConsumerStatefulWidget {
  final ValueChanged<BillCustomer> onPickExisting;
  final void Function(String name, String phone) onWalkIn;
  const _CustomerPickerDialog({
    required this.onPickExisting,
    required this.onWalkIn,
  });
  @override
  ConsumerState<_CustomerPickerDialog> createState() =>
      _CustomerPickerDialogState();
}

class _CustomerPickerDialogState
    extends ConsumerState<_CustomerPickerDialog> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<BillCustomer> _results = [];
  bool _loading = false;

  // Walk-in fields
  final _wName = TextEditingController();
  final _wPhone = TextEditingController();
  bool _saveAsCustomer = false;

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearch);
    _fetch('');
  }

  @override
  void dispose() {
    _search.removeListener(_onSearch);
    _search.dispose();
    _wName.dispose();
    _wPhone.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch() {
    _debounce?.cancel();
    _debounce =
        Timer(const Duration(milliseconds: 240), () => _fetch(_search.text));
  }

  Future<void> _fetch(String q) async {
    setState(() => _loading = true);
    try {
      final r = await ref.read(billingApiProvider).customers(q: q);
      if (mounted) setState(() => _results = r);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitWalkIn() async {
    final name = _wName.text.trim();
    final phone = _wPhone.text.trim();
    if (name.length < 2 || phone.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter name and phone')),
      );
      return;
    }
    if (_saveAsCustomer) {
      try {
        final c = await ref
            .read(billingApiProvider)
            .createCustomer(name: name, phone: phone);
        widget.onPickExisting(c);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
        return;
      }
    } else {
      widget.onWalkIn(name, phone);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 600),
        child: DefaultTabController(
          length: 2,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.person_search, size: 20),
                    const SizedBox(width: 8),
                    const Text('Select customer',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const TabBar(tabs: [
                  Tab(text: 'Existing'),
                  Tab(text: 'New / walk-in'),
                ]),
                const SizedBox(height: 8),
                Flexible(
                  child: TabBarView(
                    children: [
                      Column(
                        children: [
                          TextField(
                            controller: _search,
                            autofocus: true,
                            decoration: const InputDecoration(
                              hintText: 'Search by name or phone',
                              prefixIcon: Icon(Icons.search, size: 18),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: _loading
                                ? const Center(
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: VybixColors.primary))
                                : _results.isEmpty
                                    ? Center(
                                        child: Text('No customers found.',
                                            style: TextStyle(
                                                color: context
                                                    .palette.muted)),
                                      )
                                    : ListView.separated(
                                        itemCount: _results.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(height: 6),
                                        itemBuilder: (_, i) {
                                          final c = _results[i];
                                          return InkWell(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            onTap: () {
                                              widget.onPickExisting(c);
                                              Navigator.pop(context);
                                            },
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.all(10),
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border: Border.all(
                                                  color:
                                                      context.palette.border,
                                                ),
                                              ),
                                              child: Row(
                                                children: [
                                                  CircleAvatar(
                                                    radius: 16,
                                                    backgroundColor: VybixColors
                                                            .primary
                                                        .withValues(alpha: 0.18),
                                                    child: Text(
                                                      c.name[0].toUpperCase(),
                                                      style: const TextStyle(
                                                          color: VybixColors
                                                              .primary,
                                                          fontWeight:
                                                              FontWeight.w800),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(c.name,
                                                            style: const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                fontSize: 13)),
                                                        Text(
                                                            '${c.phone}${c.city != null ? " · ${c.city}" : ""}',
                                                            style: TextStyle(
                                                                fontSize: 11,
                                                                color: context
                                                                    .palette
                                                                    .muted)),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                          ),
                        ],
                      ),
                      // Walk-in / new
                      SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 8),
                            TextField(
                              controller: _wName,
                              decoration: const InputDecoration(
                                  labelText: 'Name *'),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _wPhone,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(12),
                              ],
                              decoration: const InputDecoration(
                                  labelText: 'Phone *'),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Checkbox(
                                  value: _saveAsCustomer,
                                  onChanged: (v) => setState(
                                      () => _saveAsCustomer = v ?? false),
                                ),
                                const Flexible(
                                  child: Text(
                                    'Save to my customer list',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 44,
                              child: FilledButton.icon(
                                onPressed: _submitWalkIn,
                                icon: const Icon(Icons.check, size: 16),
                                label: const Text('Use this customer'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
