import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../../core/connectivity.dart';
import '../attendance/attendance_screen.dart';
import '../auth/auth_controller.dart';
import '../reports/reports_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../activity/activity_screen.dart';
import '../billing/new_bill_screen.dart';
import '../branches/branches_screen.dart';
import '../exchange/exchange_screen.dart';
import '../returns/returns_screen.dart';
import '../used_phone/used_phone_screen.dart';
import '../customers/customers_screen.dart';
import '../finance/money_entries_screen.dart';
import '../invoices/invoices_screen.dart';
import '../reports/reports_screen.dart';
import '../leaves/leaves_screen.dart';
import '../partners/partners_screen.dart';
import '../roles/roles_screen.dart';
import '../services/services_screen.dart';
import '../shop_settings/shop_settings_screen.dart';
import '../staff/staff_screen.dart';
import '../stock/stock_screen.dart';
import '../stock_audit/stock_audit_screen.dart';
import '../suppliers/suppliers_screen.dart';
import '../shop_settings/shop_settings_api.dart' show MyShopBundle, myShopProvider;
import '../trial/trial_state.dart';
import '../trial/trial_widgets.dart';

/// Selected nav item key. Lives outside _HomeScreenState so deeply-nested
/// widgets (e.g. Quick Action tiles on the dashboard) can switch screens
/// without an InheritedNotifier or callback prop drilling.
class SelectedNavKey extends Notifier<String> {
  @override
  String build() => 'dashboard';
  void set(String key) => state = key;
}

final selectedNavKeyProvider =
    NotifierProvider<SelectedNavKey, String>(SelectedNavKey.new);

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

/// Every possible nav destination. Visibility depends on user permissions.
/// Permission `null` = always visible.
///
/// `accent` is the per-item color used in the new sidebar — icon tint when
/// inactive (low-alpha), full color + glow when active. Each section has a
/// thematic family (sales = indigo/cyan, inventory = greens, finance = warm,
/// team = purples) so the sidebar reads at a glance.
class _NavItem {
  final String key;
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final String? permission;
  final String placeholderSub;
  final Color accent;
  const _NavItem({
    required this.key,
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.placeholderSub,
    required this.accent,
    this.permission,
  });
}

class _NavSection {
  final String? title;
  final List<_NavItem> items;
  /// Section accent — tints the section header dot/bar in the sidebar.
  final Color? accent;
  const _NavSection({required this.items, this.title, this.accent});
}

// ── Section accent palette ────────────────────────────────────
// Picked to read well on both light and dark backgrounds.
const _accentSales     = Color(0xFF6366F1); // indigo
const _accentInventory = Color(0xFF10B981); // emerald
const _accentFinance   = Color(0xFFF59E0B); // amber
const _accentTeam      = Color(0xFF8B5CF6); // violet
const _accentSystem    = Color(0xFF64748B); // slate
const _accentDashboard = Color(0xFF06B6D4); // cyan

