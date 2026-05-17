import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { WhatsAppMessageStatus, WhatsAppMode } from '@prisma/client';
import { prisma } from '../prisma.js';
import {
  requirePermission,
  requirePlatform,
  requireShopUser,
} from '../lib/permissions.js';
import {
  parseStatusUpdates,
  verifyWebhook,
} from '../lib/whatsapp/cloudApi.js';
import { sendShopMessage } from '../lib/whatsapp/sender.js';
import { isWhatsAppCategoryAllowed } from '../lib/billing/planGates.js';

export async function whatsappRoutes(app: FastifyInstance) {
  // ───────────────────────────────────────────────────────────
  // 1. Webhook (Meta calls this)
  // ───────────────────────────────────────────────────────────

  /**
   * GET /whatsapp/webhook — Meta verification handshake.
   * Public route (no auth) — protected by the secret in the platform
   * config singleton.
   */
  app.get('/whatsapp/webhook', async (req, reply) => {
    const platform = await prisma.whatsAppPlatformConfig.findUnique({
      where: { id: 'singleton' },
    });
    if (!platform?.webhookVerifyToken) {
      return reply.code(503).send({ error: 'NOT_CONFIGURED' });
    }
    const result = verifyWebhook({
      query: (req.query ?? {}) as Record<string, unknown>,
      expectedToken: platform.webhookVerifyToken,
    });
    if (!result.ok) return reply.code(403).send({ error: 'FORBIDDEN' });
    return reply
      .code(200)
      .header('content-type', 'text/plain')
      .send(result.challenge);
  });

  /**
   * POST /whatsapp/webhook — delivery / read / failure status updates.
   * Public route — Meta hits it. We ignore anything we can't match to
   * a known wamid (e.g. messages sent before the table existed).
   */
  app.post('/whatsapp/webhook', async (req, reply) => {
    const updates = parseStatusUpdates(req.body);
    for (const u of updates) {
      const newStatus =
        u.status === 'sent'
          ? WhatsAppMessageStatus.SENT
          : u.status === 'delivered'
            ? WhatsAppMessageStatus.DELIVERED
            : u.status === 'read'
              ? WhatsAppMessageStatus.READ
              : WhatsAppMessageStatus.FAILED;
      try {
        const existing = await prisma.whatsAppMessage.findFirst({
          where: { wamid: u.wamid },
        });
        if (!existing) continue;

        // Don't downgrade a READ row to DELIVERED.
        const order: Record<WhatsAppMessageStatus, number> = {
          QUEUED: 0,
          SENT: 1,
          DELIVERED: 2,
          READ: 3,
          FAILED: 4,
        };
        if (
          order[newStatus] <= order[existing.status] &&
          newStatus !== WhatsAppMessageStatus.FAILED
        ) {
          continue;
        }

        await prisma.whatsAppMessage.update({
          where: { id: existing.id },
          data: {
            status: newStatus,
            ...(newStatus === WhatsAppMessageStatus.DELIVERED
              ? { deliveredAt: u.timestamp }
              : {}),
            ...(newStatus === WhatsAppMessageStatus.READ
              ? { readAt: u.timestamp }
              : {}),
            ...(newStatus === WhatsAppMessageStatus.FAILED
              ? {
                  failedAt: u.timestamp,
                  errorCode: u.errorCode ?? existing.errorCode,
                  errorMessage:
                    u.errorMessage?.slice(0, 500) ?? existing.errorMessage,
                }
              : {}),
          },
        });
      } catch {
        // Ignore — webhook should never 500 because of one bad row.
      }
    }
    return reply.code(200).send({ ok: true });
  });

  // ───────────────────────────────────────────────────────────
  // 2. Platform config (Super Admin only)
  // ───────────────────────────────────────────────────────────

  app.get(
    '/platform/whatsapp/config',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;
      const cfg = await prisma.whatsAppPlatformConfig.upsert({
        where: { id: 'singleton' },
        update: {},
        create: { id: 'singleton' },
      });
      // Mask the access token in the response — show only the last 6
      // chars so the admin recognises it without us leaking it.
      return reply.send({
        config: {
          enabled: cfg.enabled,
          phoneNumberId: cfg.phoneNumberId ?? '',
          businessAccountId: cfg.businessAccountId ?? '',
          accessTokenSet: !!cfg.accessToken,
          accessTokenLast6: cfg.accessToken
            ? cfg.accessToken.slice(-6)
            : null,
          webhookVerifyToken: cfg.webhookVerifyToken ?? '',
          rateLimitPerSecond: cfg.rateLimitPerSecond,
          updatedAt: cfg.updatedAt,
        },
      });
    },
  );

  const platformPatchBody = z.object({
    enabled: z.boolean().optional(),
    phoneNumberId: z.string().nullable().optional(),
    businessAccountId: z.string().nullable().optional(),
    /** Pass empty string "" to clear; omit to keep current. */
    accessToken: z.string().nullable().optional(),
    webhookVerifyToken: z.string().nullable().optional(),
    rateLimitPerSecond: z.number().int().min(1).max(200).optional(),
  });
  app.patch(
    '/platform/whatsapp/config',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;
      const parsed = platformPatchBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const d = parsed.data;
      const updated = await prisma.whatsAppPlatformConfig.upsert({
        where: { id: 'singleton' },
        update: {
          ...(d.enabled !== undefined ? { enabled: d.enabled } : {}),
          ...(d.phoneNumberId !== undefined
            ? { phoneNumberId: d.phoneNumberId }
            : {}),
          ...(d.businessAccountId !== undefined
            ? { businessAccountId: d.businessAccountId }
            : {}),
          ...(d.accessToken !== undefined
            ? { accessToken: d.accessToken === '' ? null : d.accessToken }
            : {}),
          ...(d.webhookVerifyToken !== undefined
            ? { webhookVerifyToken: d.webhookVerifyToken }
            : {}),
          ...(d.rateLimitPerSecond !== undefined
            ? { rateLimitPerSecond: d.rateLimitPerSecond }
            : {}),
          updatedById: plat.sub,
        },
        create: {
          id: 'singleton',
          enabled: d.enabled ?? false,
          phoneNumberId: d.phoneNumberId ?? null,
          businessAccountId: d.businessAccountId ?? null,
          accessToken: d.accessToken === '' ? null : d.accessToken ?? null,
          webhookVerifyToken: d.webhookVerifyToken ?? null,
          rateLimitPerSecond: d.rateLimitPerSecond ?? 20,
          updatedById: plat.sub,
        },
      });
      return reply.send({
        config: {
          enabled: updated.enabled,
          phoneNumberId: updated.phoneNumberId ?? '',
          businessAccountId: updated.businessAccountId ?? '',
          accessTokenSet: !!updated.accessToken,
          accessTokenLast6: updated.accessToken
            ? updated.accessToken.slice(-6)
            : null,
          webhookVerifyToken: updated.webhookVerifyToken ?? '',
          rateLimitPerSecond: updated.rateLimitPerSecond,
          updatedAt: updated.updatedAt,
        },
      });
    },
  );

  /**
   * Per-shop dedicated overrides — only Super Admin can flip a shop into
   * DEDICATED mode and write its credentials.
   */
  const shopOverrideBody = z.object({
    mode: z.enum(['SHARED', 'DEDICATED']).optional(),
    enabled: z.boolean().optional(),
    phoneNumberId: z.string().nullable().optional(),
    businessAccountId: z.string().nullable().optional(),
    accessToken: z.string().nullable().optional(),
  });
  app.patch(
    '/platform/whatsapp/shops/:shopId',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;
      const { shopId } = req.params as { shopId: string };
      const parsed = shopOverrideBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const shop = await prisma.shop.findUnique({ where: { id: shopId } });
      if (!shop) return reply.code(404).send({ error: 'NOT_FOUND' });
      const d = parsed.data;
      const config = await prisma.whatsAppShopConfig.upsert({
        where: { shopId },
        update: {
          ...(d.mode !== undefined ? { mode: d.mode as WhatsAppMode } : {}),
          ...(d.enabled !== undefined ? { enabled: d.enabled } : {}),
          ...(d.phoneNumberId !== undefined
            ? { phoneNumberId: d.phoneNumberId }
            : {}),
          ...(d.businessAccountId !== undefined
            ? { businessAccountId: d.businessAccountId }
            : {}),
          ...(d.accessToken !== undefined
            ? { accessToken: d.accessToken === '' ? null : d.accessToken }
            : {}),
        },
        create: {
          id: ulid(),
          shopId,
          mode: (d.mode as WhatsAppMode) ?? WhatsAppMode.SHARED,
          enabled: d.enabled ?? true,
          phoneNumberId: d.phoneNumberId ?? null,
          businessAccountId: d.businessAccountId ?? null,
          accessToken: d.accessToken === '' ? null : d.accessToken ?? null,
        },
      });
      return reply.send({
        config: _maskShopConfig(config),
      });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 3. Shop-side: read/write own config + browse messages
  // ───────────────────────────────────────────────────────────

  app.get(
    '/whatsapp/config',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      let cfg = await prisma.whatsAppShopConfig.findUnique({
        where: { shopId: user.shopId },
      });
      if (!cfg) {
        cfg = await prisma.whatsAppShopConfig.create({
          data: { id: ulid(), shopId: user.shopId },
        });
      }
      const platform = await prisma.whatsAppPlatformConfig.findUnique({
        where: { id: 'singleton' },
      });
      return reply.send({
        config: _maskShopConfig(cfg),
        platformEnabled: platform?.enabled ?? false,
      });
    },
  );

  /**
   * Owners flip per-event toggles + their owner-phone override here.
   * They cannot change `mode` / credentials — that's Super Admin only.
   */
  const shopSelfBody = z.object({
    enabled: z.boolean().optional(),
    notifyInvoice: z.boolean().optional(),
    notifyPayment: z.boolean().optional(),
    notifyReturn: z.boolean().optional(),
    notifyServiceStatus: z.boolean().optional(),
    notifyOwnerAlerts: z.boolean().optional(),
    notifyDailyDigest: z.boolean().optional(),
    notifyMarketing: z.boolean().optional(),
    ownerPhoneOverride: z.string().nullable().optional(),
  });
  app.patch(
    '/whatsapp/config',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'settings.manage');
      if (!user) return;
      const parsed = shopSelfBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const updated = await prisma.whatsAppShopConfig.upsert({
        where: { shopId: user.shopId },
        update: { ...parsed.data },
        create: {
          id: ulid(),
          shopId: user.shopId,
          ...parsed.data,
        },
      });
      return reply.send({ config: _maskShopConfig(updated) });
    },
  );

  app.get(
    '/whatsapp/messages',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const q = (req.query ?? {}) as { limit?: string; status?: string };
      const limit = Math.min(Math.max(Number(q.limit ?? 50), 1), 200);
      const rows = await prisma.whatsAppMessage.findMany({
        where: {
          shopId: user.shopId,
          ...(q.status && q.status !== 'ALL'
            ? { status: q.status as WhatsAppMessageStatus }
            : {}),
        },
        orderBy: { createdAt: 'desc' },
        take: limit,
      });
      return reply.send({ messages: rows });
    },
  );

  /**
   * POST /whatsapp/test — send the "owner_alert" template to a phone
   * the owner picks. Used from the Settings → WhatsApp page to verify
   * the configuration end-to-end.
   */
  const testBody = z.object({
    to: z.string().min(8).max(20),
  });
  app.post(
    '/whatsapp/test',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'settings.manage');
      if (!user) return;
      const parsed = testBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const result = await sendShopMessage({
        shopId: user.shopId,
        to: parsed.data.to,
        templateName: 'owner_alert',
        bodyVariables: [
          'Vybix WhatsApp test message',
          'Test',
          new Date().toISOString().slice(0, 16).replace('T', ' '),
        ],
        bodyPreview: 'Vybix WhatsApp test message',
        category: 'OWNER_ALERT',
      });
      return reply.send(result);
    },
  );

  // ───────────────────────────────────────────────────────────
  // 4. Templates browser
  // ───────────────────────────────────────────────────────────
  app.get(
    '/whatsapp/templates',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const rows = await prisma.whatsAppTemplate.findMany({
        where: { enabled: true },
        orderBy: { name: 'asc' },
      });
      return reply.send({ templates: rows });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 5. Platform usage dashboard
  // ───────────────────────────────────────────────────────────

  /**
   * GET /platform/whatsapp/usage?days=30
   *
   * Per-shop usage breakdown for the rolling N-day window. Used by the
   * Super Admin dashboard to bill / spot abuse / find shops that never
   * use WhatsApp despite being on shared mode.
   */
  app.get(
    '/platform/whatsapp/usage',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;
      const q = (req.query ?? {}) as { days?: string };
      const days = Math.min(Math.max(Number(q.days ?? 30), 1), 365);
      const since = new Date();
      since.setDate(since.getDate() - days);

      const rows = await prisma.$queryRaw<
        {
          shopId: string;
          name: string;
          mode: string;
          enabled: boolean;
          total: number | null;
          sent: number | null;
          delivered: number | null;
          read: number | null;
          failed: number | null;
        }[]
      >`
        SELECT s.id AS "shopId",
               s.name,
               COALESCE(c.mode::text, 'SHARED') AS mode,
               COALESCE(c.enabled, true)        AS enabled,
               COUNT(m.id)::int                                                AS total,
               SUM(CASE WHEN m.status IN ('SENT','DELIVERED','READ') THEN 1 ELSE 0 END)::int AS sent,
               SUM(CASE WHEN m.status IN ('DELIVERED','READ') THEN 1 ELSE 0 END)::int        AS delivered,
               SUM(CASE WHEN m.status = 'READ' THEN 1 ELSE 0 END)::int        AS read,
               SUM(CASE WHEN m.status = 'FAILED' THEN 1 ELSE 0 END)::int      AS failed
        FROM "Shop" s
        LEFT JOIN "WhatsAppShopConfig" c ON c."shopId" = s.id
        LEFT JOIN "WhatsAppMessage" m
          ON m."shopId" = s.id
          AND m."createdAt" >= ${since}
        GROUP BY s.id, s.name, c.mode, c.enabled
        ORDER BY total DESC NULLS LAST, s.name ASC
      `;

      const totals = rows.reduce(
        (a, r) => ({
          total: a.total + Number(r.total ?? 0),
          sent: a.sent + Number(r.sent ?? 0),
          delivered: a.delivered + Number(r.delivered ?? 0),
          read: a.read + Number(r.read ?? 0),
          failed: a.failed + Number(r.failed ?? 0),
        }),
        { total: 0, sent: 0, delivered: 0, read: 0, failed: 0 },
      );

      return reply.send({
        days,
        totals,
        shops: rows.map((r) => ({
          shopId: r.shopId,
          name: r.name,
          mode: r.mode,
          enabled: r.enabled,
          total: Number(r.total ?? 0),
          sent: Number(r.sent ?? 0),
          delivered: Number(r.delivered ?? 0),
          read: Number(r.read ?? 0),
          failed: Number(r.failed ?? 0),
        })),
      });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 6. Custom template CRUD (Super Admin)
  // ───────────────────────────────────────────────────────────

  app.get(
    '/platform/whatsapp/templates',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;
      const rows = await prisma.whatsAppTemplate.findMany({
        orderBy: [{ isSystem: 'desc' }, { name: 'asc' }],
      });
      return reply.send({ templates: rows });
    },
  );

  const templateBody = z.object({
    name: z
      .string()
      .min(3)
      .max(60)
      .regex(/^[a-z0-9_]+$/, 'lowercase letters, numbers and underscores only'),
    language: z.string().min(2).max(10).default('en'),
    category: z
      .enum(['UTILITY', 'MARKETING', 'AUTHENTICATION'])
      .default('UTILITY'),
    body: z.string().min(5).max(1024),
    variables: z.array(z.string()).default([]),
    metaStatus: z
      .enum(['PENDING', 'APPROVED', 'REJECTED', 'PAUSED'])
      .default('APPROVED'),
    enabled: z.boolean().default(true),
  });

  app.post(
    '/platform/whatsapp/templates',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;
      const parsed = templateBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const exists = await prisma.whatsAppTemplate.findUnique({
        where: { name: parsed.data.name },
      });
      if (exists) {
        return reply.code(409).send({ error: 'NAME_TAKEN' });
      }
      const created = await prisma.whatsAppTemplate.create({
        data: { ...parsed.data, isSystem: false },
      });
      return reply.code(201).send({ template: created });
    },
  );

  const templatePatchBody = templateBody.partial();
  app.patch(
    '/platform/whatsapp/templates/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;
      const { id } = req.params as { id: string };
      const existing = await prisma.whatsAppTemplate.findUnique({
        where: { id },
      });
      if (!existing) return reply.code(404).send({ error: 'NOT_FOUND' });
      // System templates: only `enabled` can be flipped. Editing the
      // body / name would desync from Meta's approval.
      const parsed = templatePatchBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const data = existing.isSystem
        ? { enabled: parsed.data.enabled }
        : parsed.data;
      const updated = await prisma.whatsAppTemplate.update({
        where: { id },
        data,
      });
      return reply.send({ template: updated });
    },
  );

  app.delete(
    '/platform/whatsapp/templates/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;
      const { id } = req.params as { id: string };
      const existing = await prisma.whatsAppTemplate.findUnique({
        where: { id },
      });
      if (!existing) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (existing.isSystem) {
        return reply
          .code(400)
          .send({ error: 'SYSTEM_TEMPLATE', message: 'Disable instead.' });
      }
      await prisma.whatsAppTemplate.delete({ where: { id } });
      return reply.send({ ok: true });
    },
  );

  // ───────────────────────────────────────────────────────────
  // 7. Marketing campaign — bulk send to a customer segment
  // ───────────────────────────────────────────────────────────

  /**
   * POST /whatsapp/campaigns
   *   {
   *     templateName: 'festival_offer_2026',
   *     bodyVariables: ['Diwali', 'Vybix Mobiles'],
   *     segment: 'ALL' | 'WITH_RECENT_PURCHASE' | 'NO_PURCHASE_30D',
   *     dryRun?: boolean,         // when true, skip actual send and
   *                               //   return the recipient preview list
   *   }
   *
   * Forced category = MARKETING — gated on `notifyMarketing`. Owners
   * have to enable it explicitly per shop.
   */
  const campaignBody = z.object({
    templateName: z.string().min(3),
    bodyVariables: z.array(z.string()).default([]),
    segment: z
      .enum(['ALL', 'WITH_RECENT_PURCHASE', 'NO_PURCHASE_30D'])
      .default('ALL'),
    dryRun: z.boolean().default(false),
  });

  app.post(
    '/whatsapp/campaigns',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'settings.manage');
      if (!user) return;
      const parsed = campaignBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const d = parsed.data;

      // Gate 1: shop must have marketing toggle enabled (Meta opt-in rule).
      const cfg = await prisma.whatsAppShopConfig.findUnique({
        where: { shopId: user.shopId },
      });
      if (!cfg?.notifyMarketing) {
        return reply.code(400).send({
          error: 'MARKETING_DISABLED',
          message:
            'Marketing is off for this shop. Enable it in Settings → WhatsApp.',
        });
      }
      // Gate 2: marketing campaigns require the ADVANCED WhatsApp tier.
      const shop = await prisma.shop.findUnique({
        where: { id: user.shopId },
        select: { plan: true, whatsappAddon: true },
      });
      if (
        !shop ||
        !isWhatsAppCategoryAllowed({
          plan: shop.plan,
          addon: shop.whatsappAddon,
          required: 'ADVANCED',
        })
      ) {
        return reply.code(402).send({
          error: 'PLAN_GATE',
          feature: 'whatsappMarketing',
          requiredAddon: 'ADVANCED',
          message:
            'Marketing campaigns need the WhatsApp Advanced add-on (₹499/mo).',
        });
      }

      // Resolve customer segment.
      const since30 = new Date();
      since30.setDate(since30.getDate() - 30);
      let recipients: { id: string; name: string; phone: string | null }[];
      if (d.segment === 'WITH_RECENT_PURCHASE') {
        recipients = await prisma.customer.findMany({
          where: {
            shopId: user.shopId,
            invoices: {
              some: {
                status: { not: 'CANCELLED' },
                issuedAt: { gte: since30 },
              },
            },
            phone: { not: '' },
          },
          select: { id: true, name: true, phone: true },
          take: 1000,
        });
      } else if (d.segment === 'NO_PURCHASE_30D') {
        recipients = await prisma.customer.findMany({
          where: {
            shopId: user.shopId,
            phone: { not: '' },
            invoices: {
              none: {
                status: { not: 'CANCELLED' },
                issuedAt: { gte: since30 },
              },
            },
          },
          select: { id: true, name: true, phone: true },
          take: 1000,
        });
      } else {
        recipients = await prisma.customer.findMany({
          where: { shopId: user.shopId, phone: { not: '' } },
          select: { id: true, name: true, phone: true },
          take: 1000,
        });
      }

      // Dry-run — just return the list so the owner can preview.
      if (d.dryRun) {
        return reply.send({
          dryRun: true,
          recipients: recipients.length,
          preview: recipients.slice(0, 25),
        });
      }

      // Actually send. Each iteration is fire-and-forget through
      // sender service → eventually consistent.
      let queued = 0;
      const { sendShopMessageBackground } = await import(
        '../lib/whatsapp/sender.js'
      );
      for (const c of recipients) {
        if (!c.phone) continue;
        sendShopMessageBackground({
          shopId: user.shopId,
          to: c.phone,
          recipientName: c.name,
          templateName: d.templateName,
          bodyVariables: [c.name, ...d.bodyVariables],
          bodyPreview: `Marketing: ${d.templateName} → ${c.name}`,
          category: 'MARKETING',
          entityType: 'Campaign',
          entityId: `${d.segment}-${Date.now()}`,
        });
        queued++;
      }

      return reply.send({
        dryRun: false,
        queued,
        segment: d.segment,
      });
    },
  );
}

