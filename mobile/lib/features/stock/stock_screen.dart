import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import 'barcode_flow.dart';
import 'product_detail_screen.dart';
import 'product_form_dialog.dart';
import 'stock_api.dart';

class StockScreen extends ConsumerStatefulWidget {
  const StockScreen({super.key});
  @override
  ConsumerState<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends ConsumerState<StockScreen> {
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
    final auth = ref.watch(authControllerProvider);
    final canCreate = auth is AuthSignedIn &&
        auth.user.permissions.contains('product.create');
    final q = StockListQuery(q: _search, category: _category);
    final async = ref.watch(stockListProvider(q));

    return Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async => ref.invalidate(stockListProvider(q)),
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
                      const Text('Stock',
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        'Manage your products, IMEI units and quantities.',
                        style: TextStyle(
                            fontSize: 13, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                if (canCreate)
                  FilledButton.icon(
                    onPressed: () async {
                      final created = await showDialog<StockProduct?>(
                        context: context,
                        builder: (_) => const ProductFormDialog(),
                      );
                      ref.invalidate(stockListProvider);
                      // Brand-new product — offer to save + print a
                      // barcode label for it.
                      if (created != null && context.mounted) {
                        await runBarcodeFlow(
                          context,
                          ref,
                          product: created,
                        );
                        ref.invalidate(stockListProvider);
                      }
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add product'),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            async.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (rows) => _SummaryStrip(products: rows),
            ),
            const SizedBox(height: 16),
            _Filters(
              searchCtrl: _searchCtrl,
              category: _category,
              onCategory: (v) => setState(() => _category = v),
            ),
            const SizedBox(height: 14),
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
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.inventory_2_outlined,
                                size: 40, color: palette.muted),
                            const SizedBox(height: 10),
                            Text(
                              _search == null && _category == 'ALL'
                                  ? 'No products yet'
                                  : 'No products match your filters',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: palette.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _search == null && _category == 'ALL'
                                  ? 'Add your first product to start tracking inventory.'
                                  : 'Try adjusting the filters.',
                              style: TextStyle(
                                  fontSize: 12.5, color: palette.muted),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final p in rows) ...[
                      _ProductCard(product: p),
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

class _SummaryStrip extends StatelessWidget {
  final List<StockProduct> products;
  const _SummaryStrip({required this.products});
  @override
  Widget build(BuildContext context) {
    int total = products.length;
    int activeCount = products.where((p) => p.active).length;
    int serialized = 0;
    int unitsInStock = 0;
    int nonSerializedUnits = 0;
    double stockValueAtCost = 0;
    int lowStock = 0;
    for (final p in products) {
      if (p.isSerialized) {
        serialized++;
        unitsInStock += p.inStock;
      } else {
        nonSerializedUnits += p.inStock;
      }
      if (p.inStock <= 5 && p.active) lowStock++;
      if (p.costPrice != null) {
        stockValueAtCost += p.costPrice! * p.inStock;
      }
    }
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            VybixColors.primary,
            Color(0xFF7C3AED),
            VybixColors.accent,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: VybixColors.primary.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 600;
        final cells = [
          _cell(Icons.inventory_2_outlined, 'Products', '$total',
              '$activeCount active'),
          _cell(Icons.smartphone, 'Serialized units',
              '$unitsInStock', '$serialized products'),
          _cell(Icons.cable_outlined, 'Accessories',
              '$nonSerializedUnits', 'units'),
          _cell(
              Icons.warning_amber,
              'Low stock',
              '$lowStock',
              stockValueAtCost > 0
                  ? '${fmt.format(stockValueAtCost)} at cost'
                  : ''),
        ];
        if (wide) {
          return Row(children: [
            for (int i = 0; i < cells.length; i++) ...[
              Expanded(child: cells[i]),
              if (i < cells.length - 1)
                Container(
                  width: 1,
                  height: 48,
                  color: Colors.white.withValues(alpha: 0.2),
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                ),
            ],
          ]);
        }
        return Column(
          children: [
            Row(children: [
              Expanded(child: cells[0]),
              Expanded(child: cells[1]),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: cells[2]),
              Expanded(child: cells[3]),
            ]),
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
            color: Colors.white.withValues(alpha: 0.2),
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
                    fontSize: 16,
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

class _Filters extends StatelessWidget {
  final TextEditingController searchCtrl;
  final String category;
  final ValueChanged<String> onCategory;
  const _Filters({
    required this.searchCtrl,
    required this.category,
    required this.onCategory,
  });
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth > 700;
      final search = SizedBox(
        width: wide ? 340 : double.infinity,
        child: TextField(
          controller: searchCtrl,
          decoration: const InputDecoration(
            hintText: 'Search by name / brand / SKU / IMEI / barcode',
            prefixIcon: Icon(Icons.search, size: 20),
          ),
        ),
      );
      final chips = Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final f in const [
            ('ALL', 'All'),
            ('PHONE', 'Phones'),
            ('COMPUTER', 'Computers'),
            ('ACCESSORY', 'Accessories'),
            ('SIM', 'SIM'),
            ('OTHER', 'Other'),
          ])
            ChoiceChip(
              label: Text(f.$2),
              selected: category == f.$1,
              onSelected: (_) => onCategory(f.$1),
              selectedColor:
                  VybixColors.primary.withValues(alpha: 0.15),
            ),
        ],
      );
      if (wide) {
        return Row(children: [
          search,
          const SizedBox(width: 16),
          Expanded(child: chips),
        ]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [search, const SizedBox(height: 10), chips],
      );
    });
  }
}

class _ProductCard extends StatelessWidget {
  final StockProduct product;
  const _ProductCard({required this.product});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final low = product.active && product.inStock <= 5;
    final outOfStock = product.active && product.inStock == 0;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
              builder: (_) =>
                  ProductDetailScreen(productId: product.id)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: VybixColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_categoryIcon(product.category),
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
                          child: Text(product.name,
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800),
                              overflow: TextOverflow.ellipsis),
                        ),
                        const SizedBox(width: 8),
                        if (!product.active)
                          _chip('Inactive', const Color(0xFF9CA3AF))
                        else if (product.isSerialized)
                          _chip('Serial', VybixColors.primary)
                        else
                          _chip('Accessory', const Color(0xFF06B6D4)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [product.brand, product.model, product.sku]
                          .where((e) => e != null && e.isNotEmpty)
                          .join(' · '),
                      style: TextStyle(fontSize: 12, color: palette.muted),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        _priceChip('Retail', fmt.format(product.unitPrice),
                            VybixColors.primary),
                        if (product.wholesalePrice != null)
                          _priceChip(
                            'Wholesale',
                            fmt.format(product.wholesalePrice!),
                            const Color(0xFF06B6D4),
                          ),
                        if (product.costPrice != null)
                          _priceChip(
                            'Cost',
                            fmt.format(product.costPrice!),
                            palette.muted,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: outOfStock
                          ? const Color(0xFFEF4444)
                              .withValues(alpha: 0.14)
                          : low
                              ? const Color(0xFFF59E0B)
                                  .withValues(alpha: 0.14)
                              : const Color(0xFF22C55E)
                                  .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      outOfStock
                          ? 'Out of stock'
                          : '${product.inStock} in stock',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: outOfStock
                            ? const Color(0xFFEF4444)
                            : low
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFF22C55E),
                      ),
                    ),
                  ),
                  if (product.taxRatePct > 0) ...[
                    const SizedBox(height: 4),
                    Text('GST ${product.taxRatePct.toStringAsFixed(0)}%',
                        style: TextStyle(
                            fontSize: 10.5,
                            color: palette.muted,
                            fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 20, color: palette.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: color,
          )),
    );
  }

  Widget _priceChip(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label ',
              style: TextStyle(
                  fontSize: 10.5, color: color, fontWeight: FontWeight.w700)),
          Text(value,
              style: const TextStyle(
                  fontSize: 11.5, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

IconData _categoryIcon(String c) {
  return switch (c) {
    'PHONE' => Icons.smartphone,
    'COMPUTER' => Icons.laptop_mac,
    'ACCESSORY' => Icons.cable,
    'SIM' => Icons.sim_card,
    'REPAIR_SERVICE' => Icons.build,
    _ => Icons.inventory_2,
  };
}
