import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../api/api_client.dart';
import '../../../app/theme.dart';
import '../platform_api.dart';
import '../widgets/shop_logo.dart';
import '../widgets/status_chip.dart';

class ShopsListScreen extends ConsumerStatefulWidget {
  const ShopsListScreen({super.key});

  @override
  ConsumerState<ShopsListScreen> createState() => _ShopsListScreenState();
}

class _ShopsListScreenState extends ConsumerState<ShopsListScreen> {
  String _search = '';
  String _status = 'ALL';

  @override
  Widget build(BuildContext context) {
    final q = ShopsListQuery(search: _search, status: _status);
    final async = ref.watch(shopsListProvider(q));
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(shopsListProvider(q)),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('All Shops',
                style:
                    TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Every shop on the platform.',
                style:
                    TextStyle(fontSize: 13, color: context.palette.muted)),
            const SizedBox(height: 20),
            _FiltersBar(
              search: _search,
              status: _status,
              onSearch: (v) => setState(() => _search = v),
              onStatus: (v) => setState(() => _status = v),
            ),
            const SizedBox(height: 16),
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
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline,
                          color: Color(0xFFEF4444)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(e.toString())),
                    ],
                  ),
                ),
              ),
              data: (shops) {
                if (shops.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.storefront_outlined,
                                size: 40, color: context.palette.muted),
                            const SizedBox(height: 10),
                            Text('No shops match your filters',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: context.palette.muted,
                                )),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      children: [
                        for (int i = 0; i < shops.length; i++) ...[
                          _ShopRow(shop: shops[i]),
                          if (i < shops.length - 1)
                            Divider(
                                height: 1, color: context.palette.border),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _FiltersBar extends StatelessWidget {
  final String search;
  final String status;
  final ValueChanged<String> onSearch;
  final ValueChanged<String> onStatus;

  const _FiltersBar({
    required this.search,
    required this.status,
    required this.onSearch,
    required this.onStatus,
  });

  @override
  Widget build(BuildContext context) {
    final options = const [
      ('ALL', 'All'),
      ('FREE_TRIAL', 'Trial'),
      ('ACTIVE', 'Active'),
      ('SUSPENDED', 'Suspended'),
      ('CANCELLED', 'Cancelled'),
    ];
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth > 700;
      final searchField = SizedBox(
        width: wide ? 340 : double.infinity,
        child: TextField(
          onChanged: onSearch,
          decoration: const InputDecoration(
            hintText: 'Search shop or owner…',
            prefixIcon: Icon(Icons.search, size: 20),
            contentPadding:
                EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
        ),
      );
      final filters = Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (v, label) in options)
            ChoiceChip(
              label: Text(label),
              selected: status == v,
              onSelected: (_) => onStatus(v),
              selectedColor:
                  VybixColors.primary.withValues(alpha: 0.18),
              side: BorderSide(color: context.palette.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: status == v
                    ? VybixColors.primary
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
        ],
      );
      if (wide) {
        return Row(
          children: [searchField, const SizedBox(width: 16), Expanded(child: filters)],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [searchField, const SizedBox(height: 10), filters],
      );
    });
  }
}

class _ShopRow extends ConsumerWidget {
  final ShopSummary shop;
  const _ShopRow({required this.shop});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    return InkWell(
      onTap: () {},
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            ShopLogo(
              logoUrl: absoluteUrl(shop.logoUrl),
              fallbackName: shop.name,
              size: 42,
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shop.name,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(
                      '${shop.ownerName} · ${shop.ownerPhone}${shop.city != null ? ' · ${shop.city}' : ''}',
                      style:
                          TextStyle(fontSize: 12, color: palette.muted),
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (MediaQuery.of(context).size.width > 700)
              Expanded(
                flex: 2,
                child: Row(
                  children: [
                    _Pill(icon: Icons.account_tree_outlined, text: '${shop.branchesCount} branch${shop.branchesCount == 1 ? '' : 'es'}'),
                    const SizedBox(width: 8),
                    _Pill(icon: Icons.people_alt_outlined, text: '${shop.usersCount} user${shop.usersCount == 1 ? '' : 's'}'),
                  ],
                ),
              ),
            StatusChip(status: shop.subscriptionStatus),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: palette.muted),
              onSelected: (v) async {
                await ref.read(platformApiProvider).updateStatus(shop.id, v);
                ref.invalidate(shopsListProvider);
                ref.invalidate(platformStatsProvider);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Status updated to $v'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'ACTIVE', child: Text('Activate')),
                PopupMenuItem(value: 'SUSPENDED', child: Text('Suspend')),
                PopupMenuItem(value: 'CANCELLED', child: Text('Cancel')),
                PopupMenuItem(value: 'FREE_TRIAL', child: Text('Back to trial')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Pill({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.surface2,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: palette.muted),
          const SizedBox(width: 4),
          Text(text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: palette.muted,
              )),
        ],
      ),
    );
  }
}