/** Strip / mask sensitive shop-config fields for outbound responses. */
function _maskShopConfig(c: {
  id: string;
  shopId: string;
  mode: WhatsAppMode;
  enabled: boolean;
  phoneNumberId: string | null;
  businessAccountId: string | null;
  accessToken: string | null;
  notifyInvoice: boolean;
  notifyPayment: boolean;
  notifyReturn: boolean;
  notifyServiceStatus: boolean;
  notifyOwnerAlerts: boolean;
  notifyDailyDigest: boolean;
  notifyMarketing: boolean;
  ownerPhoneOverride: string | null;
}) {
  return {
    id: c.id,
    shopId: c.shopId,
    mode: c.mode,
    enabled: c.enabled,
    phoneNumberId: c.phoneNumberId,
    businessAccountId: c.businessAccountId,
    accessTokenSet: !!c.accessToken,
    accessTokenLast6: c.accessToken ? c.accessToken.slice(-6) : null,
    notifyInvoice: c.notifyInvoice,
    notifyPayment: c.notifyPayment,
    notifyReturn: c.notifyReturn,
    notifyServiceStatus: c.notifyServiceStatus,
    notifyOwnerAlerts: c.notifyOwnerAlerts,
    notifyDailyDigest: c.notifyDailyDigest,
    notifyMarketing: c.notifyMarketing,
    ownerPhoneOverride: c.ownerPhoneOverride,
  };
}
