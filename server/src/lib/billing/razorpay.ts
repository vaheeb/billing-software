import crypto from 'node:crypto';
import { prisma } from '../../prisma.js';

/**
 * Razorpay Payment Links — REST-only, no SDK. Lets the desktop client
 * open the payment URL in the customer's default browser, no WebView
 * gymnastics needed.
 */

const API_BASE = 'https://api.razorpay.com/v1';

export interface RazorpayCreds {
  keyId: string;
  keySecret: string;
  webhookSecret: string | null;
  callbackUrl: string | null;
}

/**
 * Reads the active Razorpay credentials from the singleton config.
 * Honours the `mode` field (TEST vs LIVE) so the platform admin can
 * flip between them without redeploying.
 */
export async function getRazorpayCreds(): Promise<RazorpayCreds | null> {
  const cfg = await prisma.razorpayConfig.findUnique({
    where: { id: 'singleton' },
  });
  if (!cfg || !cfg.enabled) return null;
  const live = cfg.mode === 'LIVE';
  const keyId = live ? cfg.liveKeyId : cfg.testKeyId;
  const keySecret = live ? cfg.liveKeySecret : cfg.testKeySecret;
  if (!keyId || !keySecret) return null;
  return {
    keyId,
    keySecret,
    webhookSecret: cfg.webhookSecret,
    callbackUrl: cfg.callbackUrl,
  };
}

interface CreatePaymentLinkArgs {
  creds: RazorpayCreds;
  amount: number; // ₹ — we convert to paise inside.
  description: string;
  /** Stamped on the link + webhook. We round-trip our own metadata. */
  notes: Record<string, string>;
  customerName?: string | null;
  customerPhone?: string | null;
  customerEmail?: string | null;
}

export interface PaymentLinkResult {
  ok: boolean;
  /** Razorpay payment_link id (plink_xxx). */
  id?: string;
  /** Hosted checkout URL. */
  shortUrl?: string;
  error?: { code: string; message: string };
}

export async function createPaymentLink(
  args: CreatePaymentLinkArgs,
): Promise<PaymentLinkResult> {
  try {
    const auth = Buffer.from(
      `${args.creds.keyId}:${args.creds.keySecret}`,
    ).toString('base64');
    const body = {
      amount: Math.round(args.amount * 100), // paise
      currency: 'INR',
      accept_partial: false,
      description: args.description,
      customer: {
        name: args.customerName ?? 'Vybix Customer',
        contact: args.customerPhone ?? undefined,
        email: args.customerEmail ?? undefined,
      },
      notify: { sms: !!args.customerPhone, email: !!args.customerEmail },
      reminder_enable: true,
      notes: args.notes,
      callback_url: args.creds.callbackUrl ?? undefined,
      callback_method: args.creds.callbackUrl ? 'get' : undefined,
    };
    const res = await fetch(`${API_BASE}/payment_links`, {
      method: 'POST',
      headers: {
        Authorization: `Basic ${auth}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(body),
    });
    const json = (await res.json().catch(() => ({}))) as Record<
      string,
      unknown
    >;
    if (!res.ok) {
      const err = (json as { error?: { code?: string; description?: string } })
        .error;
      return {
        ok: false,
        error: {
          code: err?.code ?? `HTTP_${res.status}`,
          message: err?.description ?? `Razorpay ${res.status}`,
        },
      };
    }
    return {
      ok: true,
      id: json['id'] as string,
      shortUrl: json['short_url'] as string,
    };
  } catch (e) {
    return {
      ok: false,
      error: { code: 'NETWORK', message: (e as Error).message },
    };
  }
}

export interface RefundResult {
  ok: boolean;
  refundId?: string;
  error?: { code: string; message: string };
}

export async function refundPayment(args: {
  creds: RazorpayCreds;
  paymentId: string;
  amount: number; // ₹
  notes?: Record<string, string>;
}): Promise<RefundResult> {
  try {
    const auth = Buffer.from(
      `${args.creds.keyId}:${args.creds.keySecret}`,
    ).toString('base64');
    const res = await fetch(
      `${API_BASE}/payments/${args.paymentId}/refund`,
      {
        method: 'POST',
        headers: {
          Authorization: `Basic ${auth}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          amount: Math.round(args.amount * 100),
          notes: args.notes ?? {},
        }),
      },
    );
    const json = (await res.json().catch(() => ({}))) as Record<
      string,
      unknown
    >;
    if (!res.ok) {
      const err = (json as { error?: { code?: string; description?: string } })
        .error;
      return {
        ok: false,
        error: {
          code: err?.code ?? `HTTP_${res.status}`,
          message: err?.description ?? `Razorpay refund ${res.status}`,
        },
      };
    }
    return { ok: true, refundId: json['id'] as string };
  } catch (e) {
    return {
      ok: false,
      error: { code: 'NETWORK', message: (e as Error).message },
    };
  }
}

/**
 * Webhook signature verification. Razorpay signs the body with our
 * `webhookSecret` using HMAC-SHA256 hex.
 */
export function verifyWebhookSignature(args: {
  rawBody: string;
  signatureHeader: string | undefined;
  webhookSecret: string;
}): boolean {
  if (!args.signatureHeader) return false;
  const hmac = crypto
    .createHmac('sha256', args.webhookSecret)
    .update(args.rawBody)
    .digest('hex');
  // constant-time compare
  try {
    return crypto.timingSafeEqual(
      Buffer.from(hmac, 'hex'),
      Buffer.from(args.signatureHeader, 'hex'),
    );
  } catch {
    return false;
  }
}
