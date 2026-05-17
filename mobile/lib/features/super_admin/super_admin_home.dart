import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import 'sections/admin_billing.dart';
import 'sections/admin_dashboard.dart';
import 'sections/admin_settings.dart';
import 'sections/admin_whatsapp.dart';
import 'sections/shops_list.dart';
import 'sections/onboard_shop.dart';
import 'sections/platform_admins.dart';

class SuperAdminHome extends ConsumerStatefulWidget {
  const SuperAdminHome({super.key});

  @override
  ConsumerState<SuperAdminHome> createState() => _SuperAdminHomeState();
}

class _SuperAdminHomeState extends ConsumerState<SuperAdminHome> {
  int _selected = 0;

  static const _items = <_NavSpec>[
    _NavSpec('Dashboard', Icons.dashboard_outlined, Icons.dashboard),
    _NavSpec('Shops', Icons.storefront_outlined, Icons.storefront),
    _NavSpec('Onboard Shop', Icons.add_business_outlined, Icons.add_business),
    _NavSpec('Platform Admins', Icons.admin_panel_settings_outlined,
        Icons.admin_panel_settings),
    _NavSpec('WhatsApp', Icons.chat_bubble_outline, Icons.chat_bubble),
    _NavSpec('Billing', Icons.workspace_premium_outlined, Icons.workspace_premium),
    _NavSpec('Settings', Icons.settings_outlined, Icons.settings),
  ];

  Widget _bodyFor(int i) {
    switch (i) {
      case 0:
        return AdminDashboard(
          onOnboardTap: () => setState(() => _selected = 2),
          onViewShopsTap: () => setState(() => _selected = 1),
        );
      case 1:
        return const ShopsListScreen();
      case 2:
        return OnboardShopScreen(
          onDone: () => setState(() => _selected = 1),
        );
      case 3:
        return const PlatformAdminsScreen();
      case 4:
        return const AdminWhatsAppScreen();
      case 5:
        return const AdminBillingScreen();
      default:
        return const AdminSettingsScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        child: isWide
            ? Row(
                children: [
                  _AdminSidebar(
                    items: _items,
                    selected: _selected,
                    onSelect: (i) => setState(() => _selected = i),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Column(
                      children: [
                        const _AdminTopBar(),
                        Expanded(child: _bodyFor(_selected)),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  const _AdminTopBar(),
                  Expanded(child: _bodyFor(_selected)),
                  _AdminBottomNav(
                    items: _items.take(4).toList(),
                    selected: _selected < 4 ? _selected : 0,
                    onSelect: (i) => setState(() => _selected = i),
                  ),
                ],
              ),
      ),
    );
  }
}

class _NavSpec {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  const _NavSpec(this.label, this.icon, this.activeIcon);
}

/// ─── Sidebar ────────────────────────────────────────────────────
class _AdminSidebar extends ConsumerWidget {
  final List<_NavSpec> items;
  final int selected;
  final ValueChanged<int> onSelect;
  const _AdminSidebar({
    required this.items,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final user = auth is AuthSignedIn ? auth.user : null;
    final initial = (user?.name.isNotEmpty ?? false)
        ? user!.name.substring(0, 1).toUpperCase()
        : 'S';

    return Container(
      width: 260,
      color: palette.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [
                      Color(0xFFEC4899),
                      VybixColors.primary,
                    ]),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.shield_moon,
                      color: Colors.white, size: 20),
                ),
                const SizedBox(width: 10),
                const Text('Vybix Admin',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    )),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text('Platform Control',
                style: TextStyle(
                    fontSize: 11,
                    color: palette.muted,
                    fontWeight: FontWeight.w500)),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final item = items[i];
                final active = i == selected;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Material(
                    color: active
                        ? VybixColors.primary.withValues(alpha: 0.12)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => onSelect(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 11),
                        child: Row(
                          children: [
                            Icon(
                              active ? item.activeIcon : item.icon,
                              size: 20,
                              color: active
                                  ? VybixColors.primary
                                  : palette.muted,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: active
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: active
                                    ? VybixColors.primary
                                    : Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor:
                      const Color(0xFFEC4899).withValues(alpha: 0.18),
                  child: Text(initial,
                      style: const TextStyle(
                        color: Color(0xFFEC4899),
                        fontWeight: FontWeight.w700,
                      )),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(user?.name ?? '—',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis),
                      Text(
                        user?.platformRole == 'SUPER_ADMIN'
                            ? 'Super Admin'
                            : 'Platform Admin',
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Logout',
                  icon: const Icon(Icons.logout, size: 18),
                  onPressed: () =>
                      ref.read(authControllerProvider.notifier).logout(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminBottomNav extends StatelessWidget {
  final List<_NavSpec> items;
  final int selected;
  final ValueChanged<int> onSelect;
  const _AdminBottomNav({
    required this.items,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (int i = 0; i < items.length; i++)
              Expanded(
                child: InkWell(
                  onTap: () => onSelect(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          i == selected ? items[i].activeIcon : items[i].icon,
                          size: 22,
                          color: i == selected
                              ? VybixColors.primary
                              : palette.muted,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          items[i].label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: i == selected
                                ? VybixColors.primary
                                : palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AdminTopBar extends ConsumerWidget {
  const _AdminTopBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final mode = ref.watch(themeModeProvider);
    final isDark = mode == ThemeMode.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFEC4899).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: const Color(0xFFEC4899).withValues(alpha: 0.25),
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.shield_moon, size: 13, color: Color(0xFFEC4899)),
                SizedBox(width: 6),
                Text('ADMIN MODE',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: Color(0xFFEC4899),
                    )),
              ],
            ),
          ),
          const Spacer(),
          Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: IconButton(
              tooltip: isDark ? 'Light mode' : 'Dark mode',
              icon: Icon(isDark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined),
              onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            ),
          ),
        ],
      ),
    );
  }
}
