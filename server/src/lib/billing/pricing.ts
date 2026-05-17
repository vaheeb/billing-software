import {
  BillingCycle,
  ShopOfferKind,
  ShopPlan,
  WhatsAppAddon,
} from '@prisma/client';
import { prisma } from '../../prisma.js';

/** List prices in ₹ — single source of truth, mirrored in PRICING.md. */
export const PLAN_PRICES: Record<ShopPlan, Record<BillingCycle, number>> = {
  GROWTH: { MONTHLY: 299, ANNUAL: 2499 },
  BUSINESS: { MONTHLY: 699, ANNUAL: 6099 },
  ENTERPRISE: { MONTHLY: 1399, ANNUAL: 11749 },
};

/** Add-on list prices. NONE is always 0. */
export const ADDON_PRICES: Record<WhatsAppAddon, Record<BillingCycle, number>> = {
  NONE: { MONTHLY: 0, ANNUAL: 0 },
  BASIC: { MONTHLY: 99, ANNUAL: 999 },
  PRO: { MONTHLY: 249, ANNUAL: 2199 },
  ADVANCED: { MONTHLY: 499, ANNUAL: 4499 },
};

/** Days in cycle for daily-rate calculation. */
export const CYCLE_DAYS: Record<BillingCycle, number> = {
  MONTHLY: 30,
  ANNUAL: 365,
};

/** Days a refund stays available after a payment was captured. */
export const REFUND_WINDOW_DAYS = 3;

/**
 * Apply a `ShopOffer` to a list price.  Negative results clamp to 0.
 */
export function applyOffer(args: {
  list: number;
  kind: ShopOfferKind;
  value: number;
}): number {
  switch (args.kind) {
    case 'PERCENT_OFF':
      return Math.max(0, args.list - (args.list * args.value) / 100);
    case 'FLAT_OFF':
      return Math.max(0, args.list - args.value);
    case 'FIXED_PRICE':
      return Math.max(0, args.value);
  }
}

/**
 * Whether the shop's current Business / Enterprise plan bundles a
 * given WhatsApp add-on tier for free.
 */
function bundledAddonForPlan(plan: ShopPlan): WhatsAppAddon {
  switch (plan) {
    case 'ENTERPRISE':
      return 'PRO';
    case 'BUSINESS':
      return 'BASIC';
    case 'GROWTH':
      return 'NONE';
  }
}

export interface ResolvedPricing {
  plan: ShopPlan;
  cycle: BillingCycle;
  addon: WhatsAppAddon;
  /** List prices (no offers / bundles applied) */
  planList: number;
  addonList: number;
  /** Bundle: if `addon` is bundled into the plan, addon price → 0. */
  addonAfterBundle: number;
  /** Offer applied (if any) */
  offer: { kind: ShopOfferKind; value: number; appliesToPlan: boolean; appliesToWhatsApp: boolean } | null;
  planAfterOffer: number;
  addonAfterOffer: number;
  /** Final per-cycle price the shop pays. */
  total: number;
}

/**
 * Computes the price a specific shop pays for a target plan + cycle +
 * add-on combo. Honours per-shop offers and add-on bundling.
 */
export async function resolvePricing(args: {
  shopId: string;
  plan: ShopPlan;
  cycle: BillingCycle;
  addon: WhatsAppAddon;
}): Promise<ResolvedPricing> {
  const planList = PLAN_PRICES[args.plan][args.cycle];
  const addonList = ADDON_PRICES[args.addon][args.cycle];

  // ── Bundle: a Business shop doesn't pay extra for BASIC; Enterprise
  //    doesn't pay extra for PRO. Anything beyond what's bundled costs
  //    full list.
  const bundled = bundledAddonForPlan(args.plan);
  const tierOrder = ['NONE', 'BASIC', 'PRO', 'ADVANCED'] as const;
  const bundledIdx = tierOrder.indexOf(bundled);
  const requestedIdx = tierOrder.indexOf(args.addon);
  const addonAfterBundle = requestedIdx <= bundledIdx ? 0 : addonList;

  // ── Offer
  const offerRow = await prisma.shopOffer.findUnique({
    where: { shopId: args.shopId },
  });
  const now = new Date();
  const offerActive =
    offerRow &&
    (offerRow.expiresAt == null || offerRow.expiresAt > now);

  let planAfterOffer = planList;
  let addonAfterOffer = addonAfterBundle;
  let offerOut: ResolvedPricing['offer'] = null;

  if (offerActive) {
    offerOut = {
      kind: offerRow.kind,
      value: Number(offerRow.value),
      appliesToPlan: offerRow.appliesToPlan,
      appliesToWhatsApp: offerRow.appliesToWhatsApp,
    };
    if (offerRow.appliesToPlan) {
      planAfterOffer = applyOffer({
        list: planList,
        kind: offerRow.kind,
        value: Number(offerRow.value),
      });
    }
    if (offerRow.appliesToWhatsApp && addonAfterBundle > 0) {
      addonAfterOffer = applyOffer({
        list: addonAfterBundle,
        kind: offerRow.kind,
        value: Number(offerRow.value),
      });
    }
  }

  return {
    plan: args.plan,
    cycle: args.cycle,
    addon: args.addon,
    planList,
    addonList,
    addonAfterBundle,
    offer: offerOut,
    planAfterOffer,
    addonAfterOffer,
    total: Math.round((planAfterOffer + addonAfterOffer) * 100) / 100,
  };
}

