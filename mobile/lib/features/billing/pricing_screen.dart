import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import 'billing_subscription_api.dart';

/// Public pricing screen — three tier cards + WhatsApp add-on row.
/// Honours per-shop offers (resolved server-side) so what the customer
/// sees IS what they'll pay.
class PricingScreen extends ConsumerStatefulWidget {
  const PricingScreen({super.key});
  @override
  ConsumerState<PricingScreen> createState() => _PricingScreenState();
}

class _PricingScreenState extends ConsumerState<PricingScreen> {
  BillingCycle _cycle = BillingCycle.annual;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final async = ref.watch(plansBundleProvider);
    return Scaffold(
      backgroundColor: palette.bg,
      appBar: AppBar(
        title: const Text('Plans & Pricing'),
        elevation: 0,
      ),
      body: async.when(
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
        data: (b) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
              horizontal: 28, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _Hook(),
              const SizedBox(height: 22),
              if (b.offer != null) _OfferBadge(offer: b.offer!),
              if (b.offer != null) const SizedBox(height: 14),
              _CycleToggle(
                cycle: _cycle,
                onChanged: (v) => setState(() => _cycle = v),
              ),
              const SizedBox(height: 22),
              LayoutBuilder(builder: (_, c) {
                final wide = c.maxWidth > 900;
                final cards = [
                  _PlanCard(
                    bundle: b,
                    plan: ShopPlan.growth,
                    cycle: _cycle,
                    badge: '⭐ Most Popular',
                    badgeTint: const Color(0xFF6366F1),
                    accent: const Color(0xFF6366F1),
                  ),
                  _PlanCard(
                    bundle: b,
                    plan: ShopPlan.business,
                    cycle: _cycle,
                    badge: '🔥 Best Value',
                    badgeTint: const Color(0xFF10B981),
                    accent: const Color(0xFF10B981),
                    highlight: true,
                  ),
                  _PlanCard(
                    bundle: b,
                    plan: ShopPlan.enterprise,
                    cycle: _cycle,
                    badge: 'Scale & Control',
                    badgeTint: const Color(0xFFEF4444),
                    accent: const Color(0xFFEF4444),
                  ),
                ];
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        Expanded(child: cards[i]),
                        if (i < cards.length - 1)
                          const SizedBox(width: 16),
                      ],
                    ],
                  );
                }
                return Column(
                  children: [
                    for (final c in cards) ...[
                      c,
                      const SizedBox(height: 14),
                    ],
                  ],
                );
              }),
              const SizedBox(height: 32),
              _WhatsAppAddonStrip(bundle: b, cycle: _cycle),
              const SizedBox(height: 28),
              _Footer(),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hook extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ShaderMask(
          shaderCallback: (b) => const LinearGradient(
            colors: [Color(0xFF6366F1), Color(0xFFEC4899)],
          ).createShader(b),
          child: const Text(
            'Stop staff fraud. Spot dead stock. Automate WhatsApp.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              color: Colors.white,
              height: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Vybix Smart Invoice — pricing for mobile & computer shops in Kerala.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            color: context.palette.muted,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(
              horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(999),
          ),
          child: const Text(
            '⚡ Early-user pricing — locked in forever, even if we raise prices',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFFF59E0B),
            ),
          ),
        ),
      ],
    );
  }
}

class _OfferBadge extends StatelessWidget {
  final ShopOffer offer;
  const _OfferBadge({required this.offer});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF22C55E), Color(0xFF06B6D4)],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.local_offer, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Special offer for your shop — ${offer.label}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                  ),
                ),
                if (offer.note != null && offer.note!.isNotEmpty)
                  Text(offer.note!,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 11.5,
                      )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CycleToggle extends StatelessWidget {
  final BillingCycle cycle;
  final ValueChanged<BillingCycle> onChanged;
  const _CycleToggle({required this.cycle, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget btn(BillingCycle v, String label, String? badge) {
      final on = v == cycle;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => onChanged(v),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              gradient: on
                  ? const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFFEC4899)],
                    )
                  : null,
              color: on ? null : palette.surface2,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(label,
                    style: TextStyle(
                      color: on ? Colors.white : palette.muted,
                      fontWeight: FontWeight.w800,
                    )),
                if (badge != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: on
                          ? Colors.white.withValues(alpha: 0.22)
                          : const Color(0xFF22C55E)
                              .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        color: on
                            ? Colors.white
                            : const Color(0xFF22C55E),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      width: 360,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          btn(BillingCycle.monthly, 'Monthly', null),
          const SizedBox(width: 4),
          btn(BillingCycle.annual, 'Annual', '3 MONTHS FREE'),
        ],
      ),
    );
  }
}

