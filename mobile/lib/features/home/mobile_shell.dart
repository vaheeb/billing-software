import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import '../billing/new_bill_screen.dart';
import '../customers/mobile_customers_screen.dart';
import '../invoices/mobile_invoices_screen.dart';
import '../shop_settings/shop_settings_api.dart'
    show MyShopBundle, myShopProvider;
import '../trial/trial_state.dart';
import '../trial/trial_widgets.dart';
import 'mobile_dashboard.dart';
import 'mobile_more_screen.dart';

/// New mobile-first shell.
///
/// 5-slot floating glass bottom nav:
///   Home · Sales · ➕ (New Bill) · People · More
///
/// Center "+" is a raised pill FAB — opens the New Bill flow as a
/// pushed route (not a tab), which keeps the back-stack clean and
/// matches what mobile users expect.
class MobileShell extends ConsumerStatefulWidget {
  const MobileShell({super.key});
  @override
  ConsumerState<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends ConsumerState<MobileShell> {
  // 0 = Home, 1 = Sales, 2 = (FAB), 3 = People, 4 = More.
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    // ── Trial enforcement ─────────────────────────────────────
    ref.listen<AsyncValue<MyShopBundle>>(myShopProvider, (prev, next) {
      next.whenData((bundle) {
        ref
            .read(trialControllerProvider.notifier)
            .updateFromBundle(bundle);
      });
    });
    final trial = ref.watch(trialControllerProvider);
    if (trial.phase() == TrialPhase.trialExpired) {
      return const TrialExpiredBlock();
    }

    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final perms =
        auth is AuthSignedIn ? auth.user.permissions : const <String>[];

    // Build the 4 visible tab pages (slot 2 is the FAB).
    // Build the tab pages once, then drive visibility with IndexedStack
    // so each screen keeps its scroll position, search text, fetched
    // data, etc. across tab switches. Without this, every tap rebuilt
    // the active screen from scratch — heavy enough on slow phones to
    // freeze the UI mid-animation.
    final pages = <Widget>[
      const MobileDashboard(),
      perms.contains('invoice.view')
          ? const MobileInvoicesScreen()
          : const _NoAccess(label: 'Invoices'),
      const SizedBox.shrink(), // FAB slot — never visible
      perms.contains('customer.view')
          ? const MobileCustomersScreen()
          : const _NoAccess(label: 'Customers'),
      const MobileMoreScreen(),
    ];

    return TrialWarningGate(
      child: Scaffold(
        backgroundColor: palette.bg,
        // No traditional appbar — each tab paints its own header.
        body: Stack(
          children: [
            Column(
              children: [
                const TrialBanner(),
                Expanded(
                  // Pad the bottom so floating-nav + lifted FAB don't
                  // cover content.
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 96),
                    child: SafeArea(
                      top: false,
                      bottom: false,
                      child: IndexedStack(
                        index: _index == 2 ? 0 : _index,
                        children: pages,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _ModernBottomNav(
                index: _index,
                onTap: (i) {
                  if (i == 2) {
                    if (perms.contains('invoice.create')) {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const NewBillScreen(),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'You don\'t have permission to create bills.'),
                        ),
                      );
                    }
                  } else {
                    setState(() => _index = i);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoAccess extends StatelessWidget {
  final String label;
  const _NoAccess({required this.label});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded,
                  size: 40, color: context.palette.muted),
              const SizedBox(height: 10),
              Text(
                'No access to $label',
                style: TextStyle(
                  color: context.palette.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
}

/// ─── Bottom nav v2 — sliding gradient pill indicator ─────────
///
/// Solid bar (no glass blur) with a soft shadow. Behind the active
/// tab, an indigo→cyan gradient pill slides smoothly between tabs
/// using AnimatedAlign with an emphasised spring curve. The active
/// icon turns white; inactive icons stay muted. Labels are always
/// hidden on side tabs — clean & icon-driven.
///
/// The center "+" is its own raised hexagonal squircle that floats
/// above the bar with a deep brand glow. Distinct, premium, less
/// "default Material" feel.
class _ModernBottomNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _ModernBottomNav({required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // 5-slot bar; alignment values for the sliding pill — slot 2 is
    // the FAB so we never align the pill there.
    const aligns = <Alignment>[
      Alignment(-1.0, 0),
      Alignment(-0.5, 0),
      Alignment(0, 0), // FAB slot — pill hidden here
      Alignment(0.5, 0),
      Alignment(1.0, 0),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        child: SizedBox(
          height: 78, // taller — accommodates the floating FAB
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              // ── Bar background ────────────────────────────────
              Positioned.fill(
                top: 16,
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF12141C)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: palette.border),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: isDark ? 0.40 : 0.10),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                ),
              ),
              // ── Sliding gradient pill behind active tab ───────
              Positioned(
                left: 8,
                right: 8,
                bottom: 0,
                top: 16,
                child: LayoutBuilder(
                  builder: (context, c) {
                    // Each slot is 1/5 of the bar; pill is 56x52,
                    // centered within its slot. We hide it on the
                    // FAB slot.
                    final slot = c.maxWidth / 5;
                    final pillW = slot * 0.78;
                    return AnimatedAlign(
                      duration: const Duration(milliseconds: 380),
                      curve: Curves.easeOutBack,
                      alignment: aligns[index],
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 220),
                        opacity: index == 2 ? 0 : 1,
                        child: Container(
                          width: pillW,
                          height: 48,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            gradient: const LinearGradient(
                              colors: [
                                VybixColors.primary,
                                VybixColors.accent
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: VybixColors.primary
                                    .withValues(alpha: 0.40),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              // ── Tab buttons ──────────────────────────────────
              Positioned.fill(
                top: 16,
                child: Row(
                  children: [
                    Expanded(
                        child: _NavBtn(
                            active: index == 0,
                            icon: Icons.dashboard_rounded,
                            label: 'Home',
                            onTap: () => onTap(0))),
                    Expanded(
                        child: _NavBtn(
                            active: index == 1,
                            icon: Icons.receipt_long_rounded,
                            label: 'Sales',
                            onTap: () => onTap(1))),
                    const Expanded(child: SizedBox.shrink()),
                    Expanded(
                        child: _NavBtn(
                            active: index == 3,
                            icon: Icons.groups_rounded,
                            label: 'People',
                            onTap: () => onTap(3))),
                    Expanded(
                        child: _NavBtn(
                            active: index == 4,
                            icon: Icons.grid_view_rounded,
                            label: 'More',
                            onTap: () => onTap(4))),
                  ],
                ),
              ),
              // ── Floating squircle FAB ────────────────────────
              Positioned(
                top: -2,
                child: _CenterFab(onTap: () => onTap(2)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavBtn extends StatelessWidget {
  final bool active;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _NavBtn({
    required this.active,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = active ? Colors.white : palette.muted;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 62,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                scale: active ? 1.05 : 1.0,
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 220),
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                  letterSpacing: 0.3,
                ),
                child: Text(label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating squircle "new bill" button. Hexagon-ish rounded square
/// with a multi-stop gradient + outer glow ring + inner highlight,
/// raised above the bar. Tapping bounces it briefly.
class _CenterFab extends StatefulWidget {
  final VoidCallback onTap;
  const _CenterFab({required this.onTap});
  @override
  State<_CenterFab> createState() => _CenterFabState();
}

class _CenterFabState extends State<_CenterFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    lowerBound: 0,
    upperBound: 1,
    value: 0,
  );

  @override
  void dispose() {
    _c.stop();
    _c.dispose();
    super.dispose();
  }

  void _bounce() {
    // Fire the action immediately for snappy feel; the press
    // animation runs unawaited. mounted-checks avoid touching the
    // controller after dispose if the user navigated away.
    widget.onTap();
    if (!mounted) return;
    _c.forward(from: 0).then((_) {
      if (!mounted) return;
      _c.reverse();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scale = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(parent: _c, curve: Curves.easeOut),
    );
    return ScaleTransition(
      scale: scale,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Outer glow ring (subtle pulsing-like aura).
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: VybixColors.primary.withValues(alpha: 0.55),
                  blurRadius: 28,
                  spreadRadius: 1,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
          ),
          // The squircle itself.
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF818CF8),
                  VybixColors.primary,
                  VybixColors.accent,
                ],
                stops: [0, 0.5, 1],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.20),
                width: 1.5,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: _bounce,
                child: Stack(
                  children: [
                    // Inner highlight — gives that glassy 3D pop.
                    Positioned(
                      top: 4,
                      left: 6,
                      right: 6,
                      child: Container(
                        height: 14,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: LinearGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.30),
                              Colors.white.withValues(alpha: 0),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                    ),
                    const Center(
                      child: Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
