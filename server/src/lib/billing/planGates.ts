import {
  ShopPlan,
  SubscriptionStatus,
  WhatsAppAddon,
} from '@prisma/client';
import { prisma } from '../../prisma.js';

/**
 * Plan-by-feature matrix. Matches `docs/PRICING.md §5` exactly.
 *
 * `numericLimit` keys are hard caps. Everything else is a boolean
 * feature flag. Higher tiers inherit the lower tier's flags.
 */
export interface PlanLimits {
  maxUsers: number;        // -1 = unlimited
  maxBranches: number;     // -1 = unlimited
  // Booleans
  hasService: boolean;
  hasSuppliers: boolean;
  hasUsedPhone: boolean;
  hasAttendanceSalary: boolean;
  hasSmartAlerts: boolean;
  hasAdvancedAnalytics: boolean;
  hasCustomRoles: boolean;
  hasMultiBranchOps: boolean;     // central dashboard, branch comparison, stock transfer
  hasAuditLogExport: boolean;
  hasPrioritySupport: boolean;
}

export const PLAN_LIMITS: Record<ShopPlan, PlanLimits> = {
  GROWTH: {
    maxUsers: 2,
    maxBranches: 1,
    hasService: false,
    hasSuppliers: false,
    hasUsedPhone: false,
    hasAttendanceSalary: false,
    hasSmartAlerts: false,
    hasAdvancedAnalytics: false,
    hasCustomRoles: false,
    hasMultiBranchOps: false,
    hasAuditLogExport: false,
    hasPrioritySupport: false,
  },
  BUSINESS: {
    maxUsers: 5,
    maxBranches: 3,
    hasService: true,
    hasSuppliers: true,
    hasUsedPhone: true,
    hasAttendanceSalary: true,
    hasSmartAlerts: true,
    hasAdvancedAnalytics: true,
    hasCustomRoles: true,
    hasMultiBranchOps: false,
    hasAuditLogExport: false,
    hasPrioritySupport: false,
  },
  ENTERPRISE: {
    maxUsers: -1,
    maxBranches: -1,
    hasService: true,
    hasSuppliers: true,
    hasUsedPhone: true,
    hasAttendanceSalary: true,
    hasSmartAlerts: true,
    hasAdvancedAnalytics: true,
    hasCustomRoles: true,
    hasMultiBranchOps: true,
    hasAuditLogExport: true,
    hasPrioritySupport: true,
  },
};

/**
 * What plan should we evaluate gates against for this shop right now?
 *
 *   • FREE_TRIAL & subscriptionUntil > now → BUSINESS (full features
 *                                            during trial — wow factor).
 *   • FREE_TRIAL but expired               → null (trial elapsed; lock
 *                                            everything until upgrade).
 *   • ACTIVE & planRenewsAt > now          → the literal `Shop.plan`.
 *   • ACTIVE but past renewal              → null (paid plan lapsed;
 *                                            renewal cron also flips
 *                                            status, but we double-check
 *                                            here in case the cron is
 *                                            late).
 *   • SUSPENDED                            → GROWTH (downgrade to minimum
 *                                            until paid).
 *   • CANCELLED                            → null (refunded / opted-out
 *                                            — trial-expired block UI
 *                                            takes over).
 */
export function effectivePlan(args: {
  plan: ShopPlan;
  subscriptionStatus: SubscriptionStatus;
  subscriptionUntil: Date | null;
  planRenewsAt: Date | null;
  /** Optional clock override so unit tests can pin "now". */
  now?: Date;
}): ShopPlan | null {
  const now = args.now ?? new Date();
  switch (args.subscriptionStatus) {
    case 'FREE_TRIAL':
      if (args.subscriptionUntil && args.subscriptionUntil <= now) {
        return null;
      }
      return ShopPlan.BUSINESS;
    case 'ACTIVE':
      if (args.planRenewsAt && args.planRenewsAt <= now) {
        // Paid plan elapsed — defensive lock. The renewal cron should
        // already have flipped status to SUSPENDED by now.
        return null;
      }
      return args.plan;
    case 'SUSPENDED':
      return ShopPlan.GROWTH;
    case 'CANCELLED':
      return null;
  }
}

/** Can this WhatsApp add-on category be sent on this plan + add-on combo? */
export function isWhatsAppCategoryAllowed(args: {
  plan: ShopPlan;
  addon: WhatsAppAddon;
  /** 'BASIC' | 'PRO' | 'ADVANCED' — what tier does this category need? */
  required: 'BASIC' | 'PRO' | 'ADVANCED';
}): boolean {
  // Effective entitlement = max(plan-bundled tier, paid add-on tier).
  const planBundled: WhatsAppAddon =
    args.plan === 'ENTERPRISE'
      ? 'PRO'
      : args.plan === 'BUSINESS'
        ? 'BASIC'
        : 'NONE';
  const order = ['NONE', 'BASIC', 'PRO', 'ADVANCED'] as const;
  const effective = Math.max(
    order.indexOf(planBundled),
    order.indexOf(args.addon),
  );
  return effective >= order.indexOf(args.required);
}

/**
 * Loads the shop, computes effective plan, and returns the limits +
 * a small helper for boolean feature checks. Throws nothing — when
 * the shop is unknown or cancelled, returns null and callers should
 * 402 / 404 themselves.
 */
export async function loadShopGates(shopId: string): Promise<{
  plan: ShopPlan;
  limits: PlanLimits;
} | null> {
  const shop = await prisma.shop.findUnique({
    where: { id: shopId },
    select: {
      plan: true,
      subscriptionStatus: true,
      subscriptionUntil: true,
      planRenewsAt: true,
    },
  });
  if (!shop) return null;
  const eff = effectivePlan({
    plan: shop.plan,
    subscriptionStatus: shop.subscriptionStatus,
    subscriptionUntil: shop.subscriptionUntil,
    planRenewsAt: shop.planRenewsAt,
  });
  if (!eff) return null;
  return { plan: eff, limits: PLAN_LIMITS[eff] };
}

/**
 * The standard 402 reply from a gated route.
 *
 *   throwIfBlocked(reply, limits, 'hasService', 'BUSINESS');
 */
export function ensureFeature(
  limits: PlanLimits,
  feature: keyof PlanLimits,
  requiredPlan: ShopPlan,
): { ok: true } | { ok: false; statusCode: 402; body: object } {
  // numeric caps are checked elsewhere — this is for booleans only.
  if (limits[feature]) return { ok: true };
  return {
    ok: false,
    statusCode: 402,
    body: {
      error: 'PLAN_GATE',
      feature,
      requiredPlan,
      message: `This feature is available on the ${requiredPlan} plan.`,
    },
  };
}
