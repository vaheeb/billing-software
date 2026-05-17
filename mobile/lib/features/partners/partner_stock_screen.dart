import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import 'partners_api.dart';

class PartnerStockScreen extends ConsumerStatefulWidget {
  final String linkId;
  const PartnerStockScreen({super.key, required this.linkId});

  @override
  ConsumerState<PartnerStockScreen> createState() =>
      _PartnerStockScreenState();
}

class _PartnerStockScreenState extends ConsumerState<PartnerStockScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final async = ref.watch(partnerStockProvider(widget.linkId));

    return Scaffold(
      backgroundColor: palette.bg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: async.when(
          loading: () => const Text("Loading…"),
          error: (_, _) => const Text('Partner stock'),
          data: (d) => Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(7),
                ),
                clipBehavior: Clip.antiAlias,
                child: d.partner.logoUrl != null
                    ? Image.network(absoluteUrl(d.partner.logoUrl)!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                            Icons.storefront,
                            color: VybixColors.primary,
                            size: 18))
                    : const Icon(Icons.storefront,
                        color: VybixColors.primary, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(d.partner.name,
                    style: const TextStyle(fontSize: 16),
                    overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async =>
            ref.invalidate(partnerStockProvider(widget.linkId)),
        child: async.when(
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
          data: (d) {
            final q = _search.toLowerCase();
            final products = q.isEmpty
                ? d.products
                : d.products.where((p) {
                    final hay =
                        '${p.name} ${p.brand ?? ''} ${p.model ?? ''} ${p.barcode ?? ''} ${p.sku}'
                            .toLowerCase();
                    return hay.contains(q);
                  }).toList();
            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: VybixColors.primary
                                .withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: VybixColors.primary
                                  .withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline,
                                  color: VybixColors.primary, size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'You\'re viewing ${d.partner.name}\'s stock. Prices shown are wholesale and read-only.',
                                  style: const TextStyle(
                                      fontSize: 12.5, height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          onChanged: (v) => setState(() => _search = v),
                          decoration: const InputDecoration(
                            hintText: 'Search product, brand, IMEI…',
                            prefixIcon: Icon(Icons.search, size: 20),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (products.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.inventory_2_outlined,
                                size: 40, color: palette.muted),
                            const SizedBox(height: 10),
                            Text(
                                q.isEmpty
                                    ? 'Partner has no products listed yet.'
                                    : 'No products match your search.',
                                style:
                                    TextStyle(color: palette.muted)),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverList.separated(
                      itemCount: products.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: 10),
                      itemBuilder: (_, i) =>
                          _ProductRow(product: products[i]),
                    ),
                  ),
                const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  final PartnerProduct product;
  const _ProductRow({required this.product});

  IconData _categoryIcon() {
    switch (product.category) {
      case 'PHONE':
        return Icons.smartphone;
      case 'COMPUTER':
        return Icons.laptop_mac;
      case 'ACCESSORY':
        return Icons.cable;
      case 'SIM':
        return Icons.sim_card;
      default:
        return Icons.inventory_2;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final outOfStock = product.inStock <= 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: VybixColors.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(_categoryIcon(),
                  color: VybixColors.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.name,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(
                    [
                      product.brand,
                      product.model,
                      product.sku,
                    ].where((e) => e != null && e.isNotEmpty).join(' · '),
                    style:
                        TextStyle(fontSize: 12, color: palette.muted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  product.wholesalePrice == null
                      ? '—'
                      : fmt.format(product.wholesalePrice),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: outOfStock
                        ? const Color(0xFFEF4444)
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
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: outOfStock
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF22C55E),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
