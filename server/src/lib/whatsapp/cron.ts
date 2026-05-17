import cron from 'node-cron';
import { prisma } from '../../prisma.js';
import { sendShopMessageBackground } from './sender.js';

/**
 * Boots the WhatsApp scheduler. Two jobs today:
 *
 *   • Daily digest    — 09:00 IST, owner gets yesterday's profit numbers.
 *   • Payment reminder — 09:30 IST, customers with credit ≥ 7 days old.
 *
 * Cron strings use the server's local TZ. We construct IST times by
 * subtracting 5h30 from the desired IST hour and using UTC mode. Set
 * `TZ=UTC` in the server env to make the offset stable.
 */
export function startWhatsAppCron(): void {
  // Daily digest @ 09:00 IST = 03:30 UTC
  cron.schedule(
    '30 3 * * *',
    () => {
      runDailyDigest().catch((e) =>
        // eslint-disable-next-line no-console
        console.warn('[whatsapp-cron] daily digest failed', e),
      );
    },
    { timezone: 'UTC' },
  );

  // Payment reminders @ 09:30 IST = 04:00 UTC
  cron.schedule(
    '0 4 * * *',
    () => {
      runPaymentReminders().catch((e) =>
        // eslint-disable-next-line no-console
        console.warn('[whatsapp-cron] payment reminders failed', e),
      );
    },
    { timezone: 'UTC' },
  );

  // eslint-disable-next-line no-console
  console.log('[whatsapp-cron] daily-digest 09:00 IST + payment-reminders 09:30 IST registered');
}

/**
 * Runs the daily digest. For every shop with `notifyDailyDigest = true`
 * AND a resolvable owner phone, computes yesterday's net profit (IST
 * date) and fires a free-form text via owner_alert template.
 */
export async function runDailyDigest(): Promise<void> {
  const shops = await prisma.whatsAppShopConfig.findMany({
    where: { notifyDailyDigest: true, enabled: true },
    include: {
      shop: { select: { id: true, name: true, ownerPhone: true } },
    },
  });
  if (shops.length === 0) return;

  // Yesterday in IST
  const now = new Date();
  const ist = new Date(now.getTime() + 5.5 * 60 * 60 * 1000);
  ist.setUTCDate(ist.getUTCDate() - 1);
  const dayStart = new Date(
    Date.UTC(ist.getUTCFullYear(), ist.getUTCMonth(), ist.getUTCDate()),
  );
  const dayEnd = new Date(dayStart);
  dayEnd.setUTCHours(23, 59, 59, 999);

  for (const cfg of shops) {
    const phone = cfg.ownerPhoneOverride ?? cfg.shop.ownerPhone;
    if (!phone) continue;

    const [salesAgg, profitRow, expensesAgg, returnsAgg] = await Promise.all([
      prisma.invoice.aggregate({
        where: {
          shopId: cfg.shopId,
          status: { not: 'CANCELLED' },
          issuedAt: { gte: dayStart, lte: dayEnd },
        },
        _sum: { total: true },
        _count: { _all: true },
      }),
      prisma.$queryRaw<{ revenue: number | null; cost: number | null }[]>`
        SELECT SUM(il."lineTotal")::float AS revenue,
               SUM(il.quantity * COALESCE(p."costPrice", 0))::float AS cost
        FROM "InvoiceLine" il
        JOIN "Invoice" inv ON inv.id = il."invoiceId"
        JOIN "Product" p ON p.id = il."productId"
        WHERE inv."shopId" = ${cfg.shopId}
          AND inv."status" != 'CANCELLED'
          AND inv."issuedAt" >= ${dayStart}
          AND inv."issuedAt" <= ${dayEnd}
      `,
      prisma.expense.aggregate({
        where: {
          shopId: cfg.shopId,
          spentAt: { gte: dayStart, lte: dayEnd },
        },
        _sum: { amount: true },
      }),
      prisma.salesReturn.aggregate({
        where: {
          shopId: cfg.shopId,
          createdAt: { gte: dayStart, lte: dayEnd },
        },
        _sum: { totalRefund: true },
      }),
    ]);

    const sales = Number(salesAgg._sum.total ?? 0);
    const cost = Number(profitRow[0]?.cost ?? 0);
    const expenses = Number(expensesAgg._sum.amount ?? 0);
    const refunds = Number(returnsAgg._sum.totalRefund ?? 0);
    const net = sales - cost - refunds - expenses;

    // Skip silent days — no nag for shops that didn't trade.
    if (salesAgg._count._all === 0 && expenses === 0) continue;

    const summary = `Yesterday: ₹${sales.toFixed(0)} sales, ₹${expenses.toFixed(0)} expenses, ₹${refunds.toFixed(0)} refunds → net ₹${net.toFixed(0)}.`;
    const time = new Date()
      .toISOString()
      .slice(0, 16)
      .replace('T', ' ');
    sendShopMessageBackground({
      shopId: cfg.shopId,
      to: phone,
      recipientName: cfg.shop.name,
      templateName: 'owner_alert',
      bodyVariables: [summary.slice(0, 200), 'Daily digest', time],
      bodyPreview: `[Daily digest] ${summary}`,
      category: 'DAILY_DIGEST',
      entityType: 'DailyDigest',
      entityId: dayStart.toISOString().slice(0, 10),
    });
  }
}

/**
 * Sends payment reminders to customers whose invoices are still in
 * CREDIT or PARTIALLY_PAID state ≥ 7 days after issue and have an
 * unpaid balance > ₹50. Capped at 200 reminders per cron pass to stay
 * inside Meta's per-second limits even on huge shops.
 */
export async function runPaymentReminders(): Promise<void> {
  const cutoff = new Date();
  cutoff.setDate(cutoff.getDate() - 7);

  const due = await prisma.invoice.findMany({
    where: {
      status: { in: ['ISSUED', 'PARTIALLY_PAID'] },
      issuedAt: { lte: cutoff },
    },
    include: {
      customer: { select: { name: true, phone: true } },
      shop: { select: { id: true, name: true } },
    },
    orderBy: { issuedAt: 'asc' },
    take: 200,
  });
  if (due.length === 0) return;

  for (const inv of due) {
    const phone = inv.customer?.phone ?? '';
    if (!phone) continue;
    const name = inv.customer?.name ?? inv.customerNameCache ?? 'Customer';
    const owe = Number(inv.total) - Number(inv.amountPaid);
    if (owe < 50) continue;

    sendShopMessageBackground({
      shopId: inv.shopId,
      to: phone,
      recipientName: name,
      templateName: 'payment_reminder',
      bodyVariables: [name, inv.invoiceNo, owe.toFixed(0), inv.shop.name],
      bodyPreview:
        `Hi ${name}, friendly reminder — invoice ${inv.invoiceNo} of ` +
        `₹${owe.toFixed(0)} is still pending.`,
      category: 'PAYMENT_REMINDER',
      entityType: 'Invoice',
      entityId: inv.id,
    });
  }
}
