import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import '../billing/new_bill_screen.dart';
import '../customers/mobile_customers_screen.dart';
import '../finance/money_entries_screen.dart';
import '../invoices/invoice_detail_screen.dart';
import '../invoices/invoices_api.dart';
import '../invoices/mobile_invoices_screen.dart';
import '../reports/reports_api.dart';
import '../reports/reports_screen.dart';
import '../shop_settings/shop_settings_api.dart' show myShopProvider;
import '../shop_settings/shop_settings_screen.dart';
import '../stock/mobile_stock_screen.dart';
import '../stock/stock_api.dart';

/// Mobile dashboard — story-feed edition.
///
/// Layout:
///   1. Compact top bar (logo • bell • avatar)
///   2. Time-aware hero — gradient changes with hour of day
///   3. Stories row — IG-style metric bubbles (revenue, profit, bills,
///      stock alerts, customers due) — horizontal scroll, big circles
///   4. Big "New bill" primary CTA + 3 small inline secondary actions
///   5. Today's timeline — chronological feed of bills
///   6. Watchlist — low-stock products + customers due
class MobileDashboard extends ConsumerStatefulWidget {
  const MobileDashboard({super.key});
  @override
  ConsumerState<MobileDashboard> createState() => _MobileDashboardState();
}

class _MobileDashboardState extends ConsumerState<MobileDashboard> {
  Future<void> _refresh() async {
    ref.invalidate(reportSummaryProvider('today'));
    ref.invalidate(reportSummaryProvider('yesterday'));
    ref.invalidate(salesByDayProvider('7d'));
    ref.invalidate(topProductsProvider('today'));
    ref.invalidate(dailyProfitProvider(null));
    ref.invalidate(invoicesListProvider(const InvoicesQuery()));
    ref.invalidate(stockListProvider(const StockListQuery()));
    ref.invalidate(myShopProvider);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      color: VybixColors.primary,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          // Stagger-fade each section in on first paint — gives the
          // dashboard a deliberate "reveal" rhythm instead of just
          // popping all at once.
          const _Stagger(delay: Duration.zero, child: _TopBar()),
          const SizedBox(height: 12),
          const _Stagger(
              delay: Duration(milliseconds: 60), child: _TimeAwareHero()),
          const SizedBox(height: 18),
          const _Stagger(
              delay: Duration(milliseconds: 140), child: _StoriesRow()),
          const SizedBox(height: 22),
          const _Stagger(
              delay: Duration(milliseconds: 200), child: _PrimaryCta()),
          const SizedBox(height: 12),
          const _Stagger(
              delay: Duration(milliseconds: 240),
              child: _SecondaryActions()),
          const SizedBox(height: 22),
          const _Stagger(
              delay: Duration(milliseconds: 300),
              child: _TimelineHeader()),
          const SizedBox(height: 8),
          const _Stagger(
              delay: Duration(milliseconds: 340), child: _Timeline()),
          const SizedBox(height: 22),
          const _Stagger(
              delay: Duration(milliseconds: 400),
              child: _WatchlistHeader()),
          const SizedBox(height: 8),
          const _Stagger(
              delay: Duration(milliseconds: 440), child: _Watchlist()),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/// Fade + slide-up entry for each dashboard section. One-shot — runs
/// only on first build, doesn't re-animate on data refresh.
class _Stagger extends StatefulWidget {
  final Duration delay;
  final Widget child;
  const _Stagger({required this.delay, required this.child});
  @override
  State<_Stagger> createState() => _StaggerState();
}

class _StaggerState extends State<_Stagger>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 540),
  );
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Opacity(
        opacity: fade.value,
        child: Transform.translate(
          offset: Offset(0, (1 - fade.value) * 18),
          child: widget.child,
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════
// TOP BAR — compact, stays out of the way
// ═════════════════════════════════════════════════════════════════
class _TopBar extends ConsumerWidget {
  const _TopBar();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final palette = context.palette;
    final name = auth is AuthSignedIn ? auth.user.name : 'V';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'V';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 0),
      child: Row(
        children: [
          // Brand pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: const LinearGradient(
                colors: [VybixColors.primary, VybixColors.accent],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: VybixColors.primary.withValues(alpha: 0.30),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.bolt_rounded,
                    size: 14, color: Colors.white),
                SizedBox(width: 4),
                Text(
                  'Vybix',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          // Notifications bell
          _CircleIconBtn(
            icon: Icons.notifications_outlined,
            onTap: () {},
          ),
          const SizedBox(width: 8),
          // Avatar → settings
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Settings')),
                  body: const ShopSettingsScreen(),
                ),
              ),
            ),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [VybixColors.primary, VybixColors.accent],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: palette.border, width: 2),
              ),
              alignment: Alignment.center,
              child: Text(
                initial,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleIconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _CircleIconBtn({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: palette.border),
          ),
          child: Icon(icon, size: 18),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════
// TIME-AWARE HERO — gradient changes by time of day
// ═════════════════════════════════════════════════════════════════
class _TimeAwareHero extends ConsumerWidget {
  const _TimeAwareHero();

  static (List<Color>, String, IconData) _moodForHour(int hour) {
    if (hour < 6) {
      return (
        const [Color(0xFF1E3A8A), Color(0xFF312E81), Color(0xFF6366F1)],
        'Late night',
        Icons.bedtime_rounded,
      );
    }
    if (hour < 11) {
      return (
        const [Color(0xFFF97316), Color(0xFFEC4899), Color(0xFF8B5CF6)],
        'Good morning',
        Icons.wb_sunny_rounded,
      );
    }
    if (hour < 16) {
      return (
        const [Color(0xFF06B6D4), Color(0xFF3B82F6), Color(0xFF6366F1)],
        'Good afternoon',
        Icons.cloud_rounded,
      );
    }
    if (hour < 19) {
      return (
        const [Color(0xFFF59E0B), Color(0xFFEF4444), Color(0xFFEC4899)],
        'Good evening',
        Icons.wb_twilight_rounded,
      );
    }
    return (
      const [Color(0xFF312E81), Color(0xFF6D28D9), Color(0xFF1E3A8A)],
      'Good evening',
      Icons.nights_stay_rounded,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final shopName = auth is AuthSignedIn
        ? (auth.user.shop?['name'] as String?) ?? 'your shop'
        : 'your shop';
    final firstName = auth is AuthSignedIn
        ? auth.user.name.split(' ').first
        : 'there';
    final hour = DateTime.now().hour;
    final (colors, greet, weatherIcon) = _moodForHour(hour);

    final today = ref.watch(reportSummaryProvider('today'));
    final yest = ref.watch(reportSummaryProvider('yesterday'));
    final spark = ref.watch(salesByDayProvider('7d'));

    final total = today.whenOrNull(data: (s) => s.sales.total) ?? 0;
    final yestTotal = yest.whenOrNull(data: (s) => s.sales.total) ?? 0;
    final delta = yestTotal > 0 ? ((total - yestTotal) / yestTotal) * 100 : null;
    final upish = (delta ?? 0) >= 0;

    final dateStr = DateFormat('EEEE, d MMMM').format(DateTime.now());

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Reports')),
              body: const ReportsScreen(),
            ),
          ),
        ),
        child: Container(
          // Wrapping the clip in a shadowed Container so the colored
          // glow renders outside the rounded mask.
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: colors.first.withValues(alpha: 0.45),
                blurRadius: 28,
                offset: const Offset(0, 14),
              ),
              BoxShadow(
                color: colors.last.withValues(alpha: 0.20),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            children: [
              // ── Cinematic mesh-gradient background ────────────
              // Base linear gradient (warmth) underneath three radial
              // light sources — the result reads like a soft mesh
              // gradient (à la Stripe / Apple). Cinematic depth with
              // zero image assets.
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: colors,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),
              ),
              // Top-right warm light
              Positioned(
                top: -60,
                right: -50,
                child: _GradientOrb(
                  size: 220,
                  color: colors.last.withValues(alpha: 0.55),
                ),
              ),
              // Top-left highlight
              Positioned(
                top: -40,
                left: -30,
                child: _GradientOrb(
                  size: 160,
                  color: Colors.white.withValues(alpha: 0.22),
                ),
              ),
              // Bottom-left mood orb
              Positioned(
                bottom: -70,
                left: -50,
                child: _GradientOrb(
                  size: 200,
                  color: colors.first.withValues(alpha: 0.55),
                ),
              ),
              // Bottom-right subtle accent
              Positioned(
                bottom: -40,
                right: -30,
                child: _GradientOrb(
                  size: 140,
                  color: Colors.white.withValues(alpha: 0.10),
                ),
              ),
              // Top sheen — light catching the card edge.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  height: 90,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.14),
                        Colors.white.withValues(alpha: 0),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),
              // Glassy bottom edge — slight darken so sparkline pops.
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  height: 90,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.18),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.fromLTRB(22, 18, 22, 20),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Greeting row
                  Row(
                    children: [
                      Icon(weatherIcon,
                          size: 16,
                          color:
                              Colors.white.withValues(alpha: 0.88)),
                      const SizedBox(width: 6),
                      Text(
                        '$greet, $firstName',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    shopName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                    ),
                  ),
                  Text(
                    dateStr,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.70),
                      fontWeight: FontWeight.w600,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 22),
                  // Revenue block
                  Row(
                    children: [
                      Text(
                        "TODAY'S REVENUE",
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontWeight: FontWeight.w900,
                          fontSize: 10.5,
                          letterSpacing: 1.4,
                        ),
                      ),
                      const Spacer(),
                      if (delta != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.20),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                upish
                                    ? Icons.trending_up_rounded
                                    : Icons.trending_down_rounded,
                                color: Colors.white,
                                size: 11,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '${delta.abs().toStringAsFixed(1)}% ${upish ? "up" : "down"}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  today.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: LinearProgressIndicator(
                        backgroundColor: Colors.white24,
                        color: Colors.white,
                      ),
                    ),
                    error: (_, _) => const Text(
                      '—',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w900),
                    ),
                    data: (s) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _AnimatedMoney(
                        value: s.sales.total,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 42,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1.0,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Sparkline strip
                  SizedBox(
                    height: 32,
                    child: spark.when(
                      loading: () => const SizedBox.shrink(),
                      error: (_, _) => const SizedBox.shrink(),
                      data: (rows) => CustomPaint(
                        painter: _Sparkline(
                          values: [for (final r in rows) r.total],
                          color: Colors.white,
                          fill: Colors.white.withValues(alpha: 0.20),
                        ),
                        size: Size.infinite,
                      ),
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

/// Counts up to [value] over 700ms with a bezier ease-out curve.
/// Used on the hero revenue + profit donut to give the dashboard a
/// satisfying "hello, you just earned this" feel on first paint.
class _AnimatedMoney extends StatefulWidget {
  final double value;
  final TextStyle style;
  const _AnimatedMoney({required this.value, required this.style});
  @override
  State<_AnimatedMoney> createState() => _AnimatedMoneyState();
}

class _AnimatedMoneyState extends State<_AnimatedMoney>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  double _from = 0;
  late double _to;

  @override
  void initState() {
    super.initState();
    _to = widget.value;
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
  }

  @override
  void didUpdateWidget(covariant _AnimatedMoney old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      _from = old.value;
      _to = widget.value;
      _c
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final t = Curves.easeOutCubic.transform(_c.value);
        final shown = _from + (_to - _from) * t;
        return Text(
          '₹${_money(shown)}',
          maxLines: 1,
          style: widget.style,
        );
      },
    );
  }
}

