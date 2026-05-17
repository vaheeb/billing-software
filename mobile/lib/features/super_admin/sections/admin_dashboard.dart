import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../api/api_client.dart';
import '../../../app/theme.dart';
import '../../auth/auth_controller.dart';
import '../platform_api.dart';
import '../widgets/shop_logo.dart';
import '../widgets/status_chip.dart';

class AdminDashboard extends ConsumerWidget {
  final VoidCallback onOnboardTap;
  final VoidCallback onViewShopsTap;

  const AdminDashboard({
    super.key,
    required this.onOnboardTap,
    required this.onViewShopsTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final firstName =
        auth is AuthSignedIn ? (auth.user.name.split(' ').first) : '';
    final statsAsync = ref.watch(platformStatsProvider);

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(platformStatsProvider),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _HeroBanner(firstName: firstName, onOnboardTap: onOnboardTap),
            const SizedBox(height: 24),
            statsAsync.when(
              loading: () => const _LoadingStats(),
              error: (e, _) => _ErrorPanel(message: e.toString()),
              data: (stats) => _StatsAndRecent(
                stats: stats,
                onViewShopsTap: onViewShopsTap,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  final String firstName;
  final VoidCallback onOnboardTap;
  const _HeroBanner({required this.firstName, required this.onOnboardTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFEC4899),
            Color(0xFF8B5CF6),
            VybixColors.primary,
          ],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome${firstName.isNotEmpty ? ', $firstName' : ''} 👑',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "You're the super admin. Here's your platform at a glance.",
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: onOnboardTap,
                      icon: const Icon(Icons.add_business, size: 18),
                      label: const Text('Onboard new shop'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF8B5CF6),
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(18),
              border:
                  Border.all(color: Colors.white.withValues(alpha: 0.3)),
            ),
            child: const Icon(Icons.shield_moon,
                color: Colors.white, size: 32),
          ),
        ],
      ),
    );
  }
}

class _StatsAndRecent extends StatelessWidget {
  final PlatformStats stats;
  final VoidCallback onViewShopsTap;
  const _StatsAndRecent({required this.stats, required this.onViewShopsTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          final cross = w > 1100 ? 4 : (w > 700 ? 2 : 1);
          final itemW = (w - (cross - 1) * 16) / cross;
          return Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              _StatCard(
                width: itemW,
                label: 'Total Shops',
                value: '${stats.total}',
                icon: Icons.storefront,
                color: VybixColors.primary,
              ),
              _StatCard(
                width: itemW,
                label: 'Active',
                value: '${stats.active}',
                icon: Icons.check_circle_outline,
                color: const Color(0xFF22C55E),
              ),
              _StatCard(
                width: itemW,
                label: 'Free Trial',
                value: '${stats.trial}',
                icon: Icons.hourglass_empty,
                color: const Color(0xFFF59E0B),
              ),
              _StatCard(
                width: itemW,
                label: 'Suspended',
                value: '${stats.suspended}',
                icon: Icons.pause_circle_outline,
                color: const Color(0xFFEF4444),
              ),
            ],
          );
        }),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Recent Shops',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    TextButton(
                        onPressed: onViewShopsTap,
                        child: const Text('View all')),
                  ],
                ),
                const SizedBox(height: 8),
                if (stats.recentShops.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(Icons.storefront_outlined,
                              size: 40, color: context.palette.muted),
                          const SizedBox(height: 10),
                          Text('No shops yet',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: context.palette.muted,
                              )),
                          const SizedBox(height: 4),
                          Text('Onboard your first shop to get started.',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: context.palette.muted)),
                        ],
                      ),
                    ),
                  )
                else
                  for (int i = 0; i < stats.recentShops.length; i++) ...[
                    _RecentShopRow(shop: stats.recentShops[i]),
                    if (i < stats.recentShops.length - 1)
                      Divider(color: context.palette.border, height: 1),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RecentShopRow extends StatelessWidget {
  final ShopSummary shop;
  const _RecentShopRow({required this.shop});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          ShopLogo(
            logoUrl: absoluteUrl(shop.logoUrl),
            fallbackName: shop.name,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(shop.name,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                    '${shop.ownerName} · ${shop.ownerPhone}${shop.city != null ? ' · ${shop.city}' : ''}',
                    style: TextStyle(fontSize: 12, color: palette.muted),
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: 12),
          StatusChip(status: shop.subscriptionStatus),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final double width;
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(height: 14),
              Text(value,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  )),
              const SizedBox(height: 2),
              Text(label,
                  style:
                      TextStyle(fontSize: 12.5, color: palette.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingStats extends StatelessWidget {
  const _LoadingStats();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 160,
      child: Center(
        child: CircularProgressIndicator(
            strokeWidth: 2, color: VybixColors.primary),
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  final String message;
  const _ErrorPanel({required this.message});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            const Icon(Icons.error_outline,
                color: Color(0xFFEF4444), size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Could not load stats',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14)),
                  const SizedBox(height: 4),
                  Text(message,
                      style: TextStyle(
                          fontSize: 12, color: context.palette.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
