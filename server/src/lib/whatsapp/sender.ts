import { ulid } from 'ulid';
import {
  WhatsAppMessageStatus,
  WhatsAppMode,
} from '@prisma/client';
import { prisma } from '../../prisma.js';
import {
  CloudCredentials,
  normalisePhone,
  sendTemplate,
  sendText,
} from './cloudApi.js';

/**
 * Per-event "kind" used as the WhatsAppMessage.category and to gate on
 * the shop's per-event opt-ins.
 */
export type WhatsAppEventCategory =
  | 'INVOICE'
  | 'PAYMENT'
  | 'RETURN'
  | 'SERVICE_STATUS'
  | 'OWNER_ALERT'
  | 'DAILY_DIGEST'
  | 'PAYMENT_REMINDER'
  | 'MARKETING'
  | 'OTHER';

export interface SendArgs {
  shopId: string;
  /** Customer / recipient — full or partial; we E.164-strip on the way out. */
  to: string;
  recipientName?: string | null;
  /** Pre-approved Meta template name. */
  templateName: string;
  /** Variables for {{1}}, {{2}}… in template body order. */
  bodyVariables?: string[];
  /** A human-readable copy of the body for the message log. */
  bodyPreview: string;
  /** Used for shop-side opt-in gating + analytics. */
  category: WhatsAppEventCategory;
  /** Optional pointer to the originating row. */
  entityType?: string;
  entityId?: string;
}

export interface SendOutcome {
  ok: boolean;
  reason?:
    | 'PLATFORM_DISABLED'
    | 'SHOP_DISABLED'
    | 'CATEGORY_DISABLED'
    | 'NO_RECIPIENT'
    | 'NO_CREDENTIALS'
    | 'META_ERROR'
    | 'NO_TEMPLATE';
  messageId?: string;
  wamid?: string;
}

/**
 * Looks up the credentials a shop should send through.  Order:
 *   1. Shop has DEDICATED mode + filled tokens → use them.
 *   2. Otherwise fall back to the platform-wide WABA.
 *   3. Returns null when no credentials are usable.
 */
export async function resolveCredentials(
  shopId: string,
): Promise<{
  shopConfigId: string;
  creds: CloudCredentials;
  mode: WhatsAppMode;
  enabled: boolean;
} | null> {
  // 1. Shop config (lazy-create on first send).
  let shopCfg = await prisma.whatsAppShopConfig.findUnique({
    where: { shopId },
  });
  if (!shopCfg) {
    shopCfg = await prisma.whatsAppShopConfig.create({
      data: { id: ulid(), shopId },
    });
  }

  // 2. Platform config singleton.
  const platform = await prisma.whatsAppPlatformConfig.upsert({
    where: { id: 'singleton' },
    update: {},
    create: { id: 'singleton' },
  });

  if (
    shopCfg.mode === WhatsAppMode.DEDICATED &&
    shopCfg.phoneNumberId &&
    shopCfg.accessToken
  ) {
    return {
      shopConfigId: shopCfg.id,
      creds: {
        phoneNumberId: shopCfg.phoneNumberId,
        accessToken: shopCfg.accessToken,
      },
      mode: WhatsAppMode.DEDICATED,
      enabled: shopCfg.enabled && platform.enabled === true,
    };
  }

  // SHARED — needs platform creds.
  if (!platform.enabled || !platform.phoneNumberId || !platform.accessToken) {
    return null;
  }
  return {
    shopConfigId: shopCfg.id,
    creds: {
      phoneNumberId: platform.phoneNumberId,
      accessToken: platform.accessToken,
    },
    mode: WhatsAppMode.SHARED,
    enabled: shopCfg.enabled,
  };
}

/**
 * Owners can mute specific event categories from Settings → WhatsApp.
 * This helper returns true only when both the shop config flag AND the
 * underlying mode is enabled.
 */
async function categoryEnabled(
  shopId: string,
  category: WhatsAppEventCategory,
): Promise<boolean> {
  const cfg = await prisma.whatsAppShopConfig.findUnique({
    where: { shopId },
    select: {
      enabled: true,
      notifyInvoice: true,
      notifyPayment: true,
      notifyReturn: true,
      notifyServiceStatus: true,
      notifyOwnerAlerts: true,
      notifyDailyDigest: true,
      notifyMarketing: true,
    },
  });
  if (!cfg || !cfg.enabled) return false;
  switch (category) {
    case 'INVOICE':
      return cfg.notifyInvoice;
    case 'PAYMENT':
    case 'PAYMENT_REMINDER':
      return cfg.notifyPayment;
    case 'RETURN':
      return cfg.notifyReturn;
    case 'SERVICE_STATUS':
      return cfg.notifyServiceStatus;
    case 'OWNER_ALERT':
      return cfg.notifyOwnerAlerts;
    case 'DAILY_DIGEST':
      return cfg.notifyDailyDigest;
    case 'MARKETING':
      return cfg.notifyMarketing;
    case 'OTHER':
      return true;
  }
}

/**
 * The single entry point for everything in the codebase that wants to
 * send a WhatsApp message. Caller doesn't need to know about platform
 * vs dedicated mode, opt-ins, or how Meta works — this function:
 *
 *   • Validates the recipient.
 *   • Checks shop-level + category-level opt-ins.
 *   • Picks the right credentials.
 *   • Logs a QUEUED row to WhatsAppMessage.
 *   • Calls Meta.
 *   • Updates the row to SENT or FAILED.
 *
 * It NEVER throws — failures return `{ ok:false, reason:'…' }` so call
 * sites in the middle of business transactions don't ever roll back
 * because of a messaging glitch.
 */
