import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../activity/activity_screen.dart';
import '../attendance/attendance_screen.dart';
import '../auth/auth_controller.dart';
import '../branches/branches_screen.dart';
import '../exchange/exchange_screen.dart';
import '../finance/money_entries_screen.dart';
import '../leaves/leaves_screen.dart';
import '../partners/partners_screen.dart';
import '../reports/reports_screen.dart';
import '../returns/returns_screen.dart';
import '../roles/roles_screen.dart';
import '../services/services_screen.dart';
import '../shop_settings/shop_settings_screen.dart';
import '../staff/staff_screen.dart';
import '../stock/mobile_stock_screen.dart';
import '../stock_audit/stock_audit_screen.dart';
import '../suppliers/suppliers_screen.dart';
import '../used_phone/used_phone_screen.dart';

/// Replaces the desktop sidebar on mobile. Grouped grid of feature
/// shortcuts. Each tile pushes its destination as a route — keeps the
/// stack clean so the back button works as expected.
class MobileMoreScreen extends ConsumerWidget {
  const MobileMoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final perms =
        auth is AuthSignedIn ? auth.user.permissions : const <String>[];
    final has = perms.toSet();
    bool can(String? p) => p == null || has.contains(p);

    final sections = <_Section>[
      _Section(
        title: 'Inventory',
        accent: const Color(0xFF10B981),
        items: [
          if (can('product.view'))
            _Tile(
                key_: 'stock',
                label: 'Stock',
                icon: Icons.inventory_2_rounded,
                color: const Color(0xFF10B981),
                build: () => const MobileStockScreen()),
          if (can('stock.audit'))
            _Tile(
                key_: 'stock_audit',
                label: 'Stock Attendance',
                icon: Icons.fact_check_rounded,
                color: const Color(0xFF22C55E),
                build: () => const StockAuditScreen()),
          if (can('partners.view'))
            _Tile(
                key_: 'partners',
                label: 'Partner Network',
                icon: Icons.handshake_rounded,
                color: const Color(0xFF84CC16),
                build: () => const PartnersScreen()),
        ],
      ),
      _Section(
        title: 'Sales',
        accent: const Color(0xFF6366F1),
        items: [
          if (can('exchange.view'))
            _Tile(
                key_: 'exchange',
                label: 'Exchange',
                icon: Icons.swap_horiz_rounded,
                color: const Color(0xFF06B6D4),
                build: () => const ExchangeScreen()),
          if (can('return.view'))
            _Tile(
                key_: 'returns',
                label: 'Sales Returns',
                icon: Icons.assignment_return_rounded,
                color: const Color(0xFFEF4444),
                build: () => const ReturnsScreen()),
          if (can('usedphone.view'))
            _Tile(
                key_: 'used_phone',
                label: 'Used Phone Buy',
                icon: Icons.smartphone_rounded,
                color: const Color(0xFF14B8A6),
                build: () => const UsedPhoneScreen()),
          if (can('service.view'))
            _Tile(
                key_: 'services',
                label: 'Service & Repair',
                icon: Icons.build_rounded,
                color: const Color(0xFF0EA5E9),
                build: () => const ServicesScreen()),
        ],
      ),
      _Section(
        title: 'Finance',
        accent: const Color(0xFFF59E0B),
        items: [
          if (can('supplier.view'))
            _Tile(
                key_: 'suppliers',
                label: 'Suppliers',
                icon: Icons.local_shipping_rounded,
                color: const Color(0xFFF97316),
                build: () => const SuppliersScreen()),
          if (can('expense.view'))
            _Tile(
                key_: 'expenses',
                label: 'Expenses',
                icon: Icons.payments_rounded,
                color: const Color(0xFFEF4444),
                build: () =>
                    const MoneyEntriesScreen(isExpense: true)),
          if (can('income.view'))
            _Tile(
                key_: 'income',
                label: 'Income',
                icon: Icons.savings_rounded,
                color: const Color(0xFF22C55E),
                build: () =>
                    const MoneyEntriesScreen(isExpense: false)),
          if (can('reports.view'))
            _Tile(
                key_: 'reports',
                label: 'Reports',
                icon: Icons.bar_chart_rounded,
                color: const Color(0xFFF59E0B),
                build: () => const ReportsScreen()),
        ],
      ),
      _Section(
        title: 'Team',
        accent: const Color(0xFF8B5CF6),
        items: [
          if (can('staff.manage'))
            _Tile(
                key_: 'staff',
                label: 'Staff',
                icon: Icons.group_rounded,
                color: const Color(0xFF8B5CF6),
                build: () => const StaffScreen()),
          if (can('role.manage'))
            _Tile(
                key_: 'roles',
                label: 'Roles',
                icon: Icons.admin_panel_settings_rounded,
                color: const Color(0xFFA855F7),
                build: () => const RolesScreen()),
          if (can('attendance.self'))
            _Tile(
                key_: 'attendance',
                label: 'Attendance',
                icon: Icons.badge_rounded,
                color: const Color(0xFFD946EF),
                build: () => const AttendanceScreen()),
          if (can('leave.request'))
            _Tile(
                key_: 'leaves',
                label: 'Leaves',
                icon: Icons.event_available_rounded,
                color: const Color(0xFFEC4899),
                build: () => const LeavesScreen()),
          if (can('branch.manage'))
            _Tile(
                key_: 'branches',
                label: 'Branches',
                icon: Icons.account_tree_rounded,
                color: const Color(0xFF6366F1),
                build: () => const BranchesScreen()),
          if (can('attendance.view_all'))
            _Tile(
                key_: 'activity',
                label: 'Activity Logs',
                icon: Icons.history_rounded,
                color: const Color(0xFFEF4444),
                build: () => const ActivityScreen()),
        ],
      ),
      _Section(
        title: 'System',
        accent: const Color(0xFF64748B),
        items: [
          _Tile(
              key_: 'settings',
              label: 'Settings',
              icon: Icons.settings_rounded,
              color: const Color(0xFF64748B),
              build: () => const ShopSettingsScreen()),
        ],
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      children: [
        const _Header(),
        const SizedBox(height: 18),
        for (final s in sections.where((s) => s.items.isNotEmpty)) ...[
          _SectionTitle(title: s.title, accent: s.accent),
          const SizedBox(height: 10),
          _Grid(items: s.items),
          const SizedBox(height: 18),
        ],
      ],
    );
  }
}