/// Decorative ring (hollow circle with soft white border) used as a
/// background detail on the primary CTA. Adds a tactile, premium feel.
class _RingDeco extends StatelessWidget {
  final double size;
  const _RingDeco({required this.size});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
          width: 1.5,
        ),
      ),
    );
  }
}

class _GradientOrb extends StatelessWidget {
  final double size;
  final Color color;
  const _GradientOrb({required this.size, required this.color});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

class _Sparkline extends CustomPainter {
  final List<double> values;
  final Color color;
  final Color fill;
  _Sparkline({required this.values, required this.color, required this.fill});
  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final maxV = values.reduce(math.max);
    final minV = values.reduce(math.min);
    final range = (maxV - minV).abs();
    final span = range == 0 ? 1 : range;
    final dx = size.width / math.max(1, values.length - 1);
    final pts = <Offset>[
      for (var i = 0; i < values.length; i++)
        Offset(i * dx, size.height - ((values[i] - minV) / span) * size.height),
    ];
    final fillPath = Path()..moveTo(0, size.height);
    for (final p in pts) {
      fillPath.lineTo(p.dx, p.dy);
    }
    fillPath.lineTo(size.width, size.height);
    fillPath.close();
    canvas.drawPath(fillPath, Paint()..color = fill);
    final stroke = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      stroke.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      stroke,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(pts.last, 3.6, Paint()..color = color);
    canvas.drawCircle(
      pts.last,
      6,
      Paint()..color = color.withValues(alpha: 0.30),
    );
  }