const _navSections = <_NavSection>[
  _NavSection(items: [
    _NavItem(
      key: 'dashboard',
      label: 'Dashboard',
      icon: Icons.dashboard_outlined,
      activeIcon: Icons.dashboard,
      permission: 'dashboard.view',
      placeholderSub: '',
      accent: _accentDashboard,
    ),
  ]),
  _NavSection(title: 'Sales', accent: _accentSales, items: [
    _NavItem(
      key: 'new_bill',
      label: 'New Bill',
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long,
      permission: 'invoice.create',
      placeholderSub: 'Create a new GST invoice with IMEI tracking & thermal print.',
      accent: Color(0xFF6366F1),
    ),
    _NavItem(
      key: 'invoices',
      label: 'Invoices',
      icon: Icons.list_alt_outlined,
      activeIcon: Icons.list_alt,
      permission: 'invoice.view',
      placeholderSub: 'Browse, search and reprint every invoice from your branches.',
      accent: Color(0xFF7C3AED),
    ),
    _NavItem(
      key: 'customers',
      label: 'Customers',
      icon: Icons.people_outline,
      activeIcon: Icons.people,
      permission: 'customer.view',
      placeholderSub: 'Customer directory with purchase history and balances.',
      accent: Color(0xFFEC4899),
    ),
    _NavItem(
      key: 'exchange',
      label: 'Exchange',
      icon: Icons.swap_horiz_outlined,
      activeIcon: Icons.swap_horiz,
      permission: 'exchange.view',
      placeholderSub: 'Phone exchange flow — take in, value, and sell second-hand stock.',
      accent: Color(0xFF06B6D4),
    ),
    _NavItem(
      key: 'returns',
      label: 'Sales Returns',
      icon: Icons.assignment_return_outlined,
      activeIcon: Icons.assignment_return,
      permission: 'return.view',
      placeholderSub: 'Take items back from customers, refund, and restock.',
      accent: Color(0xFFEF4444),
    ),
    _NavItem(
      key: 'used_phone',
      label: 'Used Phone Buy',
      icon: Icons.smartphone_outlined,
      activeIcon: Icons.smartphone,
      permission: 'usedphone.view',
      placeholderSub:
          'Buy second-hand phones — pay full now, partial, or after resale.',
      accent: Color(0xFF14B8A6),
    ),
    _NavItem(
      key: 'services',
      label: 'Service & Repair',
      icon: Icons.build_outlined,
      activeIcon: Icons.build,
      permission: 'service.view',
      placeholderSub:
          'Track devices received for repair — issue, diagnosis, return time.',
      accent: Color(0xFF0EA5E9),
    ),
  ]),
  _NavSection(title: 'Inventory', accent: _accentInventory, items: [
    _NavItem(
      key: 'stock',
      label: 'Stock',
      icon: Icons.inventory_2_outlined,
      activeIcon: Icons.inventory_2,
      permission: 'product.view',
      placeholderSub: 'Products, IMEI-tagged phones, and non-serialized accessories.',
      accent: Color(0xFF10B981),
    ),
    _NavItem(
      key: 'stock_audit',
      label: 'Stock Attendance',
      icon: Icons.fact_check_outlined,
      activeIcon: Icons.fact_check,
      permission: 'stock.audit',
      placeholderSub:
          'Daily roll-call for every IMEI/serial device so nothing goes missing.',
      accent: Color(0xFF22C55E),
    ),
    _NavItem(
      key: 'barcodes',
      label: 'Barcodes',
      icon: Icons.qr_code_2_outlined,
      activeIcon: Icons.qr_code_2,
      permission: 'product.view',
      placeholderSub: 'Scan barcodes from camera/USB, or print new barcode labels.',
      accent: Color(0xFF14B8A6),
    ),
    _NavItem(
      key: 'partners',
      label: 'Partner Network',
      icon: Icons.handshake_outlined,
      activeIcon: Icons.handshake,
      permission: 'partners.view',
      placeholderSub:
          'View trusted partner shops\' stock — read-only, wholesale prices only.',
      accent: Color(0xFF84CC16),
    ),
  ]),
  _NavSection(title: 'Finance', accent: _accentFinance, items: [
    _NavItem(
      key: 'suppliers',
      label: 'Suppliers',
      icon: Icons.local_shipping_outlined,
      activeIcon: Icons.local_shipping,
      permission: 'supplier.view',
      placeholderSub:
          'Track wholesale suppliers, purchases, pending payments.',
      accent: Color(0xFFF97316),
    ),
    _NavItem(
      key: 'expenses',
      label: 'Expenses',
      icon: Icons.payments_outlined,
      activeIcon: Icons.payments,
      permission: 'expense.view',
      placeholderSub: 'Track rent, salaries, electricity and purchase costs.',
      accent: Color(0xFFEF4444),
    ),
    _NavItem(
      key: 'income',
      label: 'Income',
      icon: Icons.savings_outlined,
      activeIcon: Icons.savings,
      permission: 'income.view',
      placeholderSub: 'Non-sales income — repair charges, service fees, etc.',
      accent: Color(0xFF22C55E),
    ),
    _NavItem(
      key: 'reports',
      label: 'Reports',
      icon: Icons.bar_chart_outlined,
      activeIcon: Icons.bar_chart,
      permission: 'reports.view',
      placeholderSub: 'Profit/loss, top products, GST summary, and more.',
      accent: Color(0xFFF59E0B),
    ),
  ]),
  _NavSection(title: 'Team', accent: _accentTeam, items: [
    _NavItem(
      key: 'staff',
      label: 'Staff',
      icon: Icons.group_outlined,
      activeIcon: Icons.group,
      permission: 'staff.manage',
      placeholderSub: 'Invite staff, assign roles, disable access when needed.',
      accent: Color(0xFF8B5CF6),
    ),
    _NavItem(
      key: 'roles',
      label: 'Roles & Permissions',
      icon: Icons.admin_panel_settings_outlined,
      activeIcon: Icons.admin_panel_settings,
      permission: 'role.manage',
      placeholderSub:
          'Create custom roles and choose exactly what each role can do.',
      accent: Color(0xFFA855F7),
    ),
    _NavItem(
      key: 'attendance',
      label: 'Attendance',
      icon: Icons.badge_outlined,
      activeIcon: Icons.badge,
      permission: 'attendance.self',
      placeholderSub: 'Check-in, check-out with location. View team attendance.',
      accent: Color(0xFFD946EF),
    ),
    _NavItem(
      key: 'leaves',
      label: 'Leave Requests',
      icon: Icons.event_available_outlined,
      activeIcon: Icons.event_available,
      permission: 'leave.request',
      placeholderSub:
          'Request leave. Owners approve or reject pending requests.',
      accent: Color(0xFFEC4899),
    ),
    _NavItem(
      key: 'branches',
      label: 'Branches',
      icon: Icons.account_tree_outlined,
      activeIcon: Icons.account_tree,
      permission: 'branch.manage',
      placeholderSub: 'Add and manage multiple branches of your shop.',
      accent: Color(0xFF6366F1),
    ),
    _NavItem(
      key: 'activity',
      label: 'Activity Logs',
      icon: Icons.history_rounded,
      activeIcon: Icons.history_toggle_off_rounded,
      permission: 'attendance.view_all',
      placeholderSub:
          'Voided bills, unusual discounts, stock mismatches and per-staff actions.',
      accent: Color(0xFFEF4444),
    ),
  ]),
  _NavSection(title: 'System', accent: _accentSystem, items: [
    _NavItem(
      key: 'settings',
      label: 'Settings',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings,
      // No permission — every shop user can reach Settings for profile + password.
      // Shop-wide editing (name, logo, GSTIN) is gated inside the screen via settings.manage.
      permission: null,
      placeholderSub: 'Your profile, shop info, and preferences.',
      accent: Color(0xFF64748B),
    ),
  ]),
];

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// Returns only the sections/items visible to the signed-in user.
  List<_NavSection> _visibleSections(List<String> perms) {
    final has = perms.toSet();
    final result = <_NavSection>[];
    for (final s in _navSections) {
      final items = s.items
          .where((i) => i.permission == null || has.contains(i.permission))
          .toList();
      if (items.isNotEmpty) {
        result.add(_NavSection(title: s.title, items: items));
      }
    }
    return result;
  }

  List<_NavItem> _flatten(List<_NavSection> sections) =>
      [for (final s in sections) ...s.items];

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final perms = auth is AuthSignedIn ? auth.user.permissions : const <String>[];

    final sections = _visibleSections(perms);
    final flat = _flatten(sections);

    final selectedKey = ref.watch(selectedNavKeyProvider);
    // Pick fallback selected if current one isn't visible to this user.
    final selected = flat.any((i) => i.key == selectedKey)
        ? selectedKey
        : (flat.isNotEmpty ? flat.first.key : 'dashboard');

    final current = flat.firstWhere(
      (i) => i.key == selected,
      orElse: () => _navSections.first.items.first,
    );

    void select(String k) =>
        ref.read(selectedNavKeyProvider.notifier).set(k);

    // ── Trial enforcement ─────────────────────────────────────
    // Every successful /my-shop fetch updates the trial cache (offline-
    // safe). If the cache resolves to TrialPhase.trialExpired, the
    // entire shell is replaced by a full-screen block.
    ref.listen<AsyncValue<MyShopBundle>>(myShopProvider, (prev, next) {
      next.whenData((bundle) {
        ref.read(trialControllerProvider.notifier).updateFromBundle(bundle);
      });
    });
    final trial = ref.watch(trialControllerProvider);
    if (trial.phase() == TrialPhase.trialExpired) {
      return const TrialExpiredBlock();
    }

    return TrialWarningGate(
      child: Scaffold(
        backgroundColor: palette.bg,
        body: Column(
          children: [
            // Slim trial banner — auto-hides on paid plans.
            const TrialBanner(),
            Expanded(
              child: SafeArea(
                top: false,
                child: isWide
                    ? Row(
                        children: [
                          _Sidebar(
                            sections: sections,
                            selectedKey: selected,
                            onSelect: select,
                          ),
                          const VerticalDivider(width: 1),
                          Expanded(child: _MainContent(item: current)),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(child: _MainContent(item: current)),
                          _BottomNav(
                            items: flat.take(5).toList(),
                            selectedKey: selected,
                            onSelect: select,
                          ),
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

/// ─── Sidebar ────────────────────────────────────────────────────────
/// Modern colored sidebar.
///
/// Visual stack (top → bottom):
///   • Vertical gradient background that subtly shifts with theme mode.
///   • Glassy "shop card" header with gradient border + branch chip.
///   • Section header with a 4-px colored bar + accent dot.
///   • Nav tiles where each item has its own accent color: tinted icon
///     square always visible, and on the active tile a full gradient
///     pill + glow + thin left accent bar + chevron.
///   • Footer card showing the signed-in user as a gradient-ringed
///     avatar with role chip and logout button.
class _Sidebar extends ConsumerWidget {
  final List<_NavSection> sections;
  final String selectedKey;
  final ValueChanged<String> onSelect;

  const _Sidebar({
    required this.sections,
    required this.selectedKey,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = ref.watch(authControllerProvider);
    final user = auth is AuthSignedIn ? auth.user : null;
    final shopName = (user?.shop?['name'] as String?) ?? 'SmartInvoice';
    final shopLogo = absoluteUrl(user?.shop?['logoUrl'] as String?);
    final branchName = user?.branch?['name'] as String?;
    final shopType = user?.shop?['shopType'] as String?;

    return Container(
      width: 272,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [
                  Color(0xFF0F172A),
                  Color(0xFF111827),
                  Color(0xFF0B1120),
                ]
              : const [
                  Color(0xFFFFFFFF),
                  Color(0xFFF8FAFC),
                  Color(0xFFF1F5F9),
                ],
        ),
        border: Border(right: BorderSide(color: palette.border, width: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Shop card header ────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
            child: _ShopHeaderCard(
              name: shopName,
              logoUrl: shopLogo,
              branchName: branchName,
              shopType: shopType,
              isDark: isDark,
            ),
          ),
          // ── Nav list ────────────────────────────────────────
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
              children: [
                for (int s = 0; s < sections.length; s++) ...[
                  if (sections[s].title != null)
                    _SectionHeader(
                      title: sections[s].title!,
                      accent: sections[s].accent ?? VybixColors.primary,
                      topPad: s == 0 ? 4.0 : 16.0,
                    ),
                  for (final item in sections[s].items)
                    _SidebarTile(
                      item: item,
                      active: item.key == selectedKey,
                      onTap: () => onSelect(item.key),
                      isDark: isDark,
                    ),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
          // ── User footer card ────────────────────────────────
          Consumer(builder: (context, ref, _) {
            final auth = ref.watch(authControllerProvider);
            final user = auth is AuthSignedIn ? auth.user : null;
            return _UserFooterCard(
              name: user?.name ?? '—',
              role: user?.roleLabel ?? '',
              isDark: isDark,
              onLogout: () =>
                  ref.read(authControllerProvider.notifier).logout(),
            );
          }),
        ],
      ),
    );
  }
}

/// Glassy shop card with gradient border and a colored branch chip.
class _ShopHeaderCard extends StatelessWidget {
  final String name;
  final String? logoUrl;
  final String? branchName;
  final String? shopType;
  final bool isDark;
  const _ShopHeaderCard({
    required this.name,
    required this.logoUrl,
    required this.branchName,
    required this.shopType,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final typeAccent = switch (shopType) {
      'MOBILE' => const Color(0xFF06B6D4),
      'COMPUTER' => const Color(0xFFA855F7),
      _ => VybixColors.primary,
    };
    return Container(
      padding: const EdgeInsets.all(1.2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF6366F1),
            Color(0xFF8B5CF6),
            Color(0xFF06B6D4),
          ],
        ),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF111827)
              : Colors.white,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _ShopLogoBadge(logoUrl: logoUrl, fallbackName: name),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(name,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                          overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('SmartInvoice',
                          style: TextStyle(
                            fontSize: 9.5,
                            letterSpacing: 1.4,
                            fontWeight: FontWeight.w700,
                            color: palette.muted,
                          )),
                    ],
                  ),
                ),
              ],
            ),
            if (branchName != null) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: typeAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: typeAccent.withValues(alpha: 0.25),
                    width: 0.6,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.location_on_outlined,
                        size: 12, color: typeAccent),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(branchName!,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: typeAccent,
                          )),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Section header with a 3-px colored vertical bar + dot + label.
class _SectionHeader extends StatelessWidget {
  final String title;
  final Color accent;
  final double topPad;
  const _SectionHeader({
    required this.title,
    required this.accent,
    this.topPad = 0,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, topPad, 14, 6),
      child: Row(
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: accent,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.6),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: palette.muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Colorful sidebar tile.
///
/// Inactive: low-tint icon square in the item's accent + neutral label.
/// Active:   gradient pill background, white icon on accent square with
///           glow, bold colored label, thin left accent bar, chevron.
class _SidebarTile extends StatefulWidget {
  final _NavItem item;
  final bool active;
  final bool isDark;
  final VoidCallback onTap;
  const _SidebarTile({
    required this.item,
    required this.active,
    required this.onTap,
    required this.isDark,
  });

  @override
  State<_SidebarTile> createState() => _SidebarTileState();
}

class _SidebarTileState extends State<_SidebarTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final accent = widget.item.accent;
    final active = widget.active;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: active
              ? LinearGradient(
                  colors: [
                    accent.withValues(alpha: widget.isDark ? 0.22 : 0.12),
                    accent.withValues(alpha: widget.isDark ? 0.10 : 0.04),
                  ],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                )
              : null,
          color: !active && _hover
              ? (widget.isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.025))
              : null,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.18),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: widget.onTap,
            child: Stack(
              children: [
                // Left accent bar (only when active).
                if (active)
                  Positioned(
                    left: 0,
                    top: 8,
                    bottom: 8,
                    child: Container(
                      width: 3,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.7),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                  child: Row(
                    children: [
                      // Colored icon square — always shown, brighter when active.
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          gradient: active
                              ? LinearGradient(
                                  colors: [
                                    accent,
                                    Color.lerp(accent, Colors.white, 0.18)!,
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                )
                              : null,
                          color: active
                              ? null
                              : accent.withValues(
                                  alpha: widget.isDark ? 0.15 : 0.10),
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: active
                              ? [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.4),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          active ? widget.item.activeIcon : widget.item.icon,
                          size: 17,
                          color: active ? Colors.white : accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.item.label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: active
                                ? FontWeight.w700
                                : FontWeight.w500,
                            letterSpacing: active ? -0.1 : 0,
                            color: active
                                ? (widget.isDark
                                    ? Colors.white
                                    : const Color(0xFF111827))
                                : palette.muted,
                          ),
                        ),
                      ),
                      if (active)
                        Icon(Icons.chevron_right_rounded,
                            size: 18, color: accent),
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

/// Footer card: gradient-ringed avatar + name + role chip + logout.
class _UserFooterCard extends StatelessWidget {
  final String name;
  final String role;
  final bool isDark;
  final VoidCallback onLogout;
  const _UserFooterCard({
    required this.name,
    required this.role,
    required this.isDark,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.04)
              : Colors.black.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.border, width: 0.5),
        ),
        child: Row(
          children: [
            // Gradient ring around avatar
            Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF6366F1),
                    Color(0xFFEC4899),
                    Color(0xFFF59E0B),
                  ],
                ),
              ),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFF1F5F9),
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis),
                  if (role.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color:
                            VybixColors.primary.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(role,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: VybixColors.primary,
                          )),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Logout',
              icon: const Icon(Icons.logout_rounded, size: 18),
              color: palette.muted,
              onPressed: onLogout,
            ),
          ],
        ),
      ),
    );
  }
}