/**
 * Pro-rata math when a customer is mid-cycle on plan A and wants to
 * switch to plan B. Returns the ₹ amount they need to pay now.
 *
 * Formula:
 *   unusedDailyRate(currentPlan/cycle) * daysRemainingOnCurrent
 *     − planCredits balance already on the account
 *     ⟶ subtracted from the new plan's full-cycle price.
 *
 * Negative result means the customer has more credit than the new
 * plan costs — they pay 0 and the surplus is preserved as planCredits.
 */
export interface UpgradeQuote {
  shopId: string;
  fromPlan: ShopPlan;
  fromCycle: BillingCycle;
  fromRenewsAt: Date | null;
  toPlan: ShopPlan;
  toCycle: BillingCycle;
  toAddon: WhatsAppAddon;
  /** New plan's resolved per-cycle price. */
  newCyclePrice: number;
  unusedCredit: number;
  rolledOverCredit: number;
  /** Final ₹ to charge now. 0 if fully covered. */
  amountDue: number;
  /** Surplus preserved as planCredits when the new charge is < credit. */
  surplusCredit: number;
  breakdown: ResolvedPricing;
}

export async function quoteUpgrade(args: {
  shopId: string;
  toPlan: ShopPlan;
  toCycle: BillingCycle;
  toAddon: WhatsAppAddon;
}): Promise<UpgradeQuote> {
  const shop = await prisma.shop.findUniqueOrThrow({
    where: { id: args.shopId },
    select: {
      plan: true,
      billingCycle: true,
      whatsappAddon: true,
      planRenewsAt: true,
      planCredits: true,
      subscriptionStatus: true,
    },
  });

  // Resolve the target plan's price (offers + bundle applied).
  const breakdown = await resolvePricing({
    shopId: args.shopId,
    plan: args.toPlan,
    cycle: args.toCycle,
    addon: args.toAddon,
  });

  // Compute unused credit from the current plan.
  let unusedCredit = 0;
  if (
    shop.subscriptionStatus === 'ACTIVE' &&
    shop.planRenewsAt &&
    shop.planRenewsAt > new Date()
  ) {
    const currentPricing = await resolvePricing({
      shopId: args.shopId,
      plan: shop.plan,
      cycle: shop.billingCycle,
      addon: shop.whatsappAddon,
    });
    const daysRemaining = Math.max(
      0,
      Math.floor(
        (shop.planRenewsAt.getTime() - Date.now()) /
          (24 * 3600 * 1000),
      ),
    );
    const dailyRate =
      currentPricing.total / CYCLE_DAYS[shop.billingCycle];
    unusedCredit = Math.round(daysRemaining * dailyRate * 100) / 100;
  }

  const rolledOverCredit = Number(shop.planCredits);
  const totalCredit = unusedCredit + rolledOverCredit;
  const rawDue = breakdown.total - totalCredit;
  const amountDue = Math.max(0, Math.round(rawDue * 100) / 100);
  const surplusCredit = rawDue < 0 ? Math.abs(rawDue) : 0;

  return {
    shopId: args.shopId,
    fromPlan: shop.plan,
    fromCycle: shop.billingCycle,
    fromRenewsAt: shop.planRenewsAt,
    toPlan: args.toPlan,
    toCycle: args.toCycle,
    toAddon: args.toAddon,
    newCyclePrice: breakdown.total,
    unusedCredit,
    rolledOverCredit,
    amountDue,
    surplusCredit,
    breakdown,
  };
}