  @override
  bool shouldRepaint(_Sparkline old) =>
      old.values != values || old.color != color;
}

// ═════════════════════════════════════════════════════════════════
// STORIES ROW — IG-style metric bubbles
// ═════════════════════════════════════════════════════════════════
class _StoriesRow extends ConsumerWidget {
  const _StoriesRow();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(reportSummaryProvider('today'));
    final dp = ref.watch(dailyProfitProvider(null));
    final stockAsync = ref.watch(stockListProvider(const StockListQuery()));
    final invoicesAsync =
        ref.watch(invoicesListProvider(const InvoicesQuery()));

    final invoiceCount =
        today.whenOrNull(data: (s) => s.sales.invoiceCount) ?? 0;
    final pending = invoicesAsync.whenOrNull(
            data: (rows) => rows.where((i) => i.balance > 0).length) ??
        0;
    final lowStock = stockAsync.whenOrNull(
            data: (rows) =>
                rows.where((p) => p.inStock <= 2 && p.active).length) ??
        0;
    final custOwe =
        today.whenOrNull(data: (s) => s.outstanding.customersOwe) ?? 0;
    final netProfit = dp.whenOrNull(data: (p) => p.netProfit) ?? 0;
    final positive = netProfit >= 0;

    final stories = <_Story>[
      _Story(
        title: 'Bills',
        value: '$invoiceCount',
        icon: Icons.receipt_long_rounded,
        color: const Color(0xFF6366F1),
        push: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Invoices')),
                  body: const MobileInvoicesScreen(),
                ))),
      ),
      _Story(
        title: positive ? 'Profit' : 'Loss',
        value: '₹${_compactMoney(netProfit.abs())}',
        icon: positive
            ? Icons.trending_up_rounded
            : Icons.trending_down_rounded,
        color: positive
            ? const Color(0xFF22C55E)
            : const Color(0xFFEF4444),
        push: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Reports')),
                  body: const ReportsScreen(),
                ))),
      ),
      _Story(
        title: 'Pending',
        value: '$pending',
        icon: Icons.hourglass_bottom_rounded,
        color: const Color(0xFFF59E0B),
        urgent: pending > 0,
        push: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Invoices')),
                  body: const MobileInvoicesScreen(),
                ))),
      ),
      _Story(
        title: 'Owed to you',
        value: '₹${_compactMoney(custOwe)}',
        icon: Icons.account_balance_wallet_rounded,
        color: const Color(0xFFEC4899),
        urgent: custOwe > 0,
        push: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Customers')),
                  body: const MobileCustomersScreen(),
                ))),
      ),
      _Story(
        title: 'Low stock',
        value: '$lowStock',
        icon: Icons.warning_amber_rounded,
        color: const Color(0xFFEF4444),
        urgent: lowStock > 0,
        push: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Stock')),
                  body: const MobileStockScreen(),
                ))),
      ),
    ];

    return SizedBox(
      height: 110,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: stories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) => _StoryBubble(story: stories[i]),
      ),
    );
  }
}

