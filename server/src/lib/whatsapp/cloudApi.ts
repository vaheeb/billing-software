/**
 * Thin Meta Cloud API client.
 *
 * Handles only the three things we need today:
 *   1. POST /messages — send a template message
 *   2. POST /messages — send a free-form text (used for owner alerts)
 *   3. Webhook verify (GET) + parse (POST)
 *
 * No SDK dependency — Meta's API is small enough that fetch + types
 * gives us everything without surprise breakage from a 3rd-party lib.
 */

const API_VERSION = 'v20.0';
const API_BASE = `https://graph.facebook.com/${API_VERSION}`;

export interface CloudCredentials {
  phoneNumberId: string;
  accessToken: string;
}

export interface TemplateVariable {
  text: string;
}

export interface SendTemplateArgs {
  creds: CloudCredentials;
  to: string;          // E.164 without leading +, e.g. "919876543210"
  templateName: string;
  language?: string;   // default "en"
  bodyVariables?: string[]; // values for {{1}}, {{2}}…
}

export interface SendTextArgs {
  creds: CloudCredentials;
  to: string;
  body: string;
}

export interface CloudApiError {
  /** Meta error code or HTTP status */
  code: string;
  message: string;
  /** Raw response body, useful for debugging */
  raw?: unknown;
}

export interface SendResult {
  ok: boolean;
  /** Returned wamid on success — null on failure */
  wamid?: string;
  error?: CloudApiError;
}

/** Strip non-digits, drop leading + so Meta accepts the number. */
export function normalisePhone(raw: string): string {
  return raw.replace(/\D+/g, '');
}

export async function sendTemplate(args: SendTemplateArgs): Promise<SendResult> {
  const body = {
    messaging_product: 'whatsapp',
    to: normalisePhone(args.to),
    type: 'template',
    template: {
      name: args.templateName,
      language: { code: args.language ?? 'en' },
      components: args.bodyVariables && args.bodyVariables.length > 0
        ? [
            {
              type: 'body',
              parameters: args.bodyVariables.map((v) => ({
                type: 'text',
                text: v,
              })),
            },
          ]
        : undefined,
    },
  };
  return _send(args.creds, body);
}

export async function sendText(args: SendTextArgs): Promise<SendResult> {
  const body = {
    messaging_product: 'whatsapp',
    to: normalisePhone(args.to),
    type: 'text',
    text: { body: args.body, preview_url: false },
  };
  return _send(args.creds, body);
}

async function _send(
  creds: CloudCredentials,
  payload: unknown,
): Promise<SendResult> {
  try {
    const res = await fetch(
      `${API_BASE}/${creds.phoneNumberId}/messages`,
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${creds.accessToken}`,
        },
        body: JSON.stringify(payload),
      },
    );
    const json = (await res.json().catch(() => ({}))) as Record<string, unknown>;
    if (!res.ok) {
      const err = (json as { error?: { code?: number; message?: string } })
        .error;
      return {
        ok: false,
        error: {
          code: String(err?.code ?? res.status),
          message: err?.message ?? `HTTP ${res.status}`,
          raw: json,
        },
      };
    }
    const wamid =
      (json as { messages?: { id: string }[] }).messages?.[0]?.id ?? undefined;
    if (!wamid) {
      return {
        ok: false,
        error: {
          code: 'NO_WAMID',
          message: 'Meta accepted the request but did not return a message id.',
          raw: json,
        },
      };
    }
    return { ok: true, wamid };
  } catch (e) {
    return {
      ok: false,
      error: {
        code: 'NETWORK',
        message: (e as Error).message,
        raw: e,
      },
    };
  }
}

/**
 * Webhook GET verification handshake — Meta calls this once when the
 * URL is registered. Compare `hub.verify_token` against the value we
 * configured in the platform settings.
 */
export function verifyWebhook(args: {
  query: Record<string, unknown>;
  expectedToken: string;
}): { ok: true; challenge: string } | { ok: false } {
  const mode = args.query['hub.mode'];
  const token = args.query['hub.verify_token'];
  const challenge = args.query['hub.challenge'];
  if (
    mode === 'subscribe' &&
    typeof token === 'string' &&
    token === args.expectedToken &&
    typeof challenge === 'string'
  ) {
    return { ok: true, challenge };
  }
  return { ok: false };
}

/**
 * Status-update payload from the webhook. Meta sends one of:
 *   sent / delivered / read / failed.
 */
export interface ParsedStatusUpdate {
  wamid: string;
  status: 'sent' | 'delivered' | 'read' | 'failed';
  timestamp: Date;
  recipient: string;
  errorCode?: string;
  errorMessage?: string;
}

/** Pull every status update out of a Meta webhook POST body. */
export function parseStatusUpdates(body: unknown): ParsedStatusUpdate[] {
  const out: ParsedStatusUpdate[] = [];
  try {
    const entries =
      (body as { entry?: { changes?: { value?: Record<string, unknown> }[] }[] })
        .entry ?? [];
    for (const entry of entries) {
      for (const change of entry.changes ?? []) {
        const statuses = (
          change.value as
            | {
                statuses?: {
                  id: string;
                  status: string;
                  timestamp: string;
                  recipient_id: string;
                  errors?: { code?: number; title?: string; message?: string }[];
                }[];
              }
            | undefined
        )?.statuses;
        if (!statuses) continue;
        for (const s of statuses) {
          if (
            s.status === 'sent' ||
            s.status === 'delivered' ||
            s.status === 'read' ||
            s.status === 'failed'
          ) {
            out.push({
              wamid: s.id,
              status: s.status,
              timestamp: new Date(Number(s.timestamp) * 1000),
              recipient: s.recipient_id,
              errorCode: s.errors?.[0]?.code
                ? String(s.errors[0].code)
                : undefined,
              errorMessage:
                s.errors?.[0]?.message ?? s.errors?.[0]?.title,
            });
          }
        }
      }
    }
  } catch {
    // Meta payloads vary slightly across event types — silently ignore
    // anything we don't recognise rather than throwing.
  }
  return out;
}