/// ─── Bottom nav ─────────────────────────────────────────────────────
class _BottomNav extends StatelessWidget {
  final List<_NavItem> items;
  final String selectedKey;
  final ValueChanged<String> onSelect;

  const _BottomNav({
    required this.items,
    required this.selectedKey,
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
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (final item in items)
              Expanded(
                child: InkWell(
                  onTap: () => onSelect(item.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.key == selectedKey
                              ? item.activeIcon
                              : item.icon,
                          size: 22,
                          color: item.key == selectedKey
                              ? VybixColors.primary
                              : palette.muted,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: item.key == selectedKey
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

/// ─── Main content ───────────────────────────────────────────────────
class _MainContent extends ConsumerWidget {
  final _NavItem item;
  const _MainContent({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        _TopBar(),
        Expanded(
          child: _bodyFor(item),
        ),
      ],
    );
  }
}

Widget _bodyFor(_NavItem item) {
  switch (item.key) {
    case 'dashboard':
      return const DashboardBody();
    case 'attendance':
      return const AttendanceScreen();
    case 'staff':
      return const StaffScreen();
    case 'leaves':
      return const LeavesScreen();
    case 'services':
      return const ServicesScreen();
    case 'stock_audit':
      return const StockAuditScreen();
    case 'partners':
      return const PartnersScreen();
    case 'suppliers':
      return const SuppliersScreen();
    case 'settings':
      return const ShopSettingsScreen();
    case 'new_bill':
      return const NewBillScreen();
    case 'invoices':
      return const InvoicesScreen();
    case 'customers':
      return const CustomersScreen();
    case 'stock':
      return const StockScreen();
    case 'expenses':
      return const MoneyEntriesScreen(isExpense: true);
    case 'income':
      return const MoneyEntriesScreen(isExpense: false);
    case 'reports':
      return const ReportsScreen();
    case 'roles':
      return const RolesScreen();
    case 'branches':
      return const BranchesScreen();
    case 'exchange':
      return const ExchangeScreen();
    case 'returns':
      return const ReturnsScreen();
    case 'used_phone':
      return const UsedPhoneScreen();
    case 'activity':
      return const ActivityScreen();
    default:
      return _PlaceholderBody(item: item);
  }
}

class _TopBar extends ConsumerWidget {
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
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Search products, customers, invoices…',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          _IconPill(icon: Icons.notifications_outlined, onTap: () {}),
          const SizedBox(width: 8),
          _IconPill(
            icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            tooltip: isDark ? 'Light mode' : 'Dark mode',
            onTap: () => ref.read(themeModeProvider.notifier).toggle(),
          ),
        ],
      ),
    );
  }
}

class _IconPill extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  const _IconPill({required this.icon, required this.onTap, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final btn = Container(
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.border),
      ),
      child: IconButton(
        icon: Icon(icon, size: 20),
        onPressed: onTap,
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: btn) : btn;
  }
}

