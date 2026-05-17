import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import {
  BillingCycle,
  BillingPaymentStatus,
  ShopOfferKind,
  ShopPlan,
  WhatsAppAddon,
} from '@prisma/client';
import { prisma } from '../prisma.js';
import {
  requirePermission,
  requirePlatform,
  requireShopUser,
} from '../lib/permissions.js';
import {
  ADDON_PRICES,
  PLAN_PRICES,
  REFUND_WINDOW_DAYS,
  quoteUpgrade,
  resolvePricing,
} from '../lib/billing/pricing.js';
import {
  createPaymentLink,
  getRazorpayCreds,
  refundPayment,
  verifyWebhookSignature,
} from '../lib/billing/razorpay.js';

export async function billingRoutes(app: FastifyInstance) {
  // ───────────────────────────────────────────────────────────
  // 1. Public-ish — read the price table
  // ───────────────────────────────────────────────────────────

  /**
   * GET /billing/plans
   *
   * Static price table + the *resolved* prices for the requesting
   * shop (after their personal offer + add-on bundles). Used by the
   * mobile pricing screen so the customer always sees their final
   * price, including any super-admin discount.
   */
  app.get(
    '/billing/plans',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      // Resolve every plan × cycle combo for this shop so the mobile
      // can render all six prices with offers applied.
      const out: Record<string, Record<string, number>> = {
        GROWTH: {},
        BUSINESS: {},
        ENTERPRISE: {},
      };
      for (const plan of ['GROWTH', 'BUSINESS', 'ENTERPRISE'] as ShopPlan[]) {
        for (const cycle of ['MONTHLY', 'ANNUAL'] as BillingCycle[]) {
          const r = await resolvePricing({
            shopId: user.shopId,
            plan,
            cycle,
            // Add-on irrelevant for plan-only quote.
            addon: 'NONE',
          });
          out[plan][cycle] = r.planAfterOffer;
        }
      }
      const offer = await prisma.shopOffer.findUnique({
        where: { shopId: user.shopId },
      });
      const shop = await prisma.shop.findUnique({
        where: { id: user.shopId },
        select: {
          plan: true,
          billingCycle: true,
          whatsappAddon: true,
          planRenewsAt: true,
          planCredits: true,
          subscriptionStatus: true,
        },
      });
      return reply.send({
        listPrices: PLAN_PRICES,
        addonPrices: ADDON_PRICES,
        resolvedPlanPrices: out,
        offer:
          offer && (offer.expiresAt == null || offer.expiresAt > new Date())
            ? {
                kind: offer.kind,
                value: Number(offer.value),
                appliesToPlan: offer.appliesToPlan,
                appliesToWhatsApp: offer.appliesToWhatsApp,
                expiresAt: offer.expiresAt,
                note: offer.note,
              }
            : null,
        currentShop: shop,
      });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 2. Quote a specific upgrade
  // ───────────────────────────────────────────────────────────

  const quoteBody = z.object({
    plan: z.enum(['GROWTH', 'BUSINESS', 'ENTERPRISE']),
    cycle: z.enum(['MONTHLY', 'ANNUAL']),
    addon: z.enum(['NONE', 'BASIC', 'PRO', 'ADVANCED']).default('NONE'),
  });
  app.post(
    '/billing/quote',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const parsed = quoteBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const q = await quoteUpgrade({
        shopId: user.shopId,
        toPlan: parsed.data.plan as ShopPlan,
        toCycle: parsed.data.cycle as BillingCycle,
        toAddon: parsed.data.addon as WhatsAppAddon,
      });
      return reply.send({ quote: q });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 3. Create a Razorpay payment link
  // ───────────────────────────────────────────────────────────

  app.post(
    '/billing/checkout',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'settings.manage');
      if (!user) return;
      const parsed = quoteBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const creds = await getRazorpayCreds();
      if (!creds) {
        return reply.code(503).send({
          error: 'RAZORPAY_NOT_CONFIGURED',
          message:
            'Self-serve payments are not enabled yet. Contact your Vybix support representative to upgrade.',
        });
      }
      const q = await quoteUpgrade({
        shopId: user.shopId,
        toPlan: parsed.data.plan as ShopPlan,
        toCycle: parsed.data.cycle as BillingCycle,
        toAddon: parsed.data.addon as WhatsAppAddon,
      });
      // 0-rupee upgrades — apply credits, flip plan, no Razorpay round-trip.
      if (q.amountDue <= 0) {
        await applyUpgradeImmediately({
          shopId: user.shopId,
          quote: q,
        });
        return reply.send({
          ok: true,
          freeUpgrade: true,
          newPlan: q.toPlan,
          newCycle: q.toCycle,
          newAddon: q.toAddon,
          surplusCredit: q.surplusCredit,
        });
      }
      // Otherwise: create the payment link.
      const shop = await prisma.shop.findUnique({
        where: { id: user.shopId },
        select: {
          name: true,
          ownerName: true,
          ownerPhone: true,
          ownerEmail: true,
        },
      });
      const paymentId = ulid();
      const link = await createPaymentLink({
        creds,
        amount: q.amountDue,
        description:
          `${shop?.name ?? 'Vybix shop'} — ${parsed.data.plan} ${parsed.data.cycle.toLowerCase()}`,
        customerName: shop?.ownerName,
        customerPhone: shop?.ownerPhone,
        customerEmail: shop?.ownerEmail,
        notes: {
          shopId: user.shopId,
          paymentId,
          targetPlan: parsed.data.plan,
          targetCycle: parsed.data.cycle,
          targetAddon: parsed.data.addon,
        },
      });
      if (!link.ok) {
        return reply.code(502).send({
          error: 'RAZORPAY_ERROR',
          message: link.error?.message,
        });
      }
      // Persist the BillingPayment row (CREATED).
      await prisma.billingPayment.create({
        data: {
          id: paymentId,
          shopId: user.shopId,
          razorpayOrderId: link.id!,
          status: BillingPaymentStatus.CREATED,
          targetPlan: parsed.data.plan as ShopPlan,
          targetCycle: parsed.data.cycle as BillingCycle,
          amount: q.amountDue,
          breakdown: q as unknown as object,
        },
      });
      return reply.send({
        ok: true,
        paymentId,
        razorpayLinkId: link.id,
        paymentUrl: link.shortUrl,
        amount: q.amountDue,
      });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 4. Razorpay webhook
  // ───────────────────────────────────────────────────────────

  /**
   * Razorpay → POST /billing/razorpay/webhook
   *
   * We keep this public (no auth) and verify via the webhook secret
   * configured in Razorpay's dashboard.
   *
   * Important: Fastify's default JSON parser doesn't preserve the raw
   * body needed for HMAC verification. We register a dedicated body
   * parser only on this route that captures the raw bytes.
   */
  app.post(
    '/billing/razorpay/webhook',
    {
      config: {
        // Skip global rate-limit for webhooks
        rateLimit: { max: 1000, timeWindow: '1 minute' },
      },
    },
    async (req, reply) => {
      const cfg = await prisma.razorpayConfig.findUnique({
        where: { id: 'singleton' },
      });
      if (!cfg?.webhookSecret) {
        return reply.code(503).send({ error: 'NOT_CONFIGURED' });
      }
      const sig = (req.headers['x-razorpay-signature'] ?? '') as string;
      // The raw body is attached by the content-type parser registered
      // in `index.ts` — never use JSON.stringify(req.body) here, the
      // bytes won't match what Razorpay signed.
      const raw =
        (req as unknown as { rawBody?: string }).rawBody ?? '';
      const ok = verifyWebhookSignature({
        rawBody: raw,
        signatureHeader: sig,
        webhookSecret: cfg.webhookSecret,
      });
      if (!ok) {
        return reply.code(403).send({ error: 'BAD_SIGNATURE' });
      }
      const body = req.body as {
        event?: string;
        payload?: {
          payment?: {
            entity?: {
              id?: string;
              status?: string;
              error_description?: string;
              notes?: Record<string, string>;
            };
          };
          payment_link?: {
            entity?: {
              id?: string;
              status?: string;
              notes?: Record<string, string>;
            };
          };
        };
      };
      try {
        const event = body.event ?? '';
        // We care about: payment.captured, payment.failed,
        // payment_link.paid (alternative success signal).
        const pe = body.payload?.payment?.entity;
        const ple = body.payload?.payment_link?.entity;
        const notes = pe?.notes ?? ple?.notes ?? {};
        const paymentId = notes['paymentId'];
        const shopId = notes['shopId'];
        if (!paymentId || !shopId) {
          // No metadata — silently OK so Razorpay stops retrying.
          return reply.send({ ok: true, ignored: 'no-metadata' });
        }
        const row = await prisma.billingPayment.findUnique({
          where: { id: paymentId },
        });
        if (!row) return reply.send({ ok: true, ignored: 'unknown-row' });

        if (
          event === 'payment.captured' ||
          event === 'payment_link.paid'
        ) {
          await prisma.billingPayment.update({
            where: { id: paymentId },
            data: {
              status: BillingPaymentStatus.CAPTURED,
              razorpayPaymentId: pe?.id ?? row.razorpayPaymentId,
              paidAt: new Date(),
            },
          });
          // Flip the shop's plan to what they paid for.
          const breakdown = row.breakdown as
            | { surplusCredit?: number }
            | null;
          await applyUpgradeImmediately({
            shopId,
            quote: {
              toPlan: row.targetPlan,
              toCycle: row.targetCycle,
              toAddon: 'NONE', // for now — addon billed separately
              surplusCredit: breakdown?.surplusCredit ?? 0,
            },
          });
        } else if (event === 'payment.failed') {
          await prisma.billingPayment.update({
            where: { id: paymentId },
            data: {
              status: BillingPaymentStatus.FAILED,
              errorMessage: pe?.error_description?.slice(0, 500),
            },
          });
        }
      } catch (e) {
        // Never 500 on a webhook — Razorpay will retry forever.
        // eslint-disable-next-line no-console
        console.warn('[razorpay webhook]', e);
      }
      return reply.send({ ok: true });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 5. 3-day refund
  // ───────────────────────────────────────────────────────────

  const refundBody = z.object({
    paymentId: z.string(),
    reason: z.string().min(3).max(500),
  });
  app.post(
    '/billing/refund',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'settings.manage');
      if (!user) return;
      const parsed = refundBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const row = await prisma.billingPayment.findFirst({
        where: { id: parsed.data.paymentId, shopId: user.shopId },
      });
      if (!row) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (row.status !== 'CAPTURED' || !row.paidAt || !row.razorpayPaymentId) {
        return reply.code(400).send({
          error: 'NOT_REFUNDABLE',
          message: 'Only successful payments can be refunded.',
        });
      }
      const ageMs = Date.now() - row.paidAt.getTime();
      if (ageMs > REFUND_WINDOW_DAYS * 24 * 3600 * 1000) {
        return reply.code(400).send({
          error: 'REFUND_WINDOW_PAST',
          message: `Refunds are only available within ${REFUND_WINDOW_DAYS} days.`,
        });
      }
      const creds = await getRazorpayCreds();
      if (!creds) {
        return reply
          .code(503)
          .send({ error: 'RAZORPAY_NOT_CONFIGURED' });
      }
      const r = await refundPayment({
        creds,
        paymentId: row.razorpayPaymentId,
        amount: Number(row.amount),
        notes: { shopId: user.shopId, reason: parsed.data.reason },
      });
      if (!r.ok) {
        return reply.code(502).send({
          error: 'RAZORPAY_ERROR',
          message: r.error?.message,
        });
      }
      await prisma.billingPayment.update({
        where: { id: row.id },
        data: {
          status: BillingPaymentStatus.REFUNDED,
          refundedAt: new Date(),
          refundAmount: row.amount,
          refundReason: parsed.data.reason,
        },
      });
      // Refund means we are NOT keeping their money. Plan reverts to
      // GROWTH AND subscriptionStatus flips to CANCELLED so the
      // trial-expired block UI kicks in immediately. The shop must
      // re-subscribe (new payment) to regain access.
      await prisma.shop.update({
        where: { id: user.shopId },
        data: {
          plan: ShopPlan.GROWTH,
          whatsappAddon: 'NONE',
          billingCycle: BillingCycle.MONTHLY,
          planRenewsAt: null,
          planCredits: 0,
          subscriptionStatus: 'CANCELLED',
          subscriptionUntil: null,
        },
      });
      return reply.send({ ok: true });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 6. Billing history (per-shop)
  // ───────────────────────────────────────────────────────────

  app.get(
    '/billing/history',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const rows = await prisma.billingPayment.findMany({
        where: { shopId: user.shopId },
        orderBy: { createdAt: 'desc' },
        take: 50,
      });
      return reply.send({ payments: rows });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 7. Super-Admin — Razorpay singleton CRUD
  // ───────────────────────────────────────────────────────────

  app.get(
    '/platform/billing/razorpay',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;
      const cfg = await prisma.razorpayConfig.upsert({
        where: { id: 'singleton' },
        update: {},
        create: { id: 'singleton' },
      });
      return reply.send({
        config: {
          enabled: cfg.enabled,
          mode: cfg.mode,
          testKeyId: cfg.testKeyId ?? '',
          testKeySecretSet: !!cfg.testKeySecret,
          testKeySecretLast4: cfg.testKeySecret
            ? cfg.testKeySecret.slice(-4)
            : null,
          liveKeyId: cfg.liveKeyId ?? '',
          liveKeySecretSet: !!cfg.liveKeySecret,
          liveKeySecretLast4: cfg.liveKeySecret
            ? cfg.liveKeySecret.slice(-4)
            : null,
          webhookSecretSet: !!cfg.webhookSecret,
          callbackUrl: cfg.callbackUrl ?? '',
          updatedAt: cfg.updatedAt,
        },
      });
    },
  );

  const razorpayPatchBody = z.object({
    enabled: z.boolean().optional(),
    mode: z.enum(['TEST', 'LIVE']).optional(),
    testKeyId: z.string().nullable().optional(),
    testKeySecret: z.string().nullable().optional(),
    liveKeyId: z.string().nullable().optional(),
    liveKeySecret: z.string().nullable().optional(),
    webhookSecret: z.string().nullable().optional(),
    callbackUrl: z.string().nullable().optional(),
  });
  app.patch(
    '/platform/billing/razorpay',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;
      const parsed = razorpayPatchBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const d = parsed.data;
      const update: Record<string, unknown> = {
        updatedById: plat.sub,
      };
      if (d.enabled !== undefined) update.enabled = d.enabled;
      if (d.mode !== undefined) update.mode = d.mode;
      if (d.testKeyId !== undefined) update.testKeyId = d.testKeyId;
      if (d.liveKeyId !== undefined) update.liveKeyId = d.liveKeyId;
      if (d.callbackUrl !== undefined) update.callbackUrl = d.callbackUrl;
      // Empty string → clear; non-empty → set; undefined → leave alone.
      if (d.testKeySecret !== undefined)
        update.testKeySecret = d.testKeySecret === '' ? null : d.testKeySecret;
      if (d.liveKeySecret !== undefined)
        update.liveKeySecret = d.liveKeySecret === '' ? null : d.liveKeySecret;
      if (d.webhookSecret !== undefined)
        update.webhookSecret =
          d.webhookSecret === '' ? null : d.webhookSecret;
      await prisma.razorpayConfig.update({
        where: { id: 'singleton' },
        data: update,
      });
      return reply.send({ ok: true });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 8. Super-Admin — per-shop manual override + offers
  // ───────────────────────────────────────────────────────────

  app.get(
    '/platform/billing/shops/:shopId',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;
      const { shopId } = req.params as { shopId: string };
      const shop = await prisma.shop.findUnique({
        where: { id: shopId },
        select: {
          id: true,
          name: true,
          ownerName: true,
          ownerPhone: true,
          plan: true,
          whatsappAddon: true,
          billingCycle: true,
          planRenewsAt: true,
          planCredits: true,
          subscriptionStatus: true,
          subscriptionUntil: true,
        },
      });
      if (!shop) return reply.code(404).send({ error: 'NOT_FOUND' });
      const offer = await prisma.shopOffer.findUnique({
        where: { shopId },
      });
      const recent = await prisma.billingPayment.findMany({
        where: { shopId },
        orderBy: { createdAt: 'desc' },
        take: 10,
      });
      return reply.send({ shop, offer, recentPayments: recent });
    },
  );

  /**
   * PATCH /platform/billing/shops/:shopId
   *
   * Super-admin levers:
   *   - flip plan / cycle / addon directly (manual upgrade lever)
   *   - top up planCredits (give a free month)
   *   - extend subscriptionUntil
   *   - set / clear shop offer
   */
  const adminPatchBody = z.object({
    plan: z.enum(['GROWTH', 'BUSINESS', 'ENTERPRISE']).optional(),
    whatsappAddon: z
      .enum(['NONE', 'BASIC', 'PRO', 'ADVANCED'])
      .optional(),
    billingCycle: z.enum(['MONTHLY', 'ANNUAL']).optional(),
    /** ISO datetime — null clears */
    planRenewsAt: z.string().datetime().nullable().optional(),
    /** Add ₹ to credits (positive) or subtract (negative). */
    creditsDelta: z.number().optional(),
    subscriptionStatus: z
      .enum(['FREE_TRIAL', 'ACTIVE', 'SUSPENDED', 'CANCELLED'])
      .optional(),
    subscriptionUntil: z.string().datetime().nullable().optional(),
    offer: z
      .object({
        kind: z.enum(['PERCENT_OFF', 'FLAT_OFF', 'FIXED_PRICE']),
        value: z.number().nonnegative(),
        appliesToPlan: z.boolean().default(true),
        appliesToWhatsApp: z.boolean().default(false),
        expiresAt: z.string().datetime().nullable().optional(),
        note: z.string().max(240).nullable().optional(),
      })
      .nullable()
      .optional(),
  });
  app.patch(
    '/platform/billing/shops/:shopId',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;
      const { shopId } = req.params as { shopId: string };
      const parsed = adminPatchBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const d = parsed.data;
      const shop = await prisma.shop.findUnique({
        where: { id: shopId },
      });
      if (!shop) return reply.code(404).send({ error: 'NOT_FOUND' });

      const update: Record<string, unknown> = {};
      if (d.plan !== undefined) update.plan = d.plan;
      if (d.whatsappAddon !== undefined)
        update.whatsappAddon = d.whatsappAddon;
      if (d.billingCycle !== undefined)
        update.billingCycle = d.billingCycle;
      if (d.planRenewsAt !== undefined) {
        update.planRenewsAt =
          d.planRenewsAt === null ? null : new Date(d.planRenewsAt);
      }
      if (d.creditsDelta !== undefined) {
        update.planCredits = Number(shop.planCredits) + d.creditsDelta;
      }
      if (d.subscriptionStatus !== undefined)
        update.subscriptionStatus = d.subscriptionStatus;
      if (d.subscriptionUntil !== undefined) {
        update.subscriptionUntil =
          d.subscriptionUntil === null ? null : new Date(d.subscriptionUntil);
      }

      await prisma.shop.update({
        where: { id: shopId },
        data: update,
      });

      // Offer write
      if (d.offer === null) {
        try {
          await prisma.shopOffer.delete({ where: { shopId } });
        } catch {
          /* none — fine */
        }
      } else if (d.offer) {
        await prisma.shopOffer.upsert({
          where: { shopId },
          update: {
            kind: d.offer.kind as ShopOfferKind,
            value: d.offer.value,
            appliesToPlan: d.offer.appliesToPlan,
            appliesToWhatsApp: d.offer.appliesToWhatsApp,
            expiresAt: d.offer.expiresAt
              ? new Date(d.offer.expiresAt)
              : null,
            note: d.offer.note ?? null,
          },
          create: {
            shopId,
            kind: d.offer.kind as ShopOfferKind,
            value: d.offer.value,
            appliesToPlan: d.offer.appliesToPlan,
            appliesToWhatsApp: d.offer.appliesToWhatsApp,
            expiresAt: d.offer.expiresAt
              ? new Date(d.offer.expiresAt)
              : null,
            note: d.offer.note ?? null,
            createdById: plat.sub,
          },
        });
      }
      return reply.send({ ok: true });
    },
  );
}

/**
 * Atomically advances a shop's plan after a successful payment OR a
 * 0-rupee credit-covered upgrade. Sets the new renewal date based on
 * the cycle, marks subscriptionStatus = ACTIVE, and either consumes
 * pro-rata credit or rolls a surplus into planCredits.
 */
async function applyUpgradeImmediately(args: {
  shopId: string;
  quote: {
    toPlan: ShopPlan;
    toCycle: BillingCycle;
    toAddon: WhatsAppAddon;
    surplusCredit: number;
  };
}): Promise<void> {
  const days =
    args.quote.toCycle === 'ANNUAL' ? 365 : 30;
  const renewsAt = new Date();
  renewsAt.setDate(renewsAt.getDate() + days);
  await prisma.shop.update({
    where: { id: args.shopId },
    data: {
      plan: args.quote.toPlan,
      whatsappAddon: args.quote.toAddon,
      billingCycle: args.quote.toCycle,
      planRenewsAt: renewsAt,
      planCredits: args.quote.surplusCredit,
      subscriptionStatus: 'ACTIVE',
      subscriptionUntil: renewsAt,
    },
  });
}
