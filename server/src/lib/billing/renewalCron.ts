import cron from 'node-cron';
import { logActivity } from '../activityLogger.js';
import { sendOwnerText } from '../whatsapp/sender.js';
import { prisma } from '../../prisma.js';

/**
 * Subscription renewal lifecycle.
 *
 * Runs every day at 04:00 IST = 22:30 UTC. Three things:
 *
 *   1. **Trial expiry** — `FREE_TRIAL` shops past `subscriptionUntil`
 *      flip to `CANCELLED`. The mobile trial-expired block UI takes
 *      over the experience.
 *
 *   2. **Paid renewal due** — `ACTIVE` shops whose `planRenewsAt` is
 *      within 7 days get a soft-reminder (banner-only, plus an
 *      `owner_alert` WhatsApp message via the activity log). At this
 *      stage they're still using their plan normally.
 *
 *   3. **Paid renewal lapsed** — `ACTIVE` shops past `planRenewsAt +
 *      gracePeriod (3 days)` flip to `SUSPENDED`. Server-side gates
 *      drop them to GROWTH features. Customer gets a "your plan
 *      lapsed" alert + the in-app trial-expired block (because the
 *      mobile state checks `subscriptionUntil` which we update to
 *      match `planRenewsAt`).
 *
 * Idempotent — running twice in the same day is safe.
 */
export function startRenewalCron(): void {
  // 22:30 UTC = 04:00 IST every day
  cron.schedule(
    '30 22 * * *',
    () => {
      runRenewalSweep().catch((e) =>
        // eslint-disable-next-line no-console
        console.warn('[renewal-cron]', e),
      );
    },
    { timezone: 'UTC' },
  );
  // eslint-disable-next-line no-console
  console.log('[renewal-cron] daily-04:00-IST registered');
}

const GRACE_DAYS = 3;
const REMINDER_DAYS = 7;

export async function runRenewalSweep(): Promise<{
  trialsExpired: number;
  remindersSent: number;
  plansSuspended: number;
}> {
  const now = new Date();
  const graceCutoff = new Date(
    now.getTime() - GRACE_DAYS * 24 * 60 * 60 * 1000,
  );
  const reminderHorizon = new Date(
    now.getTime() + REMINDER_DAYS * 24 * 60 * 60 * 1000,
  );

  // ── 1. Trials whose subscriptionUntil has passed ───────────
  const expiredTrials = await prisma.shop.findMany({
    where: {
      subscriptionStatus: 'FREE_TRIAL',
      subscriptionUntil: { not: null, lte: now },
    },
    select: { id: true, name: true, ownerPhone: true },
  });
  for (const s of expiredTrials) {
    await prisma.shop.update({
      where: { id: s.id },
      data: { subscriptionStatus: 'CANCELLED' },
    });
    await logActivity({
      shopId: s.id,
      kind: 'SETTINGS_CHANGE',
      severity: 'WARN',
      summary: `Trial expired — shop is now CANCELLED until upgrade.`,
      detail: { event: 'TRIAL_EXPIRED' },
    });
    if (s.ownerPhone) {
      await sendOwnerText({
        shopId: s.id,
        to: s.ownerPhone,
        body:
          `Your Vybix Smart Invoice free trial has ended. Open the ` +
          `app and pick a plan to keep billing your customers — your ` +
          `data is safely preserved.`,
      });
    }
  }

  // ── 2. Paid plans renewing within 7 days — soft reminder ───
  const upcoming = await prisma.shop.findMany({
    where: {
      subscriptionStatus: 'ACTIVE',
      planRenewsAt: { gte: now, lte: reminderHorizon },
    },
    select: {
      id: true,
      name: true,
      ownerPhone: true,
      planRenewsAt: true,
      plan: true,
    },
  });
  for (const s of upcoming) {
    const days = Math.max(
      0,
      Math.ceil(
        (s.planRenewsAt!.getTime() - now.getTime()) /
          (24 * 60 * 60 * 1000),
      ),
    );
    if (s.ownerPhone) {
      await sendOwnerText({
        shopId: s.id,
        to: s.ownerPhone,
        body:
          `Heads-up: your Vybix ${s.plan} plan renews in ${days} day` +
          `${days === 1 ? '' : 's'}. Open the app → Settings → ` +
          `Subscription to renew or change plans.`,
      });
    }
  }

  // ── 3. Paid plans past grace period — suspend ──────────────
  const lapsed = await prisma.shop.findMany({
    where: {
      subscriptionStatus: 'ACTIVE',
      planRenewsAt: { not: null, lte: graceCutoff },
    },
    select: { id: true, name: true, ownerPhone: true, plan: true },
  });
  for (const s of lapsed) {
    await prisma.shop.update({
      where: { id: s.id },
      data: { subscriptionStatus: 'SUSPENDED' },
    });
    // NOTE: severity intentionally WARN (not ALERT) to avoid the
    // activityLogger auto-firing the generic `owner_alert` template
    // on top of the plan-specific sendOwnerText below.
    await logActivity({
      shopId: s.id,
      kind: 'SETTINGS_CHANGE',
      severity: 'WARN',
      summary:
        `Plan lapsed past ${GRACE_DAYS}-day grace. Shop is now SUSPENDED ` +
        `(GROWTH features only).`,
      detail: { event: 'PLAN_SUSPENDED', previousPlan: s.plan },
    });
    if (s.ownerPhone) {
      await sendOwnerText({
        shopId: s.id,
        to: s.ownerPhone,
        body:
          `Your Vybix ${s.plan} plan has lapsed and is now SUSPENDED. ` +
          `You're temporarily on GROWTH features. Renew from Settings ` +
          `→ Subscription to restore full access.`,
      });
    }
  }

  return {
    trialsExpired: expiredTrials.length,
    remindersSent: upcoming.length,
    plansSuspended: lapsed.length,
  };
}
