import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shop_settings/shop_settings_api.dart';
import 'billing_subscription_api.dart' as billing;
import 'pricing_screen.dart';

/// Inline chip that pops up on locked features. Tap → opens Pricing.
///
/// Use `showWhen` to feed in your own gate decision (e.g. for a Service
/// & Repair card, pass `plan == growth` to show the chip).
class PlanLockChip extends ConsumerWidget {
  /// Required plan label, e.g. "Business" / "Enterprise".
  final String requiredPlan;
  /// Optional inline trigger override — tap the parent's content to open.
  final EdgeInsets padding;
  const PlanLockChip({
    super.key,
    required this.requiredPlan,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Material(
      color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PricingScreen()),
          );
        },
        child: Padding(
          padding: padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded,
                  size: 12, color: Color(0xFFF59E0B)),
              const SizedBox(width: 4),
              Text(
                'Upgrade to $requiredPlan',
                style: const TextStyle(
                  color: Color(0xFFF59E0B),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Resolves whether the current shop is on at least the given plan.
/// Returns `true` when the gate is *open* (feature unlocked).
bool isPlanAtLeast(WidgetRef ref, billing.ShopPlan minimum) {
  final async = ref.watch(myShopProvider);
  final shop = async.whenOrNull(data: (b) => b.shop);
  if (shop == null) return true; // optimistic until loaded
  final status = shop.subscriptionStatus;
  // Free trial = treat as Business (matches server-side effectivePlan).
  if (status == 'FREE_TRIAL') {
    return minimum != billing.ShopPlan.enterprise;
  }
  if (status != 'ACTIVE') return false;
  // Read Shop.plan via the JSON we cached.  We don't expose plan on
  // MyShop yet — read from raw JSON if present.
  final raw = shop.toJson();
  final plan = raw['plan'] as String? ?? 'GROWTH';
  final order = ['GROWTH', 'BUSINESS', 'ENTERPRISE'];
  return order.indexOf(plan) >= order.indexOf(minimum.wire);
}

/// Wraps any widget — when [isLocked] is true, dims the child + drops a
/// chip in the top-right corner. Tapping the chip opens the pricing
/// screen.
class PlanGateOverlay extends StatelessWidget {
  final bool isLocked;
  final String requiredPlan;
  final Widget child;
  const PlanGateOverlay({
    super.key,
    required this.isLocked,
    required this.requiredPlan,
    required this.child,
  });
  @override
  Widget build(BuildContext context) {
    if (!isLocked) return child;
    return Stack(
      children: [
        IgnorePointer(
          child: Opacity(opacity: 0.55, child: child),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: PlanLockChip(requiredPlan: requiredPlan),
        ),
      ],
    );
  }
}

