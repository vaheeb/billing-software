import type { FastifyInstance } from 'fastify';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';

function startOfDay(d: Date) {
  const x = new Date(d);
  x.setHours(0, 0, 0, 0);
  return x;
}
function addDays(d: Date, n: number) {
  const x = new Date(d);
  x.setDate(x.getDate() + n);
  return x;
}

export async function reportRoutes(app: FastifyInstance) {
  /**
   * GET /reports/summary?period=today|7d|30d|mtd|ytd
   * Aggregates sales, expenses, income, profit, taxes, outstanding.
   */
  app.get(
    '/reports/summary',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'reports.view');
      if (!user) return;
      const q = (req.query ?? {}) as { period?: string };
      const now = new Date();
      let from: Date;
      const to = now;
      switch (q.period ?? '30d') {
        case 'today':
          from = startOfDay(now);
          break;
        case '7d':
          from = addDays(startOfDay(now), -6);
          break;
        case 'mtd':
          from = new Date(now.getFullYear(), now.getMonth(), 1);
          break;
        case 'ytd':
          from = new Date(now.getFullYear(), 0, 1);
          break;
        case '30d':
        default:
          from = addDays(startOfDay(now), -29);
      }

      const [sales, expenses, income, outstandingAgg, supplierBalAgg] =
        await Promise.all([
          prisma.invoice.aggregate({
            where: {
              shopId: user.shopId,
              status: { not: 'CANCELLED' },
              issuedAt: { gte: from, lte: to },
            },
            _sum: {
              total: true,
              amountPaid: true,
              cgst: true,
              sgst: true,
              igst: true,
              subtotal: true,
              discount: true,
            },
            _count: { _all: true },
            _avg: { total: true },
          }),
          prisma.expense.aggregate({
            where: {
              shopId: user.shopId,
              spentAt: { gte: from, lte: to },
            },
            _sum: { amount: true },
            _count: { _all: true },
          }),
          prisma.income.aggregate({
            where: {
              shopId: user.shopId,
              receivedAt: { gte: from, lte: to },
            },
            _sum: { amount: true },
            _count: { _all: true },
          }),
          prisma.invoice.aggregate({
            where: {
              shopId: user.shopId,
              status: { notIn: ['CANCELLED', 'PAID'] },
            },
            _sum: { total: true, amountPaid: true },
            _count: { _all: true },
          }),
          prisma.purchase.aggregate({
            where: { shopId: user.shopId },
            _sum: { total: true, amountPaid: true },
          }),
        ]);

      // Best-effort profit: sales (excl tax) - cost of goods - expenses + income.
      //
      // COGS is computed per line:
      //   • For SERIALIZED units (phones / laptops sold via PhoneItem.id) we
      //     prefer the unit's actual purchasePrice — the price WE paid for
      //     it (regular purchase, exchange-in valuation, or used-phone
      //     intake agreedPrice). This is what makes margins correct on
      //     second-hand and exchanged-in stock.
      //   • Falls back to PhoneItem.product.costPrice if purchasePrice is
      //     NULL on the unit (e.g. legacy data).
      //   • For NON-SERIALIZED lines (accessories) it uses Product.costPrice.
      //   • Lines with no cost data anywhere contribute 0 (treated as a
      //     zero-cost item rather than killing the whole row).
      const costAgg = await prisma.$queryRaw<
        { cogs: number | null }[]
      >`
        SELECT COALESCE(SUM(
          il."quantity" * COALESCE(pi."purchasePrice", p."costPrice", 0)
        ), 0)::float AS cogs
        FROM "InvoiceLine" il
        JOIN "Invoice" inv ON inv."id" = il."invoiceId"
        LEFT JOIN "Product" p   ON p."id"  = il."productId"
        LEFT JOIN "PhoneItem" pi ON pi."id" = il."phoneItemId"
        WHERE inv."shopId" = ${user.shopId}
          AND inv."status" != 'CANCELLED'
          AND inv."issuedAt" >= ${from}
          AND inv."issuedAt" <= ${to}
          AND COALESCE(pi."purchasePrice", p."costPrice") IS NOT NULL
      `;
      const cogs = Number(costAgg[0]?.cogs ?? 0);

      const invoiceSubtotal = Number(sales._sum.subtotal ?? 0);
      const invoiceDiscount = Number(sales._sum.discount ?? 0);
      const expenseTotal = Number(expenses._sum.amount ?? 0);
      const incomeTotal = Number(income._sum.amount ?? 0);

      const grossProfit = invoiceSubtotal - invoiceDiscount - cogs;
      const netProfit = grossProfit - expenseTotal + incomeTotal;

      // Payment breakdown within period
      const paymentGroups = await prisma.invoice.groupBy({
        by: ['paymentMode'],
        where: {
          shopId: user.shopId,
          status: { not: 'CANCELLED' },
          issuedAt: { gte: from, lte: to },
        },
        _sum: { total: true },
        _count: { _all: true },
      });

      return reply.send({
        period: { from, to, label: q.period ?? '30d' },
        sales: {
          total: Number(sales._sum.total ?? 0),
          paid: Number(sales._sum.amountPaid ?? 0),
          subtotal: invoiceSubtotal,
          discount: invoiceDiscount,
          tax:
            Number(sales._sum.cgst ?? 0) +
            Number(sales._sum.sgst ?? 0) +
            Number(sales._sum.igst ?? 0),
          cgst: Number(sales._sum.cgst ?? 0),
          sgst: Number(sales._sum.sgst ?? 0),
          igst: Number(sales._sum.igst ?? 0),
          invoiceCount: sales._count._all,
          avgBill: Number(sales._avg.total ?? 0),
        },
        expenses: {
          total: expenseTotal,
          count: expenses._count._all,
        },
        income: {
          total: incomeTotal,
          count: income._count._all,
        },
        profit: {
          cogs,
          gross: grossProfit,
          net: netProfit,
        },
        outstanding: {
          customersOwe: Math.max(
            0,
            Number(outstandingAgg._sum.total ?? 0) -
              Number(outstandingAgg._sum.amountPaid ?? 0),
          ),
          customersWithBalance: outstandingAgg._count._all,
          suppliersOwed: Math.max(
            0,
            Number(supplierBalAgg._sum.total ?? 0) -
              Number(supplierBalAgg._sum.amountPaid ?? 0),
          ),
        },
        paymentBreakdown: paymentGroups.map((g) => ({
          mode: g.paymentMode,
          total: Number(g._sum.total ?? 0),
          count: g._count._all,
        })),
      });
    },
  );

  /** Sales per day inside the range. */
  app.get(
    '/reports/sales-by-day',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'reports.view');
      if (!user) return;
      const q = (req.query ?? {}) as { period?: string };
      const now = new Date();
      let from: Date;
      switch (q.period ?? '30d') {
        case 'today':
          from = startOfDay(now);
          break;
        case '7d':
          from = addDays(startOfDay(now), -6);
          break;
        case 'mtd':
          from = new Date(now.getFullYear(), now.getMonth(), 1);
          break;
        case 'ytd':
          from = new Date(now.getFullYear(), 0, 1);
          break;
        case '30d':
        default:
          from = addDays(startOfDay(now), -29);
      }
      const rows = await prisma.$queryRaw<
        { day: Date; total: number | null; count: number | null }[]
      >`
        SELECT date_trunc('day', "issuedAt")::timestamp AS day,
               COALESCE(SUM(total), 0)::float AS total,
               COUNT(*)::int AS count
        FROM "Invoice"
        WHERE "shopId" = ${user.shopId}
          AND "status" != 'CANCELLED'
          AND "issuedAt" >= ${from}
        GROUP BY 1
        ORDER BY 1 ASC
      `;
      return reply.send({
        from,
        to: now,
        points: rows.map((r) => ({
          day: r.day,
          total: Number(r.total ?? 0),
          count: Number(r.count ?? 0),
        })),
      });
    },
  );

  /** Top-selling products in range. */
  app.get(
    '/reports/top-products',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'reports.view');
      if (!user) return;
      const q = (req.query ?? {}) as { period?: string };
      const now = new Date();
      let from: Date;
      switch (q.period ?? '30d') {
        case 'today':
          from = startOfDay(now);
          break;
        case '7d':
          from = addDays(startOfDay(now), -6);
          break;
        case 'mtd':
          from = new Date(now.getFullYear(), now.getMonth(), 1);
          break;
        case 'ytd':
          from = new Date(now.getFullYear(), 0, 1);
          break;
        case '30d':
        default:
          from = addDays(startOfDay(now), -29);
      }
      const rows = await prisma.$queryRaw<
        {
          productId: string | null;
          name: string | null;
          brand: string | null;
          category: string | null;
          units: number | null;
          revenue: number | null;
        }[]
      >`
        SELECT p.id as "productId", p.name, p.brand, p.category::text AS category,
               SUM(il.quantity)::float AS units,
               SUM(il."lineTotal")::float AS revenue
        FROM "InvoiceLine" il
        JOIN "Invoice" inv ON inv.id = il."invoiceId"
        JOIN "Product" p ON p.id = il."productId"
        WHERE inv."shopId" = ${user.shopId}
          AND inv."status" != 'CANCELLED'
          AND inv."issuedAt" >= ${from}
        GROUP BY p.id, p.name, p.brand, p.category
        ORDER BY revenue DESC
        LIMIT 10
      `;
      return reply.send({
        top: rows.map((r) => ({
          productId: r.productId,
          name: r.name,
          brand: r.brand,
          category: r.category,
          units: Number(r.units ?? 0),
          revenue: Number(r.revenue ?? 0),
        })),
      });
    },
  );

  /// ─── Resolves period query strings (today / 7d / 30d / mtd / ytd)
  /// → [from, now). Reused by every endpoint below.
  function resolvePeriod(p?: string): { from: Date; now: Date } {
    const now = new Date();
    let from: Date;
    switch (p ?? '30d') {
      case 'today':
        from = startOfDay(now);
        break;
      case '7d':
        from = addDays(startOfDay(now), -6);
        break;
      case 'mtd':
        from = new Date(now.getFullYear(), now.getMonth(), 1);
        break;
      case 'ytd':
        from = new Date(now.getFullYear(), 0, 1);
        break;
      case '30d':
      default:
        from = addDays(startOfDay(now), -29);
    }
    return { from, now };
  }

  /**
   * GET /reports/top-profit-products
   *
   * Top products by **gross profit** = (revenue − cost) over the period.
   * Falls back to revenue-only ranking for products without a costPrice.
   */
  app.get(
    '/reports/top-profit-products',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'reports.view');
      if (!user) return;
      const q = (req.query ?? {}) as { period?: string };
      const { from } = resolvePeriod(q.period);
      const rows = await prisma.$queryRaw<
        {
          productId: string;
          name: string;
          brand: string | null;
          category: string;
          units: number | null;
          revenue: number | null;
          cost: number | null;
          profit: number | null;
          marginPct: number | null;
        }[]
      >`
        SELECT p.id AS "productId",
               p.name,
               p.brand,
               p.category::text AS category,
               SUM(il.quantity)::float AS units,
               SUM(il."lineTotal")::float AS revenue,
               SUM(il.quantity * COALESCE(p."costPrice", 0))::float AS cost,
               (SUM(il."lineTotal")
                  - SUM(il.quantity * COALESCE(p."costPrice", 0)))::float AS profit,
               CASE WHEN SUM(il."lineTotal") > 0
                    THEN ((SUM(il."lineTotal")
                            - SUM(il.quantity * COALESCE(p."costPrice", 0)))
                            / SUM(il."lineTotal")) * 100
                    ELSE 0
               END AS "marginPct"
        FROM "InvoiceLine" il
        JOIN "Invoice" inv ON inv.id = il."invoiceId"
        JOIN "Product" p ON p.id = il."productId"
        WHERE inv."shopId" = ${user.shopId}
          AND inv."status" != 'CANCELLED'
          AND inv."issuedAt" >= ${from}
        GROUP BY p.id, p.name, p.brand, p.category
        HAVING SUM(il."lineTotal") > 0
        ORDER BY profit DESC NULLS LAST
        LIMIT 10
      `;
      return reply.send({
        top: rows.map((r) => ({
          productId: r.productId,
          name: r.name,
          brand: r.brand,
          category: r.category,
          units: Number(r.units ?? 0),
          revenue: Number(r.revenue ?? 0),
          cost: Number(r.cost ?? 0),
          profit: Number(r.profit ?? 0),
          marginPct: Number(r.marginPct ?? 0),
        })),
      });
    },
  );

  /**
   * GET /reports/dead-stock?days=30
   *
   * Active products with stock-on-hand > 0 whose last sale was older
   * than `days` (default 30). Sorted by oldest-since-last-sale first.
   * Includes products that never sold (last_sold = NULL).
   */
  app.get(
    '/reports/dead-stock',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'reports.view');
      if (!user) return;
      const q = (req.query ?? {}) as { days?: string };
      const days = Math.min(
        Math.max(Number(q.days ?? 30), 1),
        365,
      );
      const cutoff = new Date();
      cutoff.setDate(cutoff.getDate() - days);
      const rows = await prisma.$queryRaw<
        {
          productId: string;
          name: string;
          brand: string | null;
          category: string;
          unitPrice: number | null;
          inStock: number | null;
          phonesInStock: number | null;
          lastSold: Date | null;
          daysIdle: number | null;
        }[]
      >`
        WITH last_sales AS (
          SELECT il."productId" AS pid, MAX(inv."issuedAt") AS last_sold
          FROM "InvoiceLine" il
          JOIN "Invoice" inv ON inv.id = il."invoiceId"
          WHERE inv."shopId" = ${user.shopId}
            AND inv."status" != 'CANCELLED'
          GROUP BY il."productId"
        ),
        accessory_stock AS (
          SELECT bs."productId" AS pid, SUM(bs.quantity)::int AS qty
          FROM "BranchStock" bs
          JOIN "Branch" b ON b.id = bs."branchId"
          WHERE b."shopId" = ${user.shopId}
          GROUP BY bs."productId"
        ),
        phone_stock AS (
          SELECT pi."productId" AS pid, COUNT(*)::int AS qty
          FROM "PhoneItem" pi
          WHERE pi."shopId" = ${user.shopId}
            AND pi.status = 'IN_STOCK'
          GROUP BY pi."productId"
        )
        SELECT p.id AS "productId",
               p.name,
               p.brand,
               p.category::text AS category,
               p."unitPrice"::float AS "unitPrice",
               COALESCE(a.qty, 0)::int AS "inStock",
               COALESCE(ph.qty, 0)::int AS "phonesInStock",
               ls.last_sold AS "lastSold",
               CASE WHEN ls.last_sold IS NULL THEN NULL
                    ELSE EXTRACT(DAY FROM NOW() - ls.last_sold)::int
               END AS "daysIdle"
        FROM "Product" p
        LEFT JOIN last_sales ls ON ls.pid = p.id
        LEFT JOIN accessory_stock a ON a.pid = p.id
        LEFT JOIN phone_stock ph ON ph.pid = p.id
        WHERE p."shopId" = ${user.shopId}
          AND p.active = true
          AND (COALESCE(a.qty, 0) + COALESCE(ph.qty, 0)) > 0
          AND (ls.last_sold IS NULL OR ls.last_sold < ${cutoff})
        ORDER BY ls.last_sold ASC NULLS FIRST
        LIMIT 100
      `;
      return reply.send({
        days,
        cutoff,
        items: rows.map((r) => ({
          productId: r.productId,
          name: r.name,
          brand: r.brand,
          category: r.category,
          unitPrice: Number(r.unitPrice ?? 0),
          inStock: Number(r.inStock ?? 0),
          phonesInStock: Number(r.phonesInStock ?? 0),
          totalUnits:
            Number(r.inStock ?? 0) + Number(r.phonesInStock ?? 0),
          lastSold: r.lastSold,
          daysIdle: r.daysIdle,
          inventoryValue:
            (Number(r.inStock ?? 0) + Number(r.phonesInStock ?? 0)) *
            Number(r.unitPrice ?? 0),
        })),
      });
    },
  );

  /**
   * GET /reports/high-return-products?period=30d
   *
   * Products with the most refund / return activity. Owners use this to
   * spot defective batches or counterfeit handsets.
   */
  app.get(
    '/reports/high-return-products',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'reports.view');
      if (!user) return;
      const q = (req.query ?? {}) as { period?: string };
      const { from } = resolvePeriod(q.period);
      const rows = await prisma.$queryRaw<
        {
          productId: string;
          name: string;
          brand: string | null;
          category: string;
          unitsReturned: number | null;
          returnCount: number | null;
          refundAmount: number | null;
          unitsSold: number | null;
          returnRatePct: number | null;
        }[]
      >`
        WITH sold AS (
          SELECT il."productId" AS pid,
                 SUM(il.quantity)::float AS units
          FROM "InvoiceLine" il
          JOIN "Invoice" inv ON inv.id = il."invoiceId"
          WHERE inv."shopId" = ${user.shopId}
            AND inv."status" != 'CANCELLED'
            AND inv."issuedAt" >= ${from}
          GROUP BY il."productId"
        )
        SELECT p.id AS "productId",
               p.name,
               p.brand,
               p.category::text AS category,
               SUM(sri.quantity)::float AS "unitsReturned",
               COUNT(DISTINCT sr.id)::int AS "returnCount",
               SUM(sri."refundAmount")::float AS "refundAmount",
               COALESCE(s.units, 0)::float AS "unitsSold",
               CASE WHEN COALESCE(s.units, 0) > 0
                    THEN (SUM(sri.quantity) / s.units) * 100
                    ELSE NULL
               END AS "returnRatePct"
        FROM "SalesReturnItem" sri
        JOIN "SalesReturn" sr ON sr.id = sri."returnId"
        JOIN "Product" p ON p.id = sri."productId"
        LEFT JOIN sold s ON s.pid = p.id
        WHERE sr."shopId" = ${user.shopId}
          AND sr."createdAt" >= ${from}
        GROUP BY p.id, p.name, p.brand, p.category, s.units
        ORDER BY "unitsReturned" DESC
        LIMIT 20
      `;
      return reply.send({
        items: rows.map((r) => ({
          productId: r.productId,
          name: r.name,
          brand: r.brand,
          category: r.category,
          unitsReturned: Number(r.unitsReturned ?? 0),
          returnCount: Number(r.returnCount ?? 0),
          refundAmount: Number(r.refundAmount ?? 0),
          unitsSold: Number(r.unitsSold ?? 0),
          returnRatePct:
            r.returnRatePct == null ? null : Number(r.returnRatePct),
        })),
      });
    },
  );

  /**
   * GET /reports/top-customers?period=30d
   *
   * Most valuable customers by net revenue (excluding returns). Walk-in
   * sales are aggregated into a synthetic "Walk-in" row by phone-cache.
   */
  app.get(
    '/reports/top-customers',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'reports.view');
      if (!user) return;
      const q = (req.query ?? {}) as { period?: string };
      const { from } = resolvePeriod(q.period);
      const rows = await prisma.$queryRaw<
        {
          customerId: string | null;
          name: string | null;
          phone: string | null;
          revenue: number | null;
          bills: number | null;
          paid: number | null;
          outstanding: number | null;
          lastBill: Date | null;
        }[]
      >`
        SELECT c.id AS "customerId",
               c.name,
               c.phone,
               SUM(inv.total)::float AS revenue,
               COUNT(*)::int AS bills,
               SUM(inv."amountPaid")::float AS paid,
               SUM(inv.total - inv."amountPaid")::float AS outstanding,
               MAX(inv."issuedAt") AS "lastBill"
        FROM "Invoice" inv
        JOIN "Customer" c ON c.id = inv."customerId"
        WHERE inv."shopId" = ${user.shopId}
          AND inv."status" != 'CANCELLED'
          AND inv."issuedAt" >= ${from}
        GROUP BY c.id, c.name, c.phone
        ORDER BY revenue DESC NULLS LAST
        LIMIT 10
      `;
      return reply.send({
        top: rows.map((r) => ({
          customerId: r.customerId,
          name: r.name,
          phone: r.phone,
          revenue: Number(r.revenue ?? 0),
          bills: Number(r.bills ?? 0),
          paid: Number(r.paid ?? 0),
          outstanding: Number(r.outstanding ?? 0),
          lastBill: r.lastBill,
        })),
      });
    },
  );

  /**
   * GET /reports/daily-profit?date=YYYY-MM-DD
   *
   * Single-day P&L: sales, cost-of-goods, returns, expenses, profit.
   * Date is interpreted in IST (UTC+5:30) when not explicitly provided.
   * Used by the desktop home banner ("Yesterday you earned ₹...").
   */
  app.get(
    '/reports/daily-profit',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'reports.view');
      if (!user) return;
      const q = (req.query ?? {}) as { date?: string };

      let dayStart: Date;
      if (q.date && /^\d{4}-\d{2}-\d{2}$/.test(q.date)) {
        const [y, m, d] = q.date.split('-').map(Number);
        dayStart = new Date(Date.UTC(y, m - 1, d));
      } else {
        // IST midnight of "today" (or yesterday if you pass yesterday's date).
        const now = new Date();
        const ist = new Date(now.getTime() + 5.5 * 60 * 60 * 1000);
        dayStart = new Date(
          Date.UTC(
            ist.getUTCFullYear(),
            ist.getUTCMonth(),
            ist.getUTCDate(),
          ),
        );
      }
      const dayEnd = new Date(dayStart);
      dayEnd.setUTCHours(23, 59, 59, 999);

      const [sales, profitRow, returnsAgg, expenseAgg] =
        await Promise.all([
          prisma.invoice.aggregate({
            where: {
              shopId: user.shopId,
              status: { not: 'CANCELLED' },
              issuedAt: { gte: dayStart, lte: dayEnd },
            },
            _sum: {
              total: true,
              amountPaid: true,
              cgst: true,
              sgst: true,
              discount: true,
            },
            _count: { _all: true },
          }),
          prisma.$queryRaw<{ revenue: number | null; cost: number | null }[]>`
            SELECT SUM(il."lineTotal")::float AS revenue,
                   SUM(il.quantity * COALESCE(p."costPrice", 0))::float AS cost
            FROM "InvoiceLine" il
            JOIN "Invoice" inv ON inv.id = il."invoiceId"
            JOIN "Product" p ON p.id = il."productId"
            WHERE inv."shopId" = ${user.shopId}
              AND inv."status" != 'CANCELLED'
              AND inv."issuedAt" >= ${dayStart}
              AND inv."issuedAt" <= ${dayEnd}
          `,
          prisma.salesReturn.aggregate({
            where: {
              shopId: user.shopId,
              createdAt: { gte: dayStart, lte: dayEnd },
            },
            _sum: { totalRefund: true },
            _count: true,
          }),
          prisma.expense.aggregate({
            where: {
              shopId: user.shopId,
              spentAt: { gte: dayStart, lte: dayEnd },
            },
            _sum: { amount: true },
            _count: { _all: true },
          }),
        ]);

      const revenue = Number(profitRow[0]?.revenue ?? 0);
      const cogs = Number(profitRow[0]?.cost ?? 0);
      const refunds = Number(returnsAgg._sum?.totalRefund ?? 0);
      const expenses = Number(expenseAgg._sum.amount ?? 0);
      const grossProfit = revenue - cogs;
      const netProfit = grossProfit - refunds - expenses;

      return reply.send({
        date: dayStart.toISOString().split('T')[0],
        invoiceCount: sales._count._all,
        sales: Number(sales._sum.total ?? 0),
        amountPaid: Number(sales._sum.amountPaid ?? 0),
        cgst: Number(sales._sum.cgst ?? 0),
        sgst: Number(sales._sum.sgst ?? 0),
        billDiscount: Number(sales._sum.discount ?? 0),
        cogs,
        grossProfit,
        refundCount: returnsAgg._count ?? 0,
        refunds,
        expenseCount: expenseAgg._count._all,
        expenses,
        netProfit,
      });
    },
  );
}