export async function sendShopMessage(args: SendArgs): Promise<SendOutcome> {
  // ── 0. Recipient sanity ─────────────────────────────────────
  const recipient = normalisePhone(args.to ?? '');
  if (recipient.length < 8) {
    return { ok: false, reason: 'NO_RECIPIENT' };
  }

  // ── 1. Per-category opt-in ──────────────────────────────────
  if (!(await categoryEnabled(args.shopId, args.category))) {
    return { ok: false, reason: 'CATEGORY_DISABLED' };
  }

  // ── 2. Resolve credentials ─────────────────────────────────
  const resolved = await resolveCredentials(args.shopId);
  if (!resolved) {
    return { ok: false, reason: 'NO_CREDENTIALS' };
  }
  if (!resolved.enabled) {
    return { ok: false, reason: 'SHOP_DISABLED' };
  }

  // ── 3. Check the template exists + is enabled ──────────────
  const template = await prisma.whatsAppTemplate.findUnique({
    where: { name: args.templateName },
  });
  if (!template || !template.enabled) {
    return { ok: false, reason: 'NO_TEMPLATE' };
  }

  // ── 4. Persist a QUEUED row first so we always have a trail ─
  const messageId = ulid();
  await prisma.whatsAppMessage.create({
    data: {
      id: messageId,
      shopId: args.shopId,
      shopConfigId: resolved.shopConfigId,
      recipient,
      recipientName: args.recipientName ?? null,
      templateName: args.templateName,
      category: args.category,
      bodyPreview: args.bodyPreview,
      status: WhatsAppMessageStatus.QUEUED,
      attempts: 0,
      entityType: args.entityType ?? null,
      entityId: args.entityId ?? null,
    },
  });

  // ── 5. Send via Meta ───────────────────────────────────────
  const result = await sendTemplate({
    creds: resolved.creds,
    to: recipient,
    templateName: args.templateName,
    language: template.language,
    bodyVariables: args.bodyVariables,
  });

  if (result.ok) {
    await prisma.whatsAppMessage.update({
      where: { id: messageId },
      data: {
        status: WhatsAppMessageStatus.SENT,
        wamid: result.wamid,
        sentAt: new Date(),
        attempts: 1,
      },
    });
    return { ok: true, messageId, wamid: result.wamid };
  } else {
    await prisma.whatsAppMessage.update({
      where: { id: messageId },
      data: {
        status: WhatsAppMessageStatus.FAILED,
        errorCode: result.error?.code,
        errorMessage: result.error?.message?.slice(0, 500),
        failedAt: new Date(),
        attempts: 1,
      },
    });
    return { ok: false, reason: 'META_ERROR', messageId };
  }
}

/**
 * Convenience wrapper for free-form text — used for owner alerts when
 * we want to push real-time information that doesn't fit a fixed
 * template (and the shop has explicitly enabled OWNER_ALERT).
 */
export async function sendOwnerText(args: {
  shopId: string;
  to: string;
  body: string;
  entityType?: string;
  entityId?: string;
}): Promise<SendOutcome> {
  const recipient = normalisePhone(args.to ?? '');
  if (recipient.length < 8) return { ok: false, reason: 'NO_RECIPIENT' };
  if (!(await categoryEnabled(args.shopId, 'OWNER_ALERT'))) {
    return { ok: false, reason: 'CATEGORY_DISABLED' };
  }
  const resolved = await resolveCredentials(args.shopId);
  if (!resolved) return { ok: false, reason: 'NO_CREDENTIALS' };
  if (!resolved.enabled) return { ok: false, reason: 'SHOP_DISABLED' };

  const messageId = ulid();
  await prisma.whatsAppMessage.create({
    data: {
      id: messageId,
      shopId: args.shopId,
      shopConfigId: resolved.shopConfigId,
      recipient,
      templateName: null,
      category: 'OWNER_ALERT',
      bodyPreview: args.body.slice(0, 1000),
      status: WhatsAppMessageStatus.QUEUED,
      attempts: 0,
      entityType: args.entityType ?? null,
      entityId: args.entityId ?? null,
    },
  });

  const result = await sendText({
    creds: resolved.creds,
    to: recipient,
    body: args.body,
  });

  if (result.ok) {
    await prisma.whatsAppMessage.update({
      where: { id: messageId },
      data: {
        status: WhatsAppMessageStatus.SENT,
        wamid: result.wamid,
        sentAt: new Date(),
        attempts: 1,
      },
    });
    return { ok: true, messageId, wamid: result.wamid };
  } else {
    await prisma.whatsAppMessage.update({
      where: { id: messageId },
      data: {
        status: WhatsAppMessageStatus.FAILED,
        errorCode: result.error?.code,
        errorMessage: result.error?.message?.slice(0, 500),
        failedAt: new Date(),
        attempts: 1,
      },
    });
    return { ok: false, reason: 'META_ERROR', messageId };
  }
}

/**
 * Fire-and-forget wrapper — never blocks the caller, never throws.
 * Use this from inside a Prisma transaction's `.then` / after-commit
 * hook so messaging glitches never roll a real business action back.
 */
export function sendShopMessageBackground(args: SendArgs): void {
  sendShopMessage(args).catch((e) => {
    // eslint-disable-next-line no-console
    console.warn('[whatsapp] background send failed:', e);
  });
}