/// ─── Dashboard ──────────────────────────────────────────────────────
class DashboardBody extends ConsumerWidget {
  const DashboardBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onlineAsync = ref.watch(onlineProvider);
    final isOnline = onlineAsync.maybeWhen(
      data: (v) => v,
      orElse: () => true, // assume online while loading
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isOnline) ...const [
            _OfflineBanner(),
            SizedBox(height: 12),
          ],
          _WelcomeBanner(isOnline: isOnline),
          const SizedBox(height: 16),
          const _DailyProfitBanner(),
          const SizedBox(height: 16),
          const _StatsRow(),
          const SizedBox(height: 24),
          const _ChartAndTopProducts(),
          const SizedBox(height: 24),
          const _QuickActions(),
          const SizedBox(height: 24),
          const _RecentInvoicesCard(),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/// Red warning banner above the dashboard when the device has no internet.
class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFEF4444);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: red.withValues(alpha: 0.14),
        border: Border.all(color: red.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: red.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(Icons.wifi_off_rounded,
                color: red, size: 18),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'You\'re offline',
                  style: TextStyle(
                    color: red,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Please connect to the internet. Your bills and changes will sync automatically when you\'re back online.',
                  style: TextStyle(fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ─── Daily profit summary ──────────────────────────────────
///
/// Branded banner on the Home dashboard showing **yesterday's** profit
/// figures (sales, COGS, expenses, refunds, net). Auto-renders once per
/// local day; the user can dismiss it with the X — that records the
/// dismissed date in SharedPreferences so it stays hidden until the next
/// calendar day rolls around (IST midnight).
class _DailyProfitBanner extends ConsumerStatefulWidget {
  const _DailyProfitBanner();
  @override
  ConsumerState<_DailyProfitBanner> createState() =>
      _DailyProfitBannerState();
}

class _DailyProfitBannerState
    extends ConsumerState<_DailyProfitBanner> {
  static const _kDismissedKey = 'daily_profit_dismissed_date';
  String? _dismissedDate;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _loadDismissed();
  }

  Future<void> _loadDismissed() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _dismissedDate = p.getString(_kDismissedKey);
      _ready = true;
    });
  }

  Future<void> _dismiss(String forDate) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kDismissedKey, forDate);
    if (!mounted) return;
    setState(() => _dismissedDate = forDate);
  }

  String get _yesterdayLocal {
    final d = DateTime.now().subtract(const Duration(days: 1));
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox.shrink();
    final auth = ref.watch(authControllerProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();
    final canSeeReports = auth.user.permissions.contains('reports.view');
    if (!canSeeReports) return const SizedBox.shrink();

    final yesterday = _yesterdayLocal;
    if (_dismissedDate == yesterday) return const SizedBox.shrink();

    final yDate =
        DateTime.now().subtract(const Duration(days: 1));
    final async = ref.watch(dailyProfitProvider(yDate));
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (p) {
        // Don't surface the banner on a day with zero activity — it
        // would just nag the owner. Only show when there were bills
        // OR expenses recorded yesterday.
        if (p.invoiceCount == 0 && p.expenseCount == 0) {
          return const SizedBox.shrink();
        }
        return _DailyProfitView(
          profit: p,
          onDismiss: () => _dismiss(yesterday),
        );
      },
    );
  }
}