class _PlanCard extends ConsumerWidget {
  final PlansBundle bundle;
  final ShopPlan plan;
  final BillingCycle cycle;
  final String? badge;
  final Color badgeTint;
  final Color accent;
  final bool highlight;
  const _PlanCard({
    required this.bundle,
    required this.plan,
    required this.cycle,
    required this.badgeTint,
    required this.accent,
    this.badge,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final list = bundle.listPlanPrices[plan]![cycle]!;
    final resolved = bundle.resolvedPlanPrices[plan]![cycle]!;
    final hasDiscount = resolved < list;
    final isCurrent = bundle.currentShop?.plan == plan &&
        bundle.currentShop?.cycle == cycle &&
        bundle.currentShop?.subscriptionStatus == 'ACTIVE';

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: palette.surface,
        border: Border.all(
          color: highlight
              ? accent.withValues(alpha: 0.55)
              : palette.border,
          width: highlight ? 1.4 : 0.8,
        ),
        boxShadow: highlight
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.30),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge != null)
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: badgeTint.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(badge!,
                  style: TextStyle(
                    color: badgeTint,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  )),
            ),
          const SizedBox(height: 10),
          Text(plan.label,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
              )),
          const SizedBox(height: 2),
          Text(_subtitleFor(plan),
              style:
                  TextStyle(fontSize: 12, color: palette.muted)),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (hasDiscount)
                Padding(
                  padding: const EdgeInsets.only(right: 8, bottom: 6),
                  child: Text(
                    fmt.format(list),
                    style: TextStyle(
                      fontSize: 14,
                      color: palette.muted,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ),
              ShaderMask(
                shaderCallback: (b) => LinearGradient(
                  colors: [accent, accent.withValues(alpha: 0.6)],
                ).createShader(b),
                child: Text(
                  fmt.format(resolved),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  cycle == BillingCycle.annual ? ' / year' : ' / month',
                  style: TextStyle(
                      fontSize: 12, color: palette.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final f in _featuresFor(plan))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(Icons.check_circle,
                      size: 14, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(f,
                        style: const TextStyle(
                            fontSize: 12.5, height: 1.4)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: isCurrent
                  ? null
                  : () => _checkout(context, ref),
              style: FilledButton.styleFrom(
                backgroundColor: isCurrent ? palette.surface2 : accent,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(
                isCurrent ? 'Current plan' : 'Choose ${plan.label}',
                style: const TextStyle(
                    fontWeight: FontWeight.w900, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _subtitleFor(ShopPlan p) => switch (p) {
        ShopPlan.growth => 'Best for small shops getting online.',
        ShopPlan.business => 'Best for serious shop owners.',
        ShopPlan.enterprise => 'Best for multi-branch chains.',
      };

  List<String> _featuresFor(ShopPlan p) => switch (p) {
        ShopPlan.growth => [
            '2 users · 1 branch',
            'Cloud sync + nightly backups',
            'Customer management',
            'Barcode save + print',
            'Printer auto-routing',
            'GST module',
            'Invoice PDF / WhatsApp link / share',
          ],
        ShopPlan.business => [
            '5 users · 3 branches',
            'Everything in Growth',
            'Service & repair · Suppliers · Used phone',
            'Attendance + salary',
            '🔥 Smart alerts (4 fraud signals)',
            '📊 Advanced analytics (5 reports)',
            '📲 WhatsApp Basic — bundled FREE',
          ],
        ShopPlan.enterprise => [
            'Unlimited users · unlimited branches',
            'Everything in Business',
            'Central dashboard + branch comparison',
            'Stock transfer between branches',
            '📲 WhatsApp Pro — bundled FREE',
            'Full audit log export',
            'Priority support',
          ],
      };

  Future<void> _checkout(BuildContext context, WidgetRef ref) async {
    try {
      final res = await ref.read(billingApiProvider).checkout(
            plan: plan,
            cycle: cycle,
          );
      if (!context.mounted) return;
      ref.invalidate(plansBundleProvider);
      if (res.freeUpgrade) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Plan upgraded to ${plan.label} using your existing credit. 🎉'),
          behavior: SnackBarBehavior.floating,
        ));
      } else if (res.paymentUrl != null) {
        final ok = await launchUrl(
          Uri.parse(res.paymentUrl!),
          mode: LaunchMode.externalApplication,
        );
        if (!ok && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Payment URL: ${res.paymentUrl}'),
            duration: const Duration(seconds: 8),
          ));
        }
      }
    } on DioException catch (e) {
      if (!context.mounted) return;
      final data = e.response?.data;
      String msg = 'Checkout failed';
      if (data is Map && data['message'] is String) {
        msg = data['message'] as String;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    }
  }
}

class _WhatsAppAddonStrip extends StatelessWidget {
  final PlansBundle bundle;
  final BillingCycle cycle;
  const _WhatsAppAddonStrip(
      {required this.bundle, required this.cycle});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final tiers = const [
      (
        WhatsAppAddon.basic,
        '🟡 Basic',
        'Invoice + transactional messages',
        Color(0xFFF59E0B),
      ),
      (
        WhatsAppAddon.pro,
        '🟠 Pro',
        'Alerts + reminders + automation',
        Color(0xFFEC4899),
      ),
      (
        WhatsAppAddon.advanced,
        '🔴 Advanced',
        'Campaigns + segmentation + analytics',
        Color(0xFFEF4444),
      ),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color:
                      const Color(0xFF25D366).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.chat_bubble,
                    color: Color(0xFF25D366), size: 18),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('WhatsApp add-on (separate)',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    )),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Stack on top of any plan. Basic is bundled FREE with Business + Enterprise.',
            style: TextStyle(fontSize: 12.5, color: palette.muted),
          ),
          const SizedBox(height: 14),
          for (final t in tiers)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 90,
                    padding:
                        const EdgeInsets.symmetric(vertical: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.$4.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      t.$2,
                      style: TextStyle(
                        color: t.$4,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          fmt.format(
                              bundle.listAddonPrices[t.$1]![cycle]!),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(t.$3,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: palette.muted,
                            )),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      children: [
        Text(
          '14-day free trial. Full refund within 3 days of purchase.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 12, color: palette.muted, height: 1.5),
        ),
        const SizedBox(height: 4),
        Text(
          'Upgrade anytime. Unused days from your current plan are credited automatically.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 12, color: palette.muted, height: 1.5),
        ),
      ],
    );
  }
}
