import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { Prisma, SalesReturnReason } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';
import { maybeCreateExpense } from '../lib/autoLedger.js';

function fiscalYearOf(d: Date): number {
  return d.getMonth() < 3 ? d.getFullYear() - 1 : d.getFullYear();
}

function formatReturnNo(branchCode: string, fy: number, seq: number) {
  const yyStart = String(fy).slice(2);
  const yyEnd = String(fy + 1).slice(2);
  return `${branchCode}/RET/${yyStart}-${yyEnd}/${String(seq).padStart(4, '0')}`;
}

const D = (v: number | string) => new Prisma.Decimal(v);

export async function salesReturnRoutes(app: FastifyInstance) {
  // ── Item to return ──────────────────────────────────────────
  const itemSchema = z.object({
    invoiceLineId: z.string(),
    quantity: z.number().positive(),
    refundAmount: z.number().nonnegative(),
    /// True (default): put the unit back in stock. False: damaged → keep
    /// it off the books but still refund the customer.
    restock: z.boolean().default(true),
  });

  const createBody = z.object({
    invoiceId: z.string(),
    items: z.array(itemSchema).min(1),
    refundMode: z
      .enum(['CASH', 'UPI', 'CARD', 'BANK_TRANSFER', 'CREDIT', 'MIXED'])
      .default('CASH'),
    reason: z
      .enum([
        'CHANGE_OF_MIND',
        'DEFECTIVE',
        'WRONG_ITEM',
        'WARRANTY_REPLACEMENT',
        'OTHER',
      ])
      .default('CHANGE_OF_MIND'),
    notes: z.string().max(500).optional().nullable(),
    /// When true and totalRefund > 0, also create a matching Expense row
    /// (category="Refund") and link it via SalesReturn.refundExpenseId.
    recordAsExpense: z.boolean().default(false),
  });

  /**
   * POST /returns — create a sales return atomically.
   *
   * Side effects (all in a single transaction):
   *   • SalesReturn + SalesReturnItem rows
   *   • For restocked phones: PhoneItem.status → IN_STOCK, soldInvoiceId → null
   *   • For restocked accessories: BranchStock.quantity += qty
   *   • StockMovement rows (kind = 'RETURN_IN' so reports can split it out)
   *   • Optional refund record stored as a negative Payment on the original
   *     invoice — keeps customer-balance math consistent.
   */
  app.post(
    '/returns',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'return.create');
      if (!user) return;
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply
          .code(400)
          .send({ error: 'INVALID_INPUT', details: parsed.error.flatten() });
      }
      const d = parsed.data;

      const invoice = await prisma.invoice.findFirst({
        where: { id: d.invoiceId, shopId: user.shopId },
        include: {
          lines: { include: { product: true } },
          branch: true,
        },
      });
      if (!invoice) {
        return reply.code(404).send({ error: 'INVOICE_NOT_FOUND' });
      }
      if (invoice.status === 'CANCELLED') {
        return reply
          .code(400)
          .send({ error: 'INVOICE_CANCELLED', message: 'Cannot return a cancelled invoice.' });
      }

      // Validate every requested line belongs to this invoice + qty within
      // what's still left to return (= original qty − already returned).
      const lineById = new Map(invoice.lines.map((l) => [l.id, l]));
      const previousReturns = await prisma.salesReturnItem.findMany({
        where: {
          invoiceLineId: { in: d.items.map((i) => i.invoiceLineId) },
        },
      });
      const alreadyReturnedByLine = new Map<string, number>();
      for (const r of previousReturns) {
        alreadyReturnedByLine.set(
          r.invoiceLineId,
          (alreadyReturnedByLine.get(r.invoiceLineId) ?? 0) +
            Number(r.quantity),
        );
      }
      for (const it of d.items) {
        const orig = lineById.get(it.invoiceLineId);
        if (!orig) {
          return reply.code(400).send({
            error: 'LINE_NOT_IN_INVOICE',
            invoiceLineId: it.invoiceLineId,
          });
        }
        const already = alreadyReturnedByLine.get(it.invoiceLineId) ?? 0;
        const remaining = Number(orig.quantity) - already;
        if (it.quantity > remaining + 1e-6) {
          return reply.code(400).send({
            error: 'OVER_RETURN',
            message: `Cannot return ${it.quantity} of "${orig.description}" — only ${remaining} unsold left.`,
            invoiceLineId: it.invoiceLineId,
            remaining,
          });
        }
        // Phones are atomic: must be qty 1 and have a phoneItemId on the orig.
        if (orig.phoneItemId && it.quantity !== 1) {
          return reply.code(400).send({
            error: 'PHONE_QTY_INVALID',
            message: 'A serialized phone return is always quantity 1.',
          });
        }
      }

      const totalRefund = d.items.reduce(
        (sum, it) => sum + it.refundAmount,
        0,
      );
      const fy = fiscalYearOf(new Date());

      const returnId = ulid();
      const result = await prisma.$transaction(async (tx) => {
        // Sequence number per branch+FY. We aggregate inside the transaction
        // so concurrent returns serialise via Postgres row locks on insert.
        const lastReturn = await tx.salesReturn.findFirst({
          where: { branchId: invoice.branchId, fyStart: fy },
          orderBy: { seqNumber: 'desc' },
          select: { seqNumber: true },
        });
        const seqNumber = (lastReturn?.seqNumber ?? 0) + 1;
        const returnNo = formatReturnNo(invoice.branch.code, fy, seqNumber);

        // Optionally auto-log the customer refund as an Expense.
        const refundExpenseId = await maybeCreateExpense({
          tx,
          shopId: user.shopId,
          branchId: invoice.branchId,
          byUserId: user.sub,
          recordAsExpense: d.recordAsExpense,
          amount: totalRefund,
          paymentMode: d.refundMode,
          category: 'Refund',
          note:
            `Sales return ${returnNo} against invoice ${invoice.invoiceNo} — ` +
            `refunded ${totalRefund.toFixed(2)} (${d.reason}).`,
        });

        const created = await tx.salesReturn.create({
          data: {
            id: returnId,
            shopId: user.shopId,
            branchId: invoice.branchId,
            invoiceId: invoice.id,
            customerId: invoice.customerId,
            customerNameCache: invoice.customerNameCache,
            returnNo,
            fyStart: fy,
            seqNumber,
            totalRefund: D(totalRefund),
            refundMode: d.refundMode as any,
            reason: d.reason as SalesReturnReason,
            notes: d.notes ?? null,
            createdById: user.sub,
            refundExpenseId,
          },
        });

        for (const it of d.items) {
          const orig = lineById.get(it.invoiceLineId)!;
          await tx.salesReturnItem.create({
            data: {
              id: ulid(),
              returnId: created.id,
              invoiceLineId: orig.id,
              productId: orig.productId,
              phoneItemId: orig.phoneItemId,
              quantity: D(it.quantity),
              refundAmount: D(it.refundAmount),
              restock: it.restock,
            },
          });

          if (it.restock) {
            // Serialized phone → flip back to IN_STOCK, clear soldInvoiceId.
            if (orig.phoneItemId) {
              await tx.phoneItem.update({
                where: { id: orig.phoneItemId },
                data: { status: 'IN_STOCK', soldInvoiceId: null },
              });
            } else if (orig.productId) {
              // Non-serialized → bump branch stock count.
              await tx.branchStock.upsert({
                where: {
                  branchId_productId: {
                    branchId: invoice.branchId,
                    productId: orig.productId,
                  },
                },
                update: { quantity: { increment: Math.round(it.quantity) } },
                create: {
                  id: ulid(),
                  branchId: invoice.branchId,
                  productId: orig.productId,
                  quantity: Math.round(it.quantity),
                },
              });
            }
            if (orig.productId) {
              await tx.stockMovement.create({
                data: {
                  id: ulid(),
                  shopId: user.shopId,
                  branchId: invoice.branchId,
                  productId: orig.productId,
                  phoneItemId: orig.phoneItemId,
                  type: 'RETURN',
                  quantity: Math.round(it.quantity),
                  referenceId: returnId,
                  notes: `Return ${returnNo}`,
                  byUserId: user.sub,
                },
              });
            }
          }
        }

        // Record the refund as a negative payment so the customer's
        // outstanding balance recalculates correctly when totals are summed.
        if (totalRefund > 0) {
          await tx.payment.create({
            data: {
              id: ulid(),
              invoiceId: invoice.id,
              amount: D(-totalRefund),
              mode: d.refundMode as any,
              reference: `Refund ${returnNo}`,
            },
          });
        }

        return created;
      });

      const full = await prisma.salesReturn.findUnique({
        where: { id: result.id },
        include: {
          items: { include: { invoiceLine: { include: { product: true } } } },
          invoice: { select: { invoiceNo: true, total: true } },
          customer: { select: { id: true, name: true, phone: true } },
        },
      });
      return reply.code(201).send({ salesReturn: full });
    },
  );

  /**
   * GET /returns — list, optional ?q= for invoice no / customer / phone.
   */
  app.get(
    '/returns',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'return.view');
      if (!user) return;
      const q = ((req.query as any) ?? {}).q as string | undefined;
      const where: Prisma.SalesReturnWhereInput = { shopId: user.shopId };
      if (q && q.trim()) {
        where.OR = [
          { returnNo: { contains: q, mode: 'insensitive' } },
          { invoice: { invoiceNo: { contains: q, mode: 'insensitive' } } },
          { customer: { name: { contains: q, mode: 'insensitive' } } },
          { customer: { phone: { contains: q } } },
          { customerNameCache: { contains: q, mode: 'insensitive' } },
        ];
      }
      const rows = await prisma.salesReturn.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        take: 200,
        include: {
          items: true,
          invoice: { select: { id: true, invoiceNo: true, total: true } },
          customer: { select: { id: true, name: true, phone: true } },
          branch: { select: { id: true, name: true, code: true } },
        },
      });
      return reply.send({ returns: rows });
    },
  );

  /**
   * GET /returns/:id — full detail.
   */
  app.get(
    '/returns/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'return.view');
      if (!user) return;
      const { id } = req.params as { id: string };
      const row = await prisma.salesReturn.findFirst({
        where: { id, shopId: user.shopId },
        include: {
          items: {
            include: {
              invoiceLine: { include: { product: true } },
            },
          },
          invoice: true,
          customer: true,
          branch: true,
          createdBy: { select: { id: true, name: true } },
        },
      });
      if (!row) return reply.code(404).send({ error: 'NOT_FOUND' });
      return reply.send({ salesReturn: row });
    },
  );

  /**
   * GET /invoices/:id/returnable — what's left of this invoice that hasn't
   * been returned yet. Used by the "New return" dialog to pre-fill lines.
   */
  app.get(
    '/invoices/:id/returnable',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'return.create');
      if (!user) return;
      const { id } = req.params as { id: string };
      const invoice = await prisma.invoice.findFirst({
        where: { id, shopId: user.shopId },
        include: {
          lines: { include: { product: true } },
          branch: { select: { id: true, name: true, code: true } },
          customer: { select: { id: true, name: true, phone: true } },
        },
      });
      if (!invoice) return reply.code(404).send({ error: 'NOT_FOUND' });

      const previous = await prisma.salesReturnItem.findMany({
        where: { invoiceLineId: { in: invoice.lines.map((l) => l.id) } },
      });
      const returnedByLine = new Map<string, number>();
      for (const r of previous) {
        returnedByLine.set(
          r.invoiceLineId,
          (returnedByLine.get(r.invoiceLineId) ?? 0) + Number(r.quantity),
        );
      }
      const lines = invoice.lines.map((l) => {
        const sold = Number(l.quantity);
        const returned = returnedByLine.get(l.id) ?? 0;
        const remaining = Math.max(sold - returned, 0);
        const unitNet =
          (Number(l.unitPrice) * sold - Number(l.discount)) / sold;
        const unitWithTax =
          unitNet + (unitNet * Number(l.taxRatePct)) / 100;
        return {
          ...l,
          soldQty: sold,
          returnedQty: returned,
          remainingQty: remaining,
          /// What we'd refund per unit if the customer returns this — net
          /// of discount, including the line's tax.
          refundPerUnit: Math.round(unitWithTax * 100) / 100,
        };
      });

      return reply.send({
        invoice: {
          id: invoice.id,
          invoiceNo: invoice.invoiceNo,
          status: invoice.status,
          total: invoice.total,
          amountPaid: invoice.amountPaid,
          issuedAt: invoice.issuedAt,
          customer: invoice.customer,
          customerNameCache: invoice.customerNameCache,
          branch: invoice.branch,
        },
        lines,
      });
    },
  );

  /**
   * GET /returns/lookup-invoice?q=... — quick search to find the invoice
   * the customer is returning. Matches invoice number or customer phone.
   */
  app.get(
    '/returns/lookup-invoice',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'return.create');
      if (!user) return;
      const q = ((req.query as any)?.q as string | undefined)?.trim();
      if (!q || q.length < 2) {
        return reply.send({ invoices: [] });
      }
      const invoices = await prisma.invoice.findMany({
        where: {
          shopId: user.shopId,
          status: { in: ['PAID', 'PARTIALLY_PAID', 'ISSUED'] },
          OR: [
            { invoiceNo: { contains: q, mode: 'insensitive' } },
            { customer: { phone: { contains: q } } },
            { customer: { name: { contains: q, mode: 'insensitive' } } },
            { customerNameCache: { contains: q, mode: 'insensitive' } },
          ],
        },
        orderBy: { issuedAt: 'desc' },
        take: 20,
        select: {
          id: true,
          invoiceNo: true,
          total: true,
          amountPaid: true,
          status: true,
          issuedAt: true,
          customer: { select: { id: true, name: true, phone: true } },
          customerNameCache: true,
        },
      });
      return reply.send({ invoices });
    },
  );
}