class _DailyProfitView extends StatelessWidget {
  final DailyProfit profit;
  final VoidCallback onDismiss;
  const _DailyProfitView({required this.profit, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final positive = profit.netProfit >= 0;
    final headerGradient = positive
        ? const LinearGradient(
            colors: [Color(0xFF10B981), Color(0xFF06B6D4)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          )
        : const LinearGradient(
            colors: [Color(0xFFEF4444), Color(0xFFF59E0B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          );
    final dateFmt = DateFormat('EEE, d MMM').format(
        DateTime.parse('${profit.date}T00:00:00Z').toLocal());

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: headerGradient,
        boxShadow: [
          BoxShadow(
            color: (positive
                    ? const Color(0xFF10B981)
                    : const Color(0xFFEF4444))
                .withValues(alpha: 0.32),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      positive
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Yesterday\'s profit summary',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        Text(
                          dateFmt,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hide for today',
                    icon: const Icon(Icons.close,
                        color: Colors.white, size: 18),
                    onPressed: onDismiss,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    fmt.format(profit.netProfit),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      positive ? 'net profit' : 'net loss',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (_, c) {
                final wide = c.maxWidth > 540;
                final cells = [
                  _stat('Sales',
                      '${profit.invoiceCount} bill${profit.invoiceCount == 1 ? '' : 's'}',
                      fmt.format(profit.sales)),
                  _stat('Cost of goods', '', fmt.format(profit.cogs)),
                  _stat('Refunds',
                      '${profit.refundCount} return${profit.refundCount == 1 ? '' : 's'}',
                      fmt.format(profit.refunds)),
                  _stat('Expenses',
                      '${profit.expenseCount} entry${profit.expenseCount == 1 ? '' : 's'}',
                      fmt.format(profit.expenses)),
                ];
                if (wide) {
                  return Row(
                    children: [
                      for (var i = 0; i < cells.length; i++) ...[
                        Expanded(child: cells[i]),
                        if (i < cells.length - 1)
                          Container(
                            width: 1,
                            height: 40,
                            margin: const EdgeInsets.symmetric(
                                horizontal: 8),
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                      ],
                    ],
                  );
                }
                return Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children:
                      cells.map((c) => SizedBox(width: 160, child: c)).toList(),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String sub, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w900,
          ),
        ),
        if (sub.isNotEmpty)
          Text(
            sub,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

/// Welcome banner with gradient + live clock.
class _WelcomeBanner extends ConsumerStatefulWidget {
  final bool isOnline;
  const _WelcomeBanner({required this.isOnline});

  @override
  ConsumerState<_WelcomeBanner> createState() => _WelcomeBannerState();
}

class _WelcomeBannerState extends ConsumerState<_WelcomeBanner> {
  Timer? _tick;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final user = auth is AuthSignedIn ? auth.user : null;
    final firstName = (user?.name ?? '').split(' ').first;
    final shopName =
        (user?.shop?['name'] as String?) ?? (user?.branch?['name'] as String?);
    final shopLogo = absoluteUrl(user?.shop?['logoUrl'] as String?);
    final shopType = (user?.shop?['shopType'] as String?) ?? 'BOTH';
    final (:label, :icon) = _shopTypeLabel(shopType);
    final now = _now;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            VybixColors.primary,
            Color(0xFF7C3AED),
            VybixColors.accent,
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
                  '${_greeting()}${firstName.isNotEmpty ? ', $firstName' : ''} 👋',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  shopName != null
                      ? "Here's what's happening at $shopName today."
                      : "Here's a quick look at your shop today.",
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _BannerPill(
                        icon: Icons.calendar_today,
                        label: _formattedDate()),
                    _BannerPill(
                      icon: Icons.access_time,
                      // 12-hour clock with AM/PM (e.g. "1:08:42 PM")
                      label: DateFormat('h:mm:ss a').format(now),
                    ),
                    _BannerPill(icon: icon, label: label),
                    _BannerPill(
                      icon: widget.isOnline
                          ? Icons.wifi_tethering
                          : Icons.wifi_off_rounded,
                      label: widget.isOnline ? 'Online' : 'Offline',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // Shop logo (or fallback icon)
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border:
                  Border.all(color: Colors.white.withValues(alpha: 0.35)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: shopLogo != null
                ? Image.network(
                    shopLogo,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(
                        Icons.storefront,
                        color: Color(0xFF6366F1),
                        size: 36),
                  )
                : const Icon(Icons.storefront,
                    color: Color(0xFF6366F1), size: 36),
          ),
        ],
      ),
    );
  }

  static ({String label, IconData icon}) _shopTypeLabel(String t) {
    switch (t) {
      case 'MOBILE':
        return (label: 'Mobile Shop', icon: Icons.smartphone);
      case 'COMPUTER':
        return (label: 'Computer Shop', icon: Icons.laptop_mac);
      case 'BOTH':
      default:
        return (label: 'Mobile & Computer', icon: Icons.devices_other);
    }
  }

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  static String _formattedDate() {
    final d = DateTime.now();
    const months = [
      'Jan','Feb','Mar','Apr','May','Jun',
      'Jul','Aug','Sep','Oct','Nov','Dec'
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }
}

class _BannerPill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _BannerPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              )),
        ],
      ),
    );
  }
}

/// Stat cards — Wrap-based, no overflow possible
class _StatsRow extends StatelessWidget {
  const _StatsRow();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        // Pick card width based on container width
        final w = c.maxWidth;
        final cross = w > 1100 ? 4 : (w > 700 ? 2 : 1);
        final itemW = (w - (cross - 1) * 16) / cross;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _StatCard(
              width: itemW,
              label: "Today's Sales",
              value: '₹ 0',
              delta: '+0%',
              deltaUp: true,
              icon: Icons.trending_up,
              color: const Color(0xFF22C55E),
            ),
            _StatCard(
              width: itemW,
              label: 'Invoices',
              value: '0',
              delta: 'No bills yet',
              deltaUp: true,
              icon: Icons.receipt_long,
              color: VybixColors.primary,
            ),
            _StatCard(
              width: itemW,
              label: 'Stock Value',
              value: '₹ 0',
              delta: 'Empty',
              deltaUp: false,
              icon: Icons.inventory_2,
              color: const Color(0xFFF59E0B),
            ),
            _StatCard(
              width: itemW,
              label: 'Low Stock',
              value: '0',
              delta: 'All good',
              deltaUp: true,
              icon: Icons.warning_amber,
              color: const Color(0xFFEF4444),
            ),
          ],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  final double width;
  final String label;
  final String value;
  final String delta;
  final bool deltaUp;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.width,
    required this.label,
    required this.value,
    required this.delta,
    required this.deltaUp,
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 18),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (deltaUp
                              ? const Color(0xFF22C55E)
                              : const Color(0xFFEF4444))
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      delta,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: deltaUp
                            ? const Color(0xFF22C55E)
                            : const Color(0xFFEF4444),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(value,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  )),
              const SizedBox(height: 2),
              Text(label,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: palette.muted,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chart + Top Products — two column on wide, stacked on mobile
class _ChartAndTopProducts extends StatelessWidget {
  const _ChartAndTopProducts();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > 1000;
        final chart = const _SalesChartCard();
        final top = const _TopProductsCard();
        if (wide) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 3, child: chart),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: top),
              ],
            ),
          );
        }
        return Column(children: [chart, const SizedBox(height: 16), top]);
      },
    );
  }
}

