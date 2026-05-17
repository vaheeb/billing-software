import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { SupplierPaymentMode } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';
import { maybeCreateExpense } from '../lib/autoLedger.js';
import { loadMe } from '../lib/activeBranch.js';
import { ensureFeature, loadShopGates } from '../lib/billing/planGates.js';

export async function supplierRoutes(app: FastifyInstance) {
  // ── List suppliers with balance summaries ────────────────────
  app.get(
    '/suppliers',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'supplier.view');
      if (!user) return;
      const q = (req.query ?? {}) as { q?: string };

      const suppliers = await prisma.supplier.findMany({
        where: {
          shopId: user.shopId,
          ...(q.q
            ? {
                OR: [
                  { name: { contains: q.q, mode: 'insensitive' } },
                  { phone: { contains: q.q } },
                  { contactName: { contains: q.q, mode: 'insensitive' } },
                ],
              }
            : {}),
        },
        orderBy: { name: 'asc' },
      });

      // Aggregate totals per supplier
      const [purchaseTotals, paymentTotals] = await Promise.all([
        prisma.purchase.groupBy({
          by: ['supplierId'],
          where: { shopId: user.shopId },
          _sum: { total: true },
          _count: { _all: true },
        }),
        prisma.supplierPayment.groupBy({
          by: ['supplierId'],
          where: { shopId: user.shopId },
          _sum: { amount: true },
        }),
      ]);

      const purchaseMap = new Map(
        purchaseTotals.map((p) => [
          p.supplierId,
          { total: Number(p._sum.total ?? 0), count: p._count._all },
        ]),
      );
      const paymentMap = new Map(
        paymentTotals.map((p) => [
          p.supplierId,
          Number(p._sum.amount ?? 0),
        ]),
      );

      return reply.send({
        suppliers: suppliers.map((s) => {
          const purchased = purchaseMap.get(s.id)?.total ?? 0;
          const purchaseCount = purchaseMap.get(s.id)?.count ?? 0;
          const paid = paymentMap.get(s.id) ?? 0;
          const opening = Number(s.openingBalance);
          const balance = opening + purchased - paid;
          return {
            ...s,
            totals: {
              purchaseCount,
              purchased,
              paid,
              openingBalance: opening,
              balance, // + means we owe supplier, - means credit
            },
          };
        }),
      });
    },
  );

  // ── Create supplier ──────────────────────────────────────────
  const createBody = z.object({
    name: z.string().min(2),
    contactName: z.string().optional().nullable(),
    phone: z.string().optional().nullable(),
    email: z.string().email().optional().nullable(),
    address: z.string().optional().nullable(),
    city: z.string().optional().nullable(),
    gstin: z.string().optional().nullable(),
    category: z.string().optional().nullable(),
    notes: z.string().optional().nullable(),
    openingBalance: z.number().optional(),
  });

  app.post(
    '/suppliers',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'supplier.manage');
      if (!user) return;
      const gates = await loadShopGates(user.shopId);
      if (!gates) return reply.code(402).send({ error: 'PLAN_GATE' });
      const gate = ensureFeature(gates.limits, 'hasSuppliers', 'BUSINESS');
      if (!gate.ok) return reply.code(gate.statusCode).send(gate.body);
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;
      const existing = await prisma.supplier.findFirst({
        where: { shopId: user.shopId, name: d.name },
      });
      if (existing) {
        return reply.code(409).send({
          error: 'NAME_TAKEN',
          message: 'A supplier with this name already exists.',
        });
      }
      const created = await prisma.supplier.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          name: d.name,
          contactName: d.contactName ?? null,
          phone: d.phone ?? null,
          email: d.email ?? null,
          address: d.address ?? null,
          city: d.city ?? null,
          gstin: d.gstin ?? null,
          category: d.category ?? null,
          notes: d.notes ?? null,
          openingBalance: d.openingBalance ?? 0,
        },
      });
      return reply.code(201).send({ supplier: created });
    },
  );

  // ── Update supplier ──────────────────────────────────────────
  app.patch(
    '/suppliers/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'supplier.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = createBody.partial().safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const existing = await prisma.supplier.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!existing) return reply.code(404).send({ error: 'NOT_FOUND' });
      const updated = await prisma.supplier.update({
        where: { id },
        data: parsed.data,
      });
      return reply.send({ supplier: updated });
    },
  );

  // ── Supplier ledger: all purchases + payments with running balance ─
  app.get(
    '/suppliers/:id/ledger',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'supplier.view');
      if (!user) return;
      const { id } = req.params as { id: string };
      const supplier = await prisma.supplier.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!supplier) return reply.code(404).send({ error: 'NOT_FOUND' });

      const [purchases, payments] = await Promise.all([
        prisma.purchase.findMany({
          where: { supplierId: id },
          include: {
            items: true,
            createdBy: { select: { id: true, name: true } },
          },
          orderBy: { receivedAt: 'asc' },
        }),
        prisma.supplierPayment.findMany({
          where: { supplierId: id },
          orderBy: { paidAt: 'asc' },
          include: { byUser: { select: { id: true, name: true } } },
        }),
      ]);

      // Interleave by date and compute running balance
      type Event =
        | {
            kind: 'opening';
            date: Date;
            amount: number;
          }
        | {
            kind: 'purchase';
            date: Date;
            amount: number;
            data: (typeof purchases)[number];
          }
        | {
            kind: 'payment';
            date: Date;
            amount: number;
            data: (typeof payments)[number];
          };

      const events: Event[] = [];
      if (Number(supplier.openingBalance) !== 0) {
        events.push({
          kind: 'opening',
          date: supplier.createdAt,
          amount: Number(supplier.openingBalance),
        });
      }
      for (const p of purchases) {
        events.push({
          kind: 'purchase',
          date: p.receivedAt,
          amount: Number(p.total),
          data: p,
        });
      }
      for (const p of payments) {
        events.push({
          kind: 'payment',
          date: p.paidAt,
          amount: Number(p.amount),
          data: p,
        });
      }
      events.sort((a, b) => a.date.getTime() - b.date.getTime());

      let running = 0;
      const ledger = events.map((e) => {
        if (e.kind === 'payment') running -= e.amount;
        else running += e.amount;
        return { ...e, runningBalance: running };
      });

      const totals = {
        purchased: purchases.reduce((a, p) => a + Number(p.total), 0),
        paid: payments.reduce((a, p) => a + Number(p.amount), 0),
        openingBalance: Number(supplier.openingBalance),
        balance: running,
      };

      return reply.send({ supplier, ledger, totals });
    },
  );

  // ── Create a purchase (records items received from supplier) ─
  const purchaseBody = z.object({
    supplierId: z.string(),
    branchId: z.string().optional(),
    supplierInvoiceNo: z.string().optional().nullable(),
    supplierInvoiceDate: z.string().optional().nullable(),
    items: z
      .array(
        z.object({
          description: z.string().min(1),
          quantity: z.number().positive().default(1),
          unitCost: z.number().nonnegative(),
          productId: z.string().optional().nullable(),
          notes: z.string().optional().nullable(),
        }),
      )
      .min(1),
    taxAmount: z.number().nonnegative().default(0),
    discount: z.number().nonnegative().default(0),
    amountPaidNow: z.number().nonnegative().optional(),
    paymentMode: z
      .enum(['CASH', 'UPI', 'BANK_TRANSFER', 'CHEQUE', 'OTHER'])
      .optional(),
    notes: z.string().optional().nullable(),
    /// When true and amountPaidNow > 0, also create a matching Expense
    /// (category="Purchase") and link it via Purchase.advanceExpenseId.
    recordAsExpense: z.boolean().default(false),
  });

  app.post(
    '/purchases',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'supplier.manage');
      if (!user) return;
      const parsed = purchaseBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;

      const supplier = await prisma.supplier.findFirst({
        where: { id: d.supplierId, shopId: user.shopId },
      });
      if (!supplier) return reply.code(404).send({ error: 'SUPPLIER_NOT_FOUND' });

      // Pick branch
      let branch = d.branchId
        ? await prisma.branch.findFirst({
            where: { id: d.branchId, shopId: user.shopId },
          })
        : null;
      if (!branch) {
        const me = await loadMe(req);
        if (me?.primaryBranchId) {
          branch = await prisma.branch.findFirst({
            where: { id: me.primaryBranchId },
          });
        }
      }
      if (!branch) {
        branch = await prisma.branch.findFirst({
          where: { shopId: user.shopId, isMain: true },
        });
      }
      if (!branch) return reply.code(400).send({ error: 'NO_BRANCH' });

      const subtotal = d.items.reduce(
        (a, it) => a + it.quantity * it.unitCost,
        0,
      );
      const total = subtotal + d.taxAmount - d.discount;

      const purchaseId = ulid();
      const purchase = await prisma.$transaction(async (tx) => {
        const created = await tx.purchase.create({
          data: {
            id: purchaseId,
            shopId: user.shopId,
            branchId: branch!.id,
            supplierId: d.supplierId,
            supplierInvoiceNo: d.supplierInvoiceNo ?? null,
            supplierInvoiceDate: d.supplierInvoiceDate
              ? new Date(d.supplierInvoiceDate)
              : null,
            subtotal,
            taxAmount: d.taxAmount,
            discount: d.discount,
            total,
            amountPaid: d.amountPaidNow ?? 0,
            notes: d.notes ?? null,
            createdById: user.sub,
          },
        });
        for (const it of d.items) {
          await tx.purchaseItem.create({
            data: {
              id: ulid(),
              purchaseId: created.id,
              productId: it.productId ?? null,
              description: it.description,
              quantity: it.quantity,
              unitCost: it.unitCost,
              lineTotal: it.quantity * it.unitCost,
              notes: it.notes ?? null,
            },
          });
        }
        if ((d.amountPaidNow ?? 0) > 0) {
          // Map narrow SupplierPaymentMode → unified PaymentMode for the
          // ledger helper. CHEQUE / OTHER fold to BANK_TRANSFER (treat as
          // bank movement) for Expense.paymentMode purposes.
          const supMode = (d.paymentMode ?? 'CASH') as SupplierPaymentMode;
          const ledgerMode =
            supMode === 'CHEQUE' || supMode === 'OTHER'
              ? 'BANK_TRANSFER'
              : (supMode as any);
          const advanceExpenseId = await maybeCreateExpense({
            tx,
            shopId: user.shopId,
            branchId: branch!.id,
            byUserId: user.sub,
            recordAsExpense: d.recordAsExpense,
            amount: d.amountPaidNow!,
            paymentMode: ledgerMode,
            category: 'Purchase',
            note:
              `Advance to supplier ${supplier.name}` +
              (d.supplierInvoiceNo ? ` (inv ${d.supplierInvoiceNo})` : '') +
              ` — purchase total ₹${total.toFixed(2)}.`,
          });
          await tx.supplierPayment.create({
            data: {
              id: ulid(),
              shopId: user.shopId,
              supplierId: d.supplierId,
              purchaseId: created.id,
              amount: d.amountPaidNow!,
              mode: supMode,
              byUserId: user.sub,
              expenseId: advanceExpenseId,
            },
          });
          if (advanceExpenseId) {
            await tx.purchase.update({
              where: { id: created.id },
              data: { advanceExpenseId },
            });
          }
        }
        // Re-fetch so the response carries the just-set advanceExpenseId.
        return tx.purchase.findUniqueOrThrow({
          where: { id: created.id },
        });
      });

      return reply.code(201).send({ purchase });
    },
  );

  // ── Record a supplier payment ────────────────────────────────
  const paymentBody = z.object({
    supplierId: z.string(),
    purchaseId: z.string().optional().nullable(),
    amount: z.number().positive(),
    mode: z.enum(['CASH', 'UPI', 'BANK_TRANSFER', 'CHEQUE', 'OTHER']).default('CASH'),
    reference: z.string().optional().nullable(),
    notes: z.string().optional().nullable(),
    paidAt: z.string().optional().nullable(),
    /// Auto-log this payment as an Expense (category="Purchase").
    recordAsExpense: z.boolean().default(false),
  });

  app.post(
    '/supplier-payments',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'supplier.manage');
      if (!user) return;
      const parsed = paymentBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;
      const supplier = await prisma.supplier.findFirst({
        where: { id: d.supplierId, shopId: user.shopId },
      });
      if (!supplier) return reply.code(404).send({ error: 'SUPPLIER_NOT_FOUND' });

      // Pick a branch to attach to the auto-Expense — user's primary
      // or the shop's main.
      const me = await loadMe(req);
      let branchId = me?.primaryBranchId ?? null;
      if (!branchId) {
        const main = await prisma.branch.findFirst({
          where: { shopId: user.shopId, isMain: true },
        });
        branchId = main?.id ?? null;
      }
      if (!branchId) {
        return reply.code(400).send({ error: 'NO_BRANCH' });
      }

      const payment = await prisma.$transaction(async (tx) => {
        const ledgerMode =
          d.mode === 'CHEQUE' || d.mode === 'OTHER'
            ? 'BANK_TRANSFER'
            : (d.mode as any);
        const expenseId = await maybeCreateExpense({
          tx,
          shopId: user.shopId,
          branchId: branchId!,
          byUserId: user.sub,
          recordAsExpense: d.recordAsExpense,
          amount: d.amount,
          paymentMode: ledgerMode,
          category: 'Purchase',
          note:
            `Payment to supplier ${supplier.name}` +
            (d.purchaseId ? ` (purchase ${d.purchaseId})` : '') +
            (d.notes ? ` — ${d.notes}` : ''),
        });
        const created = await tx.supplierPayment.create({
          data: {
            id: ulid(),
            shopId: user.shopId,
            supplierId: d.supplierId,
            purchaseId: d.purchaseId ?? null,
            amount: d.amount,
            mode: d.mode as SupplierPaymentMode,
            reference: d.reference ?? null,
            notes: d.notes ?? null,
            paidAt: d.paidAt ? new Date(d.paidAt) : new Date(),
            byUserId: user.sub,
            expenseId,
          },
        });
        if (d.purchaseId) {
          await tx.purchase.update({
            where: { id: d.purchaseId },
            data: { amountPaid: { increment: d.amount } },
          });
        }
        return created;
      });
      return reply.code(201).send({ payment });
    },
  );
}
