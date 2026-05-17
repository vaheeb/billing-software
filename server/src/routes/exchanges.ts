import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import {
  Prisma,
  InvoiceStatus,
  PaymentMode,
  PhoneCondition,
} from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';
import { loadMe } from '../lib/activeBranch.js';

function fiscalYearOf(d: Date): number {
  return d.getMonth() < 3 ? d.getFullYear() - 1 : d.getFullYear();
}
function formatInvoiceNo(branchCode: string, fy: number, seq: number) {
  const yyStart = String(fy).slice(2);
  const yyEnd = String(fy + 1).slice(2);
  return `${branchCode}/${yyStart}-${yyEnd}/${String(seq).padStart(4, '0')}`;
}
const D = (v: number | string) => new Prisma.Decimal(v);
const round2 = (n: number) => Math.round(n * 100) / 100;

export async function exchangeRoutes(app: FastifyInstance) {
  const createBody = z.object({
    branchId: z.string().optional(),
    customerId: z.string().optional().nullable(),
    customerNameCache: z.string().optional().nullable(),
    customerPhoneCache: z.string().optional().nullable(),

    // Phone TAKEN IN from customer (required)
    oldPhone: z.object({
      brand: z.string().min(1),
      model: z.string().min(1),
      imei1: z.string().optional().nullable(),
      imei2: z.string().optional().nullable(),
      serialNo: z.string().optional().nullable(),
      color: z.string().optional().nullable(),
      storageGb: z.number().int().optional().nullable(),
      ramGb: z.number().int().optional().nullable(),
      condition: z
        .enum(['NEW', 'USED', 'REFURBISHED'])
        .default('USED'),
      valuation: z.number().nonnegative(),
      notes: z.string().optional().nullable(),
    }),

    // Phone SOLD OUT — required: must be a serialized IN_STOCK unit
    newPhoneItemId: z.string(),
    newPriceOverride: z.number().nonnegative().optional(),

    // Payment + notes
    amountPaid: z.number().nonnegative().default(0),
    paymentMode: z
      .enum(['CASH', 'UPI', 'CARD', 'BANK_TRANSFER', 'CREDIT', 'MIXED'])
      .default('CASH'),
    paymentReference: z.string().optional().nullable(),
    notes: z.string().optional().nullable(),

    /// When the customer's old phone valuation > new phone price the shop
    /// pays them cash (or UPI) back. Set this to the rupee amount the shop
    /// gave the customer back. The frontend computes it from
    /// max(0, oldValuation − newPrice − tax) before sending.
    customerRefundAmount: z.number().nonnegative().default(0),
    /// If true AND customerRefundAmount > 0, we atomically create an
    /// Expense entry (category="Refund") tied to this exchange. The owner
    /// is asked at exchange-creation time via a confirm dialog.
    recordRefundAsExpense: z.boolean().default(false),
  });

  app.post(
    '/exchanges',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'exchange.create');
      if (!user) return;
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;

      // Resolve branch
      const me = await loadMe(req);
      let branch = d.branchId
        ? await prisma.branch.findFirst({
            where: { id: d.branchId, shopId: user.shopId },
          })
        : null;
      branch ??= me?.primaryBranchId
        ? await prisma.branch.findFirst({
            where: { id: me.primaryBranchId },
          })
        : null;
      branch ??= await prisma.branch.findFirst({
        where: { shopId: user.shopId, isMain: true },
      });
      if (!branch) return reply.code(400).send({ error: 'NO_BRANCH' });

      // Validate new phone unit
      const newUnit = await prisma.phoneItem.findFirst({
        where: {
          id: d.newPhoneItemId,
          shopId: user.shopId,
          status: 'IN_STOCK',
        },
        include: { product: true },
      });
      if (!newUnit) {
        return reply.code(400).send({
          error: 'NEW_UNIT_NOT_AVAILABLE',
          message: 'That phone is not available in stock.',
        });
      }

      // Validate customer if any
      if (d.customerId) {
        const c = await prisma.customer.findFirst({
          where: { id: d.customerId, shopId: user.shopId },
        });
        if (!c)
          return reply.code(400).send({ error: 'CUSTOMER_NOT_FOUND' });
      }

      const newUnitPrice =
        d.newPriceOverride ??
        (newUnit.sellingPrice
          ? Number(newUnit.sellingPrice)
          : Number(newUnit.product.unitPrice));

      const oldValuation = d.oldPhone.valuation;
      const taxRate = Number(newUnit.product.taxRatePct) ?? 0;
      const subtotal = round2(newUnitPrice);
      const taxAmount = round2((subtotal * taxRate) / 100);
      const tradeInDiscount = round2(oldValuation);
      const total = round2(subtotal + taxAmount - tradeInDiscount);
      // Can be negative when customer gave a more valuable phone (shop refunds)
      const totalDue = Math.max(0, total);
      const amountPaid = Math.min(d.amountPaid, totalDue);
      const priceDifference = round2(newUnitPrice - oldValuation);

      let status: InvoiceStatus = 'ISSUED';
      if (totalDue === 0) status = 'PAID';
      else if (amountPaid >= totalDue) status = 'PAID';
      else if (amountPaid > 0) status = 'PARTIALLY_PAID';

      const cgst = round2(taxAmount / 2);
      const sgst = round2(taxAmount - cgst);
      const fy = fiscalYearOf(new Date());

      // Duplicate identifier guard for incoming phone.
      //
      // Check imei1 AND imei2 AND serialNo against EVERY existing PhoneItem
      // identifier in the shop. Otherwise a customer could trade a
      // duplicate/stolen phone in by entering the conflicting number in a
      // different field (e.g. put the duplicate in imei2 to bypass the
      // imei1-only check).
      final: {
        const ids = [
          d.oldPhone.imei1?.trim(),
          d.oldPhone.imei2?.trim(),
          d.oldPhone.serialNo?.trim(),
        ].filter((s): s is string => !!s && s.length > 0);
        if (ids.length === 0) break final;
        // Cross-check every supplied id against every stored id.
        const dup = await prisma.phoneItem.findFirst({
          where: {
            shopId: user.shopId,
            OR: ids.flatMap((id) => [
              { imei1: id },
              { imei2: id },
              { serialNo: id },
            ]),
          },
          select: {
            id: true,
            imei1: true,
            imei2: true,
            serialNo: true,
            status: true,
          },
        });
        if (dup) {
          // Tell the cashier WHICH identifier matched so they can verify
          // with the customer rather than refusing blindly.
          const matched = ids.find(
            (id) =>
              id === dup.imei1 || id === dup.imei2 || id === dup.serialNo,
          );
          return reply.code(409).send({
            error: 'IMEI_TAKEN',
            message:
              `A phone with that identifier (${matched}) already exists in your stock` +
              (dup.status === 'SOLD'
                ? ' (status: SOLD).'
                : '.') +
              ' Verify the IMEI/serial with the customer.',
            matched,
            existingStatus: dup.status,
          });
        }
      }

      const invoiceId = ulid();
      const exchangeId = ulid();
      const oldUnitId = ulid();

      const result = await prisma.$transaction(async (tx) => {
        // 1. Invoice counter
        const counter = await tx.invoiceCounter.upsert({
          where: {
            branchId_fyStart: { branchId: branch!.id, fyStart: fy },
          },
          update: { lastNumber: { increment: 1 } },
          create: {
            id: ulid(),
            shopId: user.shopId,
            branchId: branch!.id,
            fyStart: fy,
            lastNumber: 1,
          },
        });
        const invoiceNo = formatInvoiceNo(
            branch!.code, fy, counter.lastNumber);

        // 2. Create the Invoice
        const invoice = await tx.invoice.create({
          data: {
            id: invoiceId,
            shopId: user.shopId,
            branchId: branch!.id,
            invoiceNo,
            fyStart: fy,
            seqNumber: counter.lastNumber,
            customerId: d.customerId ?? null,
            customerNameCache: d.customerNameCache ?? null,
            status,
            paymentMode: d.paymentMode as PaymentMode,
            subtotal: D(subtotal),
            discount: D(tradeInDiscount),
            cgst: D(cgst),
            sgst: D(sgst),
            igst: D(0),
            roundOff: D(0),
            total: D(totalDue),
            amountPaid: D(amountPaid),
            notes: d.notes ?? null,
            createdById: user.sub,
          },
        });

        // 3. InvoiceLine for the new phone
        await tx.invoiceLine.create({
          data: {
            id: ulid(),
            invoiceId: invoice.id,
            productId: newUnit.productId,
            phoneItemId: newUnit.id,
            description: newUnit.product.name,
            hsnCode: newUnit.product.hsnCode,
            quantity: D(1),
            unitPrice: D(newUnitPrice),
            discount: D(0),
            taxRatePct: D(taxRate),
            taxAmount: D(taxAmount),
            lineTotal: D(round2(newUnitPrice + taxAmount)),
          },
        });

        // 4. Mark new phone as SOLD
        await tx.phoneItem.update({
          where: { id: newUnit.id },
          data: {
            status: 'SOLD',
            soldInvoiceId: invoice.id,
          },
        });

        // 5. Exchange record (before the inbound PhoneItem — FK lives on
        //    PhoneItem side via exchangeInId).
        await tx.exchange.create({
          data: {
            id: exchangeId,
            shopId: user.shopId,
            invoiceId: invoice.id,
            customerId: d.customerId ?? null,
            oldBrand: d.oldPhone.brand,
            oldModel: d.oldPhone.model,
            oldImei1: d.oldPhone.imei1 ?? null,
            oldImei2: d.oldPhone.imei2 ?? null,
            oldCondition: d.oldPhone.condition as PhoneCondition,
            oldValuation: D(oldValuation),
            oldNotes: d.oldPhone.notes ?? null,
            newPhoneItemId: newUnit.id,
            priceDifference: D(priceDifference),
          },
        });

        // 6. Create the OLD phone as stock (EXCHANGED_IN, USED), linked to exchange
        await tx.phoneItem.create({
          data: {
            id: oldUnitId,
            shopId: user.shopId,
            branchId: branch!.id,
            productId: newUnit.productId, // classify under same product line
            imei1: d.oldPhone.imei1 ?? null,
            imei2: d.oldPhone.imei2 ?? null,
            serialNo: d.oldPhone.serialNo ?? null,
            color: d.oldPhone.color ?? null,
            storageGb: d.oldPhone.storageGb ?? null,
            ramGb: d.oldPhone.ramGb ?? null,
            condition: d.oldPhone.condition as PhoneCondition,
            status: 'EXCHANGED_IN',
            purchasePrice: D(oldValuation),
            exchangeInId: exchangeId,
            notes: [
              `Exchanged from customer.`,
              `Original: ${d.oldPhone.brand} ${d.oldPhone.model}`,
              d.oldPhone.notes,
            ].filter(Boolean).join('\n'),
          },
        });

        // 7. Payment record
        if (amountPaid > 0) {
          await tx.payment.create({
            data: {
              id: ulid(),
              invoiceId: invoice.id,
              amount: D(amountPaid),
              mode: d.paymentMode as PaymentMode,
              reference: d.paymentReference ?? null,
            },
          });
        }

        // 8. Stock movements audit
        await tx.stockMovement.create({
          data: {
            id: ulid(),
            shopId: user.shopId,
            branchId: branch!.id,
            productId: newUnit.productId,
            phoneItemId: newUnit.id,
            type: 'EXCHANGE_OUT',
            quantity: 1,
            referenceId: exchangeId,
            byUserId: user.sub,
          },
        });
        await tx.stockMovement.create({
          data: {
            id: ulid(),
            shopId: user.shopId,
            branchId: branch!.id,
            productId: newUnit.productId,
            phoneItemId: oldUnitId,
            type: 'EXCHANGE_IN',
            quantity: 1,
            referenceId: exchangeId,
            byUserId: user.sub,
          },
        });

        // 9. Optionally record the cash refunded to the customer as an
        //    Expense entry, and link it back from the Exchange. Only fires
        //    when the cashier explicitly confirmed the popup. The frontend
        //    only shows that popup when there's an actual refund > 0.
        let refundExpenseId: string | null = null;
        if (
          d.recordRefundAsExpense &&
          d.customerRefundAmount > 0
        ) {
          const expenseId = ulid();
          await tx.expense.create({
            data: {
              id: expenseId,
              shopId: user.shopId,
              branchId: branch!.id,
              category: 'Refund',
              amount: D(d.customerRefundAmount),
              paymentMode: d.paymentMode as PaymentMode,
              note:
                `Cash refund to customer for exchange (invoice ${invoice.invoiceNo}). ` +
                `Old phone valuation ₹${oldValuation.toFixed(2)} > new ` +
                `phone price → refunded ₹${d.customerRefundAmount.toFixed(2)}.`,
              byUserId: user.sub,
            },
          });
          await tx.exchange.update({
            where: { id: exchangeId },
            data: { refundExpenseId: expenseId },
          });
          refundExpenseId = expenseId;
        }

        return { invoice, refundExpenseId };
      });

      const full = await prisma.exchange.findUnique({
        where: { id: exchangeId },
        include: {
          customer: true,
          invoice: { include: { branch: true } },
          inboundPhoneItem: true,
          refundExpense: true,
        },
      });
      return reply
          .code(201)
          .send({ exchange: full, invoiceId: result.invoice.id });
    },
  );

  /** List exchanges */
  app.get(
    '/exchanges',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'exchange.view');
      if (!user) return;
      const q = (req.query ?? {}) as { q?: string };
      const exchanges = await prisma.exchange.findMany({
        where: {
          shopId: user.shopId,
          ...(q.q
            ? {
                OR: [
                  { oldBrand: { contains: q.q, mode: 'insensitive' } },
                  { oldModel: { contains: q.q, mode: 'insensitive' } },
                  { oldImei1: { contains: q.q } },
                  {
                    invoice: {
                      invoiceNo: { contains: q.q, mode: 'insensitive' },
                    },
                  },
                  {
                    customer: {
                      OR: [
                        { name: { contains: q.q, mode: 'insensitive' } },
                        { phone: { contains: q.q } },
                      ],
                    },
                  },
                ],
              }
            : {}),
        },
        include: {
          customer: { select: { id: true, name: true, phone: true } },
          invoice: {
            select: {
              id: true,
              invoiceNo: true,
              total: true,
              amountPaid: true,
              status: true,
              customerNameCache: true,
              issuedAt: true,
            },
          },
          inboundPhoneItem: {
            select: {
              id: true,
              imei1: true,
              condition: true,
              sellingPrice: true,
              status: true,
            },
          },
        },
        orderBy: { createdAt: 'desc' },
        take: 100,
      });
      return reply.send({ exchanges });
    },
  );

  /** Detail */
  app.get(
    '/exchanges/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'exchange.view');
      if (!user) return;
      const { id } = req.params as { id: string };
      const ex = await prisma.exchange.findFirst({
        where: { id, shopId: user.shopId },
        include: {
          customer: true,
          invoice: {
            include: {
              branch: true,
              lines: { include: { product: true } },
              payments: true,
              phonesSold: true,
            },
          },
          inboundPhoneItem: { include: { product: true } },
          refundExpense: true,
        },
      });
      if (!ex) return reply.code(404).send({ error: 'NOT_FOUND' });
      return reply.send({ exchange: ex });
    },
  );
}