/// Real sales-overview chart fed by `/reports/sales-by-day`.
///
/// Shows a line + area chart of total sales per day for the picked period
/// (7d / 30d / MTD). Y-axis auto-scales so small-shop numbers look fine and
/// big-shop numbers don't overflow the labels. Missing days are back-filled
/// with ₹0 so gaps in activity are visible instead of skewing the x-axis.
class _SalesChartCard extends ConsumerStatefulWidget {
  const _SalesChartCard();
  @override
  ConsumerState<_SalesChartCard> createState() => _SalesChartCardState();
}

class _SalesChartCardState extends ConsumerState<_SalesChartCard> {
  String _period = '7d'; // '7d' | '30d' | 'mtd'

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final async = ref.watch(salesByDayProvider(_period));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Sales Overview',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      switch (_period) {
                        '7d' => 'Last 7 days',
                        '30d' => 'Last 30 days',
                        'mtd' => 'This month',
                        _ => _period,
                      },
                      style:
                          TextStyle(fontSize: 12, color: palette.muted),
                    ),
                  ],
                ),
                _PeriodSwitcher(
                  value: _period,
                  onChange: (v) => setState(() => _period = v),
                ),
              ],
            ),
            const SizedBox(height: 16),
            async.when(
              loading: () => const SizedBox(
                height: 200,
                child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary),
                ),
              ),
              error: (e, _) => SizedBox(
                height: 200,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline,
                          size: 28, color: palette.muted),
                      const SizedBox(height: 6),
                      Text('Could not load sales',
                          style: TextStyle(
                              fontSize: 12, color: palette.muted)),
                    ],
                  ),
                ),
              ),
              data: (points) {
                final bucket = _bucketize(points, _period);
                return _SalesChartBody(bucket: bucket, period: _period);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Period switcher pill group (7d / 30d / MTD).
class _PeriodSwitcher extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChange;
  const _PeriodSwitcher({required this.value, required this.onChange});

  static const _options = <(String, String)>[
    ('7d', '7d'),
    ('30d', '30d'),
    ('mtd', 'Month'),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border, width: 0.6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in _options)
            InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: () => onChange(o.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: value == o.$1
                      ? VybixColors.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  o.$2,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color:
                        value == o.$1 ? Colors.white : palette.muted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One point in the normalised chart series.
class _ChartBucket {
  final DateTime day;
  final double total;
  final int count;
  const _ChartBucket(this.day, this.total, this.count);
}

/// Back-fill missing days in `points` with zeros so the x-axis has an evenly
/// spaced series for the chosen period.
List<_ChartBucket> _bucketize(List<SalesPoint> points, String period) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final int days;
  final DateTime from;
  switch (period) {
    case '7d':
      days = 7;
      from = today.subtract(const Duration(days: 6));
      break;
    case 'mtd':
      from = DateTime(today.year, today.month, 1);
      days = today.difference(from).inDays + 1;
      break;
    case '30d':
    default:
      days = 30;
      from = today.subtract(const Duration(days: 29));
  }

  // Index server points by "yyyy-MM-dd" for quick lookup.
  final byKey = <String, SalesPoint>{};
  for (final p in points) {
    final d = p.day;
    final k = '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    byKey[k] = p;
  }

  final out = <_ChartBucket>[];
  for (var i = 0; i < days; i++) {
    final d = from.add(Duration(days: i));
    final k = '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    final p = byKey[k];
    out.add(_ChartBucket(d, p?.total ?? 0, p?.count ?? 0));
  }
  return out;
}

/// Computes a "nice" axis max — next round number above the peak value so
/// the chart never clips and the grid lines fall on readable numbers.
double _niceAxisMax(double peak) {
  if (peak <= 0) return 1000;
  final magnitudes = [
    100, 500, 1000, 2500, 5000,
    10000, 25000, 50000, 100000, 250000,
    500000, 1000000, 2500000, 5000000, 10000000,
  ];
  for (final m in magnitudes) {
    if (peak <= m * 1.05) return m.toDouble();
  }
  // For very large amounts, round up to the next 2.5× of peak order.
  final log = (peak).toString().length;
  return (peak + (peak * 0.15)).ceilToDouble() +
      (1 * (log.toDouble()));
}

/// Compact numeric formatter for axis labels (₹12k / ₹2.5L / ₹1.2Cr).
String _shortRupees(double v) {
  if (v.abs() >= 1e7) return '₹${(v / 1e7).toStringAsFixed(v % 1e7 == 0 ? 0 : 1)}Cr';
  if (v.abs() >= 1e5) return '₹${(v / 1e5).toStringAsFixed(v % 1e5 == 0 ? 0 : 1)}L';
  if (v.abs() >= 1000) return '₹${(v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}k';
  return '₹${v.toStringAsFixed(0)}';
}

/// The chart itself + a small "total / invoices / best day" summary row
/// underneath.
class _SalesChartBody extends StatelessWidget {
  final List<_ChartBucket> bucket;
  final String period;
  const _SalesChartBody({required this.bucket, required this.period});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final compact =
        NumberFormat.compactCurrency(locale: 'en_IN', symbol: '₹');

    // Aggregates
    final total = bucket.fold<double>(0, (a, b) => a + b.total);
    final invoices = bucket.fold<int>(0, (a, b) => a + b.count);
    final peak = bucket.isEmpty
        ? 0.0
        : bucket.map((b) => b.total).reduce((a, b) => a > b ? a : b);
    final _ChartBucket? bestDay = bucket.isEmpty
        ? null
        : bucket.reduce((a, b) => a.total >= b.total ? a : b);

    if (total == 0) {
      return SizedBox(
        height: 200,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.show_chart, size: 32, color: palette.muted),
              const SizedBox(height: 6),
              Text(
                'No sales in this period',
                style: TextStyle(fontSize: 13, color: palette.muted),
              ),
              const SizedBox(height: 2),
              Text(
                'Create a bill from Sales → New Bill to see the chart fill in.',
                style:
                    TextStyle(fontSize: 11.5, color: palette.muted),
              ),
            ],
          ),
        ),
      );
    }

    final yMax = _niceAxisMax(peak);
    final yInterval = yMax / 4;

    // Choose how many x-axis labels to show based on bucket size so things
    // don't overlap on narrow cards.
    final labelEvery = switch (bucket.length) {
      <= 7 => 1,
      <= 14 => 2,
      <= 31 => 5,
      _ => 7,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Summary strip
        Row(
          children: [
            _sumCell('Total sales', compact.format(total),
                const Color(0xFF6366F1)),
            const SizedBox(width: 10),
            _sumCell('Invoices', '$invoices',
                const Color(0xFF06B6D4)),
            const SizedBox(width: 10),
            _sumCell(
              'Best day',
              bestDay == null
                  ? '—'
                  : DateFormat('d MMM').format(bestDay.day),
              const Color(0xFF22C55E),
              sub: bestDay == null
                  ? null
                  : compact.format(bestDay.total),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 200,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: yMax,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: yInterval,
                getDrawingHorizontalLine: (v) => FlLine(
                  color: palette.border,
                  strokeWidth: 1,
                  dashArray: const [4, 4],
                ),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: yInterval,
                    reservedSize: 44,
                    getTitlesWidget: (v, _) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(
                        _shortRupees(v),
                        style: TextStyle(
                          fontSize: 10,
                          color: palette.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    interval: 1,
                    getTitlesWidget: (v, _) {
                      final idx = v.toInt();
                      if (idx < 0 || idx >= bucket.length) {
                        return const SizedBox.shrink();
                      }
                      if (idx % labelEvery != 0 &&
                          idx != bucket.length - 1) {
                        return const SizedBox.shrink();
                      }
                      final d = bucket[idx].day;
                      final label = bucket.length <= 7
                          ? DateFormat('E').format(d)
                          : DateFormat('d MMM').format(d);
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(label,
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: palette.muted)),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) =>
                      VybixColors.primary.withValues(alpha: 0.95),
                  tooltipPadding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 6),
                  getTooltipItems: (spots) => spots
                      .map((s) => LineTooltipItem(
                            '${DateFormat('d MMM').format(bucket[s.x.toInt()].day)}\n${fmt.format(s.y)}',
                            const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700),
                          ))
                      .toList(),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  isCurved: true,
                  curveSmoothness: 0.3,
                  color: VybixColors.primary,
                  barWidth: 3,
                  dotData: FlDotData(
                    show: bucket.length <= 14,
                    getDotPainter: (spot, p, bar, i) =>
                        FlDotCirclePainter(
                      radius: 3.5,
                      color: VybixColors.primary,
                      strokeColor:
                          Theme.of(context).colorScheme.surface,
                      strokeWidth: 2,
                    ),
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        VybixColors.primary.withValues(alpha: 0.28),
                        VybixColors.primary.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                  spots: [
                    for (int i = 0; i < bucket.length; i++)
                      FlSpot(i.toDouble(), bucket[i].total),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _sumCell(String label, String value, Color color, {String? sub}) {
    return Expanded(
      child: Builder(builder: (context) {
        final palette = context.palette;
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: color.withValues(alpha: 0.22), width: 0.6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                    color: palette.muted,
                  )),
              const SizedBox(height: 4),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: color,
                    letterSpacing: -0.3,
                  )),
              if (sub != null)
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.muted,
                      fontWeight: FontWeight.w600,
                    )),
            ],
          ),
        );
      }),
    );
  }
}

