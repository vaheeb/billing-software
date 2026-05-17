import { ulid } from 'ulid';
import { ActivityKind, ActivitySeverity, Prisma } from '@prisma/client';
import { prisma } from '../prisma.js';
import { sendShopMessageBackground } from './whatsapp/sender.js';

/**
 * Per-shop owner-alert coalescer.
 *
 * The first ALERT in a 5-minute rolling window fires immediately
 * (owners need to know fast). Any subsequent ALERTs for the same
 * shop within that window are queued and then flushed as a single
 * "N alerts in last 5 min" digest at the end of the window. This
 * avoids spamming the owner when several gates trip in a burst
 * (e.g. nightly stock audit + payment overdue + price guard rail
 * all fire together).
 */
const COALESCE_MS = 5 * 60 * 1000;
interface AlertWindow {
  // Buffered summaries for the digest.
  pending: string[];
  // Timer that flushes the digest when the window closes.
  timer: NodeJS.Timeout;
  // Phone + recipient + branch to use when flushing.
  phone: string;
  recipientName: string;
  branchName: string;
}
const alertWindows = new Map<string, AlertWindow>();

function flushAlertWindow(shopId: string): void {
  const win = alertWindows.get(shopId);
  if (!win) return;
  alertWindows.delete(shopId);
  if (win.pending.length === 0) return;
  const time = new Date().toISOString().slice(0, 16).replace('T', ' ');
  const summary =
    win.pending.length === 1
      ? win.pending[0]
      : `${win.pending.length} alerts: ` +
        win.pending.map((s, i) => `${i + 1}) ${s}`).join(' | ');
  sendShopMessageBackground({
    shopId,
    to: win.phone,
    recipientName: win.recipientName,
    templateName: 'owner_alert',
    bodyVariables: [summary.slice(0, 800), win.branchName, time],
    bodyPreview: `[Vybix alert] ${summary}`,
    category: 'OWNER_ALERT',
  });
}

export interface LogActivityArgs {
  /// Pass a tx to ride along inside an existing transaction; pass nothing
  /// to write directly via the global prisma client.
  tx?: Prisma.TransactionClient;
  shopId: string;
  branchId?: string | null;
  userId?: string | null;
  kind: ActivityKind;
  severity?: ActivitySeverity;
  entityType?: string | null;
  entityId?: string | null;
  summary: string;
  detail?: Record<string, unknown> | null;
}

/**
 * Single entry point used everywhere we want to record "something
 * happened in the shop". Failures are swallowed (logged + continued)
 * so an audit-log glitch never breaks a real business action.
 */
export async function logActivity(args: LogActivityArgs): Promise<void> {
  const client = args.tx ?? prisma;
  try {
    await client.activityLog.create({
      data: {
        id: ulid(),
        shopId: args.shopId,
        branchId: args.branchId ?? null,
        userId: args.userId ?? null,
        kind: args.kind,
        severity: args.severity ?? ActivitySeverity.INFO,
        entityType: args.entityType ?? null,
        entityId: args.entityId ?? null,
        summary: args.summary,
        detail: args.detail
          ? (args.detail as Prisma.InputJsonValue)
          : Prisma.JsonNull,
      },
    });

    // ── Pipe ALERT rows to the owner's WhatsApp ─────────────────
    // Best-effort, post-commit. Gated on the shop's WhatsApp config
    // (notifyOwnerAlerts + valid owner phone) inside the sender.
    if (args.severity === ActivitySeverity.ALERT) {
      // Resolve owner phone — config override first, else Shop.ownerPhone.
      const shop = await prisma.shop.findUnique({
        where: { id: args.shopId },
        select: {
          ownerPhone: true,
          name: true,
          whatsAppConfig: { select: { ownerPhoneOverride: true } },
        },
      });
      const phone =
        shop?.whatsAppConfig?.ownerPhoneOverride ??
        shop?.ownerPhone ??
        '';
      if (phone) {
        const branchName = args.branchId
          ? (
              await prisma.branch.findUnique({
                where: { id: args.branchId },
                select: { name: true, code: true },
              })
            )?.name ?? 'Main'
          : 'Main';
        const time = new Date()
          .toISOString()
          .slice(0, 16)
          .replace('T', ' ');
        const recipientName = shop?.name ?? 'Owner';
        const existing = alertWindows.get(args.shopId);
        if (!existing) {
          // First alert in the window — send immediately + open a
          // 5-min coalescing window for any followups.
          sendShopMessageBackground({
            shopId: args.shopId,
            to: phone,
            recipientName,
            templateName: 'owner_alert',
            bodyVariables: [
              args.summary.slice(0, 200),
              branchName,
              time,
            ],
            bodyPreview: `[Vybix alert] ${args.summary}`,
            category: 'OWNER_ALERT',
            entityType: args.entityType ?? undefined,
            entityId: args.entityId ?? undefined,
          });
          const timer = setTimeout(() => {
            flushAlertWindow(args.shopId);
          }, COALESCE_MS);
          // Don't keep the event loop alive just for this timer.
          if (typeof timer.unref === 'function') timer.unref();
          alertWindows.set(args.shopId, {
            pending: [],
            timer,
            phone,
            recipientName,
            branchName,
          });
        } else {
          // Coalesce — append to digest, will flush when window closes.
          existing.pending.push(args.summary);
        }
      }
    }
  } catch (e) {
    // Never throw from the audit path — it shouldn't be able to fail
    // the surrounding transaction.
    // eslint-disable-next-line no-console
    console.warn('[ActivityLog] failed to write entry:', e);
  }
}

/**
 * Helper: given a freshly-created invoice's discount + subtotal +
 * the shop's owner-set thresholds, decide whether the discount is
 * "unusual" enough to flag. Returns null when nothing's wrong.
 */
export function evaluateUnusualDiscount(args: {
  discount: number;
  subtotal: number;
  pctThreshold: number;
  amountThreshold: number;
}): { reason: string; pct: number } | null {
  if (args.discount <= 0 || args.subtotal <= 0) return null;
  const pct = (args.discount / args.subtotal) * 100;
  const overPct = pct > args.pctThreshold;
  const overAmount = args.discount > args.amountThreshold;
  if (!overPct && !overAmount) return null;
  const reasons = [
    overPct ? `${pct.toFixed(1)}% (limit ${args.pctThreshold}%)` : null,
    overAmount
      ? `₹${args.discount.toFixed(0)} (limit ₹${args.amountThreshold})`
      : null,
  ].filter(Boolean);
  return { reason: reasons.join(' & '), pct };
}