class _Section {
  final String title;
  final Color accent;
  final List<_Tile> items;
  _Section({required this.title, required this.accent, required this.items});
}

class _Tile {
  final String key_;
  final String label;
  final IconData icon;
  final Color color;
  final Widget Function() build;
  _Tile({
    required this.key_,
    required this.label,
    required this.icon,
    required this.color,
    required this.build,
  });
}

class _Header extends StatelessWidget {
  const _Header();
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Text(
          'Explore',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: VybixColors.primary.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(99),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt_rounded,
                  size: 14, color: VybixColors.primary),
              SizedBox(width: 4),
              Text(
                'Vybix',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: VybixColors.primary,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final Color accent;
  const _SectionTitle({required this.title, required this.accent});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: accent,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.6),
                blurRadius: 8,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w900,
            color: context.palette.muted,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }
}

class _Grid extends StatelessWidget {
  final List<_Tile> items;
  const _Grid({required this.items});
  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.95,
      ),
      itemBuilder: (_, i) => _TileCard(item: items[i]),
    );
  }
}

class _TileCard extends StatelessWidget {
  final _Tile item;
  const _TileCard({required this.item});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => Scaffold(
                backgroundColor: palette.bg,
                appBar: AppBar(
                  title: Text(item.label),
                  backgroundColor: palette.surface,
                  elevation: 0,
                ),
                body: SafeArea(child: item.build()),
              ),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border, width: 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: LinearGradient(
                    colors: [
                      item.color.withValues(alpha: 0.22),
                      item.color.withValues(alpha: 0.10),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Icon(item.icon, color: item.color, size: 22),
              ),
              const SizedBox(height: 8),
              Text(
                item.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