class _TopProductsCard extends StatelessWidget {
  const _TopProductsCard();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final products = [
      _TopProduct('iPhone 15', '128 GB · Blue', 12, 35, const Color(0xFF6366F1)),
      _TopProduct('Galaxy S24', '256 GB · Black', 9, 28, const Color(0xFF22D3EE)),
      _TopProduct('Redmi Note 13', '128 GB · Green', 7, 20, const Color(0xFF22C55E)),
      _TopProduct('Realme Buds', 'Wireless', 5, 12, const Color(0xFFF59E0B)),
      _TopProduct('Fast Charger', '25W Type-C', 3, 5, const Color(0xFFEF4444)),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Top Selling',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
                Text('This week',
                    style:
                        TextStyle(fontSize: 12, color: palette.muted)),
              ],
            ),
            const SizedBox(height: 16),
            for (final p in products) ...[
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: p.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.smartphone,
                        color: p.color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            )),
                        const SizedBox(height: 2),
                        Text(p.sub,
                            style: TextStyle(
                                fontSize: 11.5, color: palette.muted)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${p.units} sold',
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('₹${p.revenue}k',
                          style: TextStyle(
                              fontSize: 11, color: palette.muted)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }
}

class _TopProduct {
  final String name;
  final String sub;
  final int units;
  final int revenue;
  final Color color;
  _TopProduct(this.name, this.sub, this.units, this.revenue, this.color);
}