class _Story {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final bool urgent;
  final VoidCallback push;
  _Story({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.push,
    this.urgent = false,
  });
}

class _StoryBubble extends StatefulWidget {
  final _Story story;
  const _StoryBubble({required this.story});
  @override
  State<_StoryBubble> createState() => _StoryBubbleState();
}

class _StoryBubbleState extends State<_StoryBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void initState() {
    super.initState();
    if (widget.story.urgent) _spin.repeat();
  }

  @override
  void didUpdateWidget(covariant _StoryBubble old) {
    super.didUpdateWidget(old);
    if (widget.story.urgent && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!widget.story.urgent && _spin.isAnimating) {
      _spin.stop();
      _spin.reset();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final story = widget.story;
    final palette = context.palette;
    return GestureDetector(
      onTap: story.push,
      child: SizedBox(
        width: 78,
        child: Column(
          children: [
            // Gradient ring + center bubble
            SizedBox(
              width: 64,
              height: 64,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Animated ring — slowly rotates on urgent stories.
                  // Explicit 64x64 SizedBox so the gradient renders.
                  AnimatedBuilder(
                    animation: _spin,
                    builder: (_, _) => Transform.rotate(
                      angle: _spin.value * math.pi * 2,
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(
                            colors: story.urgent
                                ? [
                                    const Color(0xFFEF4444),
                                    const Color(0xFFF59E0B),
                                    const Color(0xFFEF4444),
                                  ]
                                : [
                                    story.color,
                                    story.color.withValues(alpha: 0.5),
                                    story.color,
                                  ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: story.color.withValues(
                                  alpha: story.urgent ? 0.50 : 0.30),
                              blurRadius: story.urgent ? 14 : 10,
                              spreadRadius: story.urgent ? 1 : 0,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Inner bg cutout — gives the ring its width.
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: palette.bg,
                    ),
                  ),
                  // Tinted icon plate.
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          story.color.withValues(alpha: 0.20),
                          story.color.withValues(alpha: 0.06),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child:
                        Icon(story.icon, color: story.color, size: 22),
                  ),
                  // Urgent corner badge.
                  if (story.urgent)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          shape: BoxShape.circle,
                          border:
                              Border.all(color: palette.bg, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                story.value,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            Text(
              story.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: palette.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════
// PRIMARY CTA — big "New bill" gradient button
// ═════════════════════════════════════════════════════════════════
class _PrimaryCta extends ConsumerWidget {
  const _PrimaryCta();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final canCreate = auth is AuthSignedIn &&
        auth.user.permissions.contains('invoice.create');
    if (!canCreate) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NewBillScreen()),
          ),
          child: Container(
            height: 68,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                // Layered shadows = 3D depth. The brand-colored one
                // gives the button a glow halo; the deep dark one
                // gives it weight; the subtle one is the contact shadow.
                BoxShadow(
                  color: VybixColors.primary.withValues(alpha: 0.50),
                  blurRadius: 24,
                  spreadRadius: 1,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: VybixColors.accent.withValues(alpha: 0.30),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: [
                  // Base gradient
                  Positioned.fill(
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xFF818CF8),
                            VybixColors.primary,
                            VybixColors.accent,
                          ],
                          stops: [0, 0.5, 1],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                    ),
                  ),
                  // Decorative concentric circles on the right —
                  // very subtle, gives the CTA a tactile feel.
                  Positioned(
                    right: -20,
                    top: -20,
                    child: _RingDeco(size: 110),
                  ),
                  Positioned(
                    right: 30,
                    top: -30,
                    child: _RingDeco(size: 70),
                  ),
                  // Top sheen highlight strip.
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 22,
                      decoration: BoxDecoration(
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
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color:
                                  Colors.white.withValues(alpha: 0.30),
                            ),
                          ),
                          child: const Icon(Icons.add_rounded,
                              color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            mainAxisAlignment:
                                MainAxisAlignment.center,
                            children: [
                              Text(
                                'CREATE NEW BILL',
                                style: TextStyle(
                                  color: Colors.white
                                      .withValues(alpha: 0.85),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.4,
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'Start a new sale',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color:
                                Colors.white.withValues(alpha: 0.22),
                            border: Border.all(
                              color:
                                  Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: 18),
                        ),
                      ],
                    ),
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

// ═════════════════════════════════════════════════════════════════
// SECONDARY ACTIONS — 3 inline pills
// ═════════════════════════════════════════════════════════════════
class _SecondaryActions extends ConsumerWidget {
  const _SecondaryActions();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Dashboard shortcuts are always visible — the destination
    // screens handle their own permission checks (showing an empty
    // state or 403 if the user lacks access). Filtering them here
    // hid the Stock + Customers chips for users whose role had
    // `*.view` granted via a different name (or as part of a bundle),
    // which is confusing on the home screen.
    final actions = <(String, IconData, Color, Widget Function())>[
      (
        'Stock',
        Icons.inventory_2_rounded,
        const Color(0xFF10B981),
        () => const MobileStockScreen()
      ),
      (
        'Customers',
        Icons.people_alt_rounded,
        const Color(0xFFEC4899),
        () => const MobileCustomersScreen()
      ),
      (
        'Expense',
        Icons.payments_rounded,
        const Color(0xFFF59E0B),
        () => const MoneyEntriesScreen(isExpense: true)
      ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (var i = 0; i < actions.length; i++) ...[
            Expanded(
              child: _SecondaryPill(
                label: actions[i].$1,
                icon: actions[i].$2,
                color: actions[i].$3,
                push: actions[i].$4,
              ),
            ),
            if (i < actions.length - 1) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _SecondaryPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final Widget Function() push;
  const _SecondaryPill({
    required this.label,
    required this.icon,
    required this.color,
    required this.push,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
              builder: (_) => Scaffold(
                    appBar: AppBar(title: Text(label)),
                    body: push(),
                  )),
        ),
        child: Container(
          // Icon-on-top vertical layout. Side-by-side was eating too
          // much width for longer labels like "Customers" + "Expense"
          // on 360-px-class phones — 9-char text at 12.5pt simply
          // didn't fit beside a 32-px icon plate.
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  gradient: LinearGradient(
                    colors: [
                      color.withValues(alpha: 0.30),
                      color.withValues(alpha: 0.12),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════
// TIMELINE — chronological feed of today's bills
// ═════════════════════════════════════════════════════════════════
class _TimelineHeader extends StatelessWidget {
  const _TimelineHeader();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 24,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: const LinearGradient(
                colors: [VybixColors.primary, VybixColors.accent],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            "Today's timeline",
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _Timeline extends ConsumerWidget {
  const _Timeline();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoicesAsync =
        ref.watch(invoicesListProvider(const InvoicesQuery()));
    final palette = context.palette;
    return invoicesAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (rows) {
        // Today's bills only.
        final now = DateTime.now();
        final start = DateTime(now.year, now.month, now.day);
        final today = rows
            .where((i) => i.issuedAt.isAfter(start))
            .take(6)
            .toList();
        if (today.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: palette.surface,
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(11),
                      color: VybixColors.primary.withValues(alpha: 0.14),
                    ),
                    child: const Icon(
                      Icons.coffee_rounded,
                      color: VybixColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Quiet so far. Your first bill of the day will appear here.',
                      style: TextStyle(
                        color: palette.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              for (var i = 0; i < today.length; i++)
                _TimelineRow(
                  invoice: today[i],
                  isFirst: i == 0,
                  isLast: i == today.length - 1,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TimelineRow extends StatelessWidget {
  final InvoiceSummary invoice;
  final bool isFirst;
  final bool isLast;
  const _TimelineRow({
    required this.invoice,
    required this.isFirst,
    required this.isLast,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = switch (invoice.status) {
      'PAID' => const Color(0xFF22C55E),
      'PARTIALLY_PAID' => const Color(0xFFF59E0B),
      'CANCELLED' => const Color(0xFF94A3B8),
      _ => const Color(0xFF06B6D4),
    };
    final time = DateFormat('HH:mm').format(invoice.issuedAt);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Time + connector line
          SizedBox(
            width: 56,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    time,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: palette.muted,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color:
                        isLast ? Colors.transparent : palette.border,
                  ),
                ),
              ],
            ),
          ),
          // Dot
          Padding(
            padding: const EdgeInsets.only(top: 12, right: 10),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.20),
                  ),
                ),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.50),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Card
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                  top: isFirst ? 0 : 4, bottom: isLast ? 0 : 8),
              child: Material(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => InvoiceDetailScreen(
                            invoiceId: invoice.id)),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                invoice.displayCustomer,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                invoice.invoiceNo,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: palette.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '₹${_money(invoice.total)}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: color,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════
// WATCHLIST — items needing attention
// ═════════════════════════════════════════════════════════════════
class _WatchlistHeader extends StatelessWidget {
  const _WatchlistHeader();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 24,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: const LinearGradient(
                colors: [Color(0xFFEF4444), Color(0xFFF59E0B)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Watchlist',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _Watchlist extends ConsumerWidget {
  const _Watchlist();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stockAsync = ref.watch(stockListProvider(const StockListQuery()));
    return stockAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (rows) {
        final low = rows
            .where((p) => p.inStock <= 2 && p.active)
            .take(5)
            .toList();
        if (low.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: const Color(0xFF22C55E).withValues(alpha: 0.10),
                border: Border.all(
                    color:
                        const Color(0xFF22C55E).withValues(alpha: 0.30)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(11),
                      color: const Color(0xFF22C55E)
                          .withValues(alpha: 0.20),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF22C55E),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'All clear — no products are running low.',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              for (final p in low) ...[
                _WatchRow(product: p),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _WatchRow extends StatelessWidget {
  final StockProduct product;
  const _WatchRow({required this.product});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final out = product.inStock <= 0;
    final color = out
        ? const Color(0xFFEF4444)
        : const Color(0xFFF59E0B);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {},
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.30)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  color: color.withValues(alpha: 0.18),
                ),
                child: Icon(Icons.warning_amber_rounded,
                    color: color, size: 18),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      out
                          ? 'Out of stock'
                          : '${product.inStock} left in stock',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: palette.muted),
            ],
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════
// HELPERS
// ═════════════════════════════════════════════════════════════════
String _money(num v) =>
    NumberFormat.decimalPattern('en_IN').format(v.round());

/// "₹1,23,456" → "1.2L", etc. — used for tight bubbles where the full
/// number wouldn't fit.
String _compactMoney(num v) {
  final n = v.abs();
  if (n >= 10000000) return '${(n / 10000000).toStringAsFixed(1)}Cr';
  if (n >= 100000) return '${(n / 100000).toStringAsFixed(1)}L';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
  return n.round().toString();
}
