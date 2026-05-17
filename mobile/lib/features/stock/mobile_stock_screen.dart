import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/mobile_ui.dart';
import '../auth/auth_controller.dart';
import 'barcode_flow.dart';
import 'product_detail_screen.dart';
import 'product_form_dialog.dart';
import 'stock_api.dart';

/// Mobile-first Stock list. Header → category pills → KPI strip →
/// product cards. + button = add product (then barcode flow).
class MobileStockScreen extends ConsumerStatefulWidget {
  const MobileStockScreen({super.key});
  @override
  ConsumerState<MobileStockScreen> createState() =>
      _MobileStockScreenState();
}

class _MobileStockScreenState
    extends ConsumerState<MobileStockScreen> {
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
        _search = _searchCtrl.text.trim().isEmpty
            ? null
            : _searchCtrl.text.trim();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final canCreate = auth is AuthSignedIn &&
        auth.user.permissions.contains('product.create');
    final q = StockListQuery(q: _search, category: _category);
    final async = ref.watch(stockListProvider(q));

    Future<void> add() async {
      final created = await showDialog<StockProduct?>(
        context: context,
        builder: (_) => const ProductFormDialog(),
      );
      ref.invalidate(stockListProvider);
      if (created != null && context.mounted) {
        await runBarcodeFlow(context, ref, product: created);
        ref.invalidate(stockListProvider);
      }
    }

    return Stack(
      children: [
        MobileScaffold(
          title: 'Stock',
          subtitle: 'Products, IMEI units & quantities.',
          onRefresh: () async => ref.invalidate(stockListProvider(q)),
          body: Column(
            children: [
              MobileSearchBar(
                controller: _searchCtrl,
                hint: 'Search by name / brand / SKU / barcode',
              ),
              MobilePillFilters<String>(
                options: const [
                  PillOption(
                      key: 'ALL',
                      label: 'All',
                      color: VybixColors.primary,
                      icon: Icons.inventory_2_rounded),
                  PillOption(
                      key: 'MOBILE',
                      label: 'Mobile',
                      color: Color(0xFF6366F1),
                      icon: Icons.smartphone_rounded),
                  PillOption(
                      key: 'COMPUTER',
                      label: 'Computer',
                      color: Color(0xFF06B6D4),
                      icon: Icons.laptop_mac_rounded),
                  PillOption(
                      key: 'ACCESSORY',
                      label: 'Accessory',
                      color: Color(0xFF22C55E),
                      icon: Icons.headphones_rounded),
                  PillOption(
                      key: 'BOTH',
                      label: 'Both',
                      color: Color(0xFFF59E0B),
                      icon: Icons.devices_rounded),
                ],
                value: _category,
                onChanged: (k) => setState(() => _category = k),
              ),
              const SizedBox(height: 6),
              async.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
                data: (rows) => _StockKpis(rows: rows),
              ),
              const SizedBox(height: 8),
              async.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Center(
                    child: CircularProgressIndicator(
                        color: VybixColors.primary),
                  ),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Could not load: $e',
                      style: TextStyle(color: context.palette.muted)),
                ),
                data: (rows) {
                  if (rows.isEmpty) {
                    return MobileEmptyState(
                      icon: Icons.inventory_2_rounded,
                      title: _search != null
                          ? 'No products match'
                          : 'No products yet',
                      message: _search == null
                          ? 'Add your first product to start billing.'
                          : 'Try a different search term.',
                      ctaLabel:
                          canCreate && _search == null ? 'Add product' : null,
                      onCta: canCreate && _search == null ? add : null,
                    );
                  }
                  return Padding(
                    padding:
                        const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: Column(
                      children: [
                        for (final p in rows) ...[
                          _ProductCard(product: p),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        if (canCreate)
          Positioned(
            right: 16,
            bottom: 12,
            child: MobileGradientFab(
              icon: Icons.add_box_rounded,
              label: 'Add',
              onTap: add,
            ),
          ),
      ],
    );
  }
}

class _StockKpis extends StatelessWidget {
  final List<StockProduct> rows;
  const _StockKpis({required this.rows});

  @override
  Widget build(BuildContext context) {
    final products = rows.length;
    final units = rows.fold<int>(0, (a, p) => a + p.inStock);
    final low = rows.where((p) => p.inStock <= 2 && p.active).length;
    final value = rows.fold<double>(
      0,
      (a, p) => a + (p.unitPrice * p.inStock),
    );
    return SizedBox(
      height: 86,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _Kpi(
              label: 'Products',
              value: '$products',
              icon: Icons.inventory_2_rounded,
              color: VybixColors.primary),
          const SizedBox(width: 10),
          _Kpi(
              label: 'Units',
              value: '$units',
              icon: Icons.numbers_rounded,
              color: const Color(0xFF22C55E)),
          const SizedBox(width: 10),
          _Kpi(
              label: 'Low stock',
              value: '$low',
              icon: Icons.warning_amber_rounded,
              color: const Color(0xFFEF4444)),
          const SizedBox(width: 10),
          _Kpi(
              label: 'Stock value',
              value: '₹${_money(value)}',
              icon: Icons.account_balance_rounded,
              color: const Color(0xFFF59E0B)),
        ],
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _Kpi({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: 140,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              color: color.withValues(alpha: 0.18),
            ),
            child: Icon(icon, size: 14, color: color),
          ),
          const Spacer(),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.4,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: palette.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final StockProduct product;
  const _ProductCard({required this.product});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final low = product.inStock <= 2;
    final out = product.inStock <= 0;
    final stockColor = out
        ? const Color(0xFFEF4444)
        : low
            ? const Color(0xFFF59E0B)
            : const Color(0xFF22C55E);
    final categoryIcon = switch (product.category) {
      'MOBILE' => Icons.smartphone_rounded,
      'COMPUTER' => Icons.laptop_mac_rounded,
      'ACCESSORY' => Icons.headphones_rounded,
      _ => Icons.devices_rounded,
    };
    final categoryColor = switch (product.category) {
      'MOBILE' => const Color(0xFF6366F1),
      'COMPUTER' => const Color(0xFF06B6D4),
      'ACCESSORY' => const Color(0xFF22C55E),
      _ => const Color(0xFFF59E0B),
    };
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
              builder: (_) => ProductDetailScreen(productId: product.id)),
        ),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: out
                  ? const Color(0xFFEF4444).withValues(alpha: 0.30)
                  : palette.border,
            ),
          ),
          child: Row(
            children: [
              MobileIconBadge(icon: categoryIcon, color: categoryColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (product.brand != null) product.brand!,
                        'SKU ${product.sku}',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        MobileStatusPill(
                          label: out
                              ? 'Out of stock'
                              : '${product.inStock} in stock',
                          color: stockColor,
                          icon: out
                              ? Icons.cancel_rounded
                              : low
                                  ? Icons.warning_amber_rounded
                                  : Icons.check_circle_rounded,
                        ),
                        if (product.isSerialized)
                          MobileStatusPill(
                            label: 'IMEI',
                            color: VybixColors.primary,
                            icon: Icons.qr_code_rounded,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${_money(product.unitPrice)}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'unit',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: palette.muted,
                      fontWeight: FontWeight.w700,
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
}

String _money(num v) =>
    NumberFormat.decimalPattern('en_IN').format(v.round());