/// Quick Actions — Wrap-based, no overflow.
/// Each tile is a shortcut that switches the main nav to a target screen.
/// Tiles are filtered by the user's permissions: a cashier won't see
/// "Add Phone" or "Reports" if those permissions aren't granted.
class _QuickActions extends ConsumerWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final perms = (auth is AuthSignedIn)
        ? auth.user.permissions.toSet()
        : const <String>{};

    // (label, icon, accent, target nav key, permission to show).
    const allActions = <_Action>[
      _Action('New Bill', Icons.receipt_long, VybixColors.primary,
          'new_bill', 'invoice.create'),
      _Action('Add Stock', Icons.smartphone, Color(0xFF22C55E),
          'stock', 'product.create'),
      _Action('Add Customer', Icons.person_add_alt, Color(0xFF8B5CF6),
          'customers', 'customer.view'),
      _Action('Scan Barcode', Icons.qr_code_scanner, Color(0xFFF59E0B),
          'barcodes', 'product.view'),
      _Action('Device Exchange', Icons.swap_horiz, Color(0xFF06B6D4),
          'exchange', 'exchange.create'),
      _Action('Record Expense', Icons.payments_outlined, Color(0xFFEF4444),
          'expenses', 'expense.create'),
      _Action('Reports', Icons.bar_chart, Color(0xFF6366F1),
          'reports', 'reports.view'),
      _Action('Service Job', Icons.build, Color(0xFF10B981),
          'services', 'service.create'),
    ];

    final actions =
        allActions.where((a) => perms.contains(a.permission)).toList();

    if (actions.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Quick Actions',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          final cross = w > 1100 ? 4 : (w > 800 ? 3 : (w > 520 ? 3 : 2));
          final itemW = (w - (cross - 1) * 14) / cross;
          return Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final a in actions)
                SizedBox(width: itemW, child: _ActionTile(action: a)),
            ],
          );
        }),
      ],
    );
  }
}

class _Action {
  final String label;
  final IconData icon;
  final Color color;
  final String targetKey;
  final String permission;
  const _Action(
    this.label,
    this.icon,
    this.color,
    this.targetKey,
    this.permission,
  );
}

class _ActionTile extends ConsumerWidget {
  final _Action action;
  const _ActionTile({required this.action});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          // Switch the main nav to the target screen.
          ref.read(selectedNavKeyProvider.notifier).set(action.targetKey);
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: action.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(action.icon, color: action.color, size: 22),
              ),
              const SizedBox(height: 14),
              Text(action.label,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

/// Recent Invoices card
class _RecentInvoicesCard extends StatelessWidget {
  const _RecentInvoicesCard();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rows = <_Inv>[
      _Inv('INV-001', 'Walk-in customer', 'iPhone 15 · 128GB', 82000, 'Paid',
          const Color(0xFF22C55E)),
      _Inv('INV-002', 'Arjun R.', 'Redmi Note 13', 18500, 'Paid',
          const Color(0xFF22C55E)),
      _Inv('INV-003', 'Priya S.', 'Charger + Case', 1250, 'Pending',
          const Color(0xFFF59E0B)),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Recent Invoices',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
                TextButton(onPressed: () {}, child: const Text('View all')),
              ],
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < rows.length; i++) ...[
              _InvoiceRow(row: rows[i]),
              if (i < rows.length - 1) Divider(color: palette.border, height: 1),
            ],
          ],
        ),
      ),
    );
  }
}

class _Inv {
  final String no;
  final String customer;
  final String item;
  final int amount;
  final String status;
  final Color statusColor;
  _Inv(this.no, this.customer, this.item, this.amount, this.status,
      this.statusColor);
}

class _InvoiceRow extends StatelessWidget {
  final _Inv row;
  const _InvoiceRow({required this.row});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: palette.surface2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.receipt_long,
                color: palette.muted, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.no,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(row.customer,
                    style: TextStyle(
                        fontSize: 12, color: palette.muted)),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(row.item,
                style: TextStyle(fontSize: 12.5, color: palette.muted),
                overflow: TextOverflow.ellipsis),
          ),
          Expanded(
            flex: 2,
            child: Text('₹ ${row.amount}',
                textAlign: TextAlign.right,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: row.statusColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(row.status,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: row.statusColor,
                )),
          ),
        ],
      ),
    );
  }
}

/// Circular/rounded shop logo badge. Falls back to first letter of name.
class _ShopLogoBadge extends StatelessWidget {
  final String? logoUrl;
  final String fallbackName;

  static const double size = 38;
  static const double radius = 11;

  const _ShopLogoBadge({
    required this.logoUrl,
    required this.fallbackName,
  });

  @override
  Widget build(BuildContext context) {
    final letter = fallbackName.isNotEmpty
        ? fallbackName.trim().substring(0, 1).toUpperCase()
        : '?';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: logoUrl == null
            ? const LinearGradient(
                colors: [VybixColors.primary, VybixColors.accent],
              )
            : null,
        color: logoUrl == null ? null : Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: logoUrl != null
          ? Image.network(
              logoUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Center(
                child: Text(letter,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    )),
              ),
            )
          : Center(
              child: Text(letter,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  )),
            ),
    );
  }
}

class _PlaceholderBody extends StatelessWidget {
  final _NavItem item;
  const _PlaceholderBody({required this.item});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [
                    VybixColors.primary,
                    VybixColors.accent,
                  ]),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: VybixColors.primary.withValues(alpha: 0.4),
                      blurRadius: 28,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Icon(item.activeIcon,
                    size: 40, color: Colors.white),
              ),
              const SizedBox(height: 18),
              Text(item.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  )),
              const SizedBox(height: 8),
              Text(
                item.placeholderSub.isEmpty
                    ? 'This screen is under construction.'
                    : item.placeholderSub,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13.5, height: 1.55, color: palette.muted),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: VybixColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text('Coming soon',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: VybixColors.primary,
                    )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
