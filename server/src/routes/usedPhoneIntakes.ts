import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import {
  Prisma,
  PhoneCondition,
  UsedIntakeTerm,
  UsedIntakeStatus,
} from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';
import { maybeCreateExpense } from '../lib/autoLedger.js';
import { loadMe } from '../lib/activeBranch.js';
import { ensureFeature, loadShopGates } from '../lib/billing/planGates.js';

function fiscalYearOf(d: Date): number {
  return d.getMonth() < 3 ? d.getFullYear() - 1 : d.getFullYear();
}

function formatIntakeNo(branchCode: string, fy: number, seq: number) {
  const yyStart = String(fy).slice(2);
  const yyEnd = String(fy + 1).slice(2);
  return `${branchCode}/UPB/${yyStart}-${yyEnd}/${String(seq).padStart(4, '0')}`;
}

const D = (v: number | string) => new Prisma.Decimal(v);

/**
 * Resolve or create the synthetic Product used for second-hand stock.
 *
 * Each shop gets one shared "Used Phones" Product row so that the PhoneItem
 * (which requires a productId) can hang off it. That makes used phones
 * sellable through the normal billing flow with no special-casing.
 */
async function resolveUsedPhoneProduct(
  tx: Prisma.TransactionClient,
  shopId: string,
): Promise<{ id: string; taxRatePct: Prisma.Decimal }> {
  const sku = '__USED_PHONE__';
  const existing = await tx.product.findFirst({
    where: { shopId, sku },
  });
  if (existing) return existing;
  return tx.product.create({
    data: {
      id: ulid(),
      shopId,
      sku,
      name: 'Used Phone',
      brand: 'Used',
      category: 'PHONE',
      taxRatePct: D(0), // sale of used personal phones is GST-exempt for the shop in most cases
      unitPrice: D(0),
      isSerialized: true,
      hsnCode: '85171300',
    },
  });
}

export async function usedPhoneIntakeRoutes(app: FastifyInstance) {
  const createBody = z.object({
    branchId: z.string().optional(),
    customerId: z.string().optional().nullable(),
    sellerName: z.string().min(1).max(120),
    sellerPhone: z.string().min(4).max(20),

    brand: z.string().min(1),
    model: z.string().min(1),
    imei1: z.string().optional().nullable(),
    imei2: z.string().optional().nullable(),
    serialNo: z.string().optional().nullable(),
    color: z.string().optional().nullable(),
    storageGb: z.number().int().optional().nullable(),
    ramGb: z.number().int().optional().nullable(),
    condition: z.enum(['NEW', 'USED', 'REFURBISHED']).default('USED'),
    notes: z.string().max(500).optional().nullable(),

    agreedPrice: z.number().nonnegative(),
    /// IMMEDIATE_FULL forces amountPaid = agreedPrice; PARTIAL accepts any
    /// 0 ≤ amountPaid < agreedPrice; ON_RESALE forces amountPaid = 0.
    term: z
      .enum(['IMMEDIATE_FULL', 'PARTIAL', 'ON_RESALE'])
      .default('IMMEDIATE_FULL'),
    amountPaid: z.number().nonnegative().default(0),
    paymentMode: z
      .enum(['CASH', 'UPI', 'CARD', 'BANK_TRANSFER', 'CREDIT', 'MIXED'])
      .default('CASH'),
    paymentReference: z.string().max(120).optional().nullable(),

    /// When true and the initial payout is > 0, also create a matching
    /// Expense row (category = "Used Phone Purchase") in the same
    /// transaction and link it via UsedPhonePayment.expenseId.
    recordAsExpense: z.boolean().default(false),
  });

  /**
   * POST /used-intakes — buy a used phone from a customer.
   *
   * Atomic side effects:
   *   1. Resolve a per-shop "Used Phone" Product (created on first use).
   *   2. Create a PhoneItem (status IN_STOCK, condition USED) that links
   *      back to the intake. Goes straight into sellable inventory.
   *   3. Create the UsedPhoneIntake row + per-branch FY counter.
   *   4. If amountPaid > 0, record an UsedPhonePayment row.
   *   5. Mark status SETTLED if fully paid out, otherwise OPEN.
   */
  app.post(
    '/used-intakes',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'usedphone.create');
      if (!user) return;
      const gates = await loadShopGates(user.shopId);
      if (!gates) return reply.code(402).send({ error: 'PLAN_GATE' });
      const gate = ensureFeature(gates.limits, 'hasUsedPhone', 'BUSINESS');
      if (!gate.ok) return reply.code(gate.statusCode).send(gate.body);
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply
          .code(400)
          .send({ error: 'INVALID_INPUT', details: parsed.error.flatten() });
      }
      const d = parsed.data;

      // Resolve branch (default = main)
      const me = await loadMe(req);
      let branch = d.branchId
        ? await prisma.branch.findFirst({
            where: { id: d.branchId, shopId: user.shopId },
          })
        : null;
      branch ??= me?.primaryBranchId
        ? await prisma.branch.findFirst({
            where: { id: me.primaryBranchId, shopId: user.shopId },
          })
        : null;
      branch ??= await prisma.branch.findFirst({
        where: { shopId: user.shopId, isMain: true },
      });
      if (!branch) return reply.code(400).send({ error: 'NO_BRANCH' });

      // Pin payment to the term
      let amountPaid = d.amountPaid;
      if (d.term === 'IMMEDIATE_FULL') amountPaid = d.agreedPrice;
      if (d.term === 'ON_RESALE') amountPaid = 0;
      if (d.term === 'PARTIAL' && amountPaid >= d.agreedPrice) {
        // Treat full-up-front partial payment as IMMEDIATE_FULL.
        amountPaid = d.agreedPrice;
      }
      if (amountPaid > d.agreedPrice) {
        return reply.code(400).send({
          error: 'OVERPAID',
          message: 'amountPaid cannot exceed agreedPrice.',
        });
      }
      // Cross-check imei1 + imei2 + serialNo against EVERY existing
      // PhoneItem identifier in the shop. Otherwise a duplicate phone could
      // slip in via a different field.
      {
        const ids = [
          d.imei1?.trim(),
          d.imei2?.trim(),
          d.serialNo?.trim(),
        ].filter((s): s is string => !!s && s.length > 0);
        if (ids.length > 0) {
          const clash = await prisma.phoneItem.findFirst({
            where: {
              shopId: user.shopId,
              OR: ids.flatMap((id) => [
                { imei1: id },
                { imei2: id },
                { serialNo: id },
              ]),
            },
            select: {
              imei1: true,
              imei2: true,
              serialNo: true,
              status: true,
            },
          });
          if (clash) {
            const matched = ids.find(
              (id) =>
                id === clash.imei1 ||
                id === clash.imei2 ||
                id === clash.serialNo,
            );
            return reply.code(409).send({
              error: 'IMEI_TAKEN',
              message:
                `That identifier (${matched}) is already in your stock` +
                (clash.status === 'SOLD'
                  ? ' (status: SOLD).'
                  : '.') +
                ' Verify the IMEI/serial with the seller.',
              matched,
              existingStatus: clash.status,
            });
          }
        }
      }

      const status: UsedIntakeStatus =
        amountPaid >= d.agreedPrice ? 'SETTLED' : 'OPEN';

      const result = await prisma.$transaction(async (tx) => {
        const product = await resolveUsedPhoneProduct(tx, user.shopId);

        const lastIntake = await tx.usedPhoneIntake.findFirst({
          where: { branchId: branch!.id, fyStart: fiscalYearOf(new Date()) },
          orderBy: { seqNumber: 'desc' },
          select: { seqNumber: true },
        });
        const fy = fiscalYearOf(new Date());
        const seqNumber = (lastIntake?.seqNumber ?? 0) + 1;
        const intakeNo = formatIntakeNo(branch!.code, fy, seqNumber);

        const intakeId = ulid();
        const phoneId = ulid();

        // Create the PhoneItem first so we can link the FK in the intake.
        // Note: usedIntakeId is set to intakeId pre-create — Postgres only
        // checks the FK at end-of-statement, and we create the intake right
        // after, so the constraint is satisfied at commit.
        await tx.phoneItem.create({
          data: {
            id: phoneId,
            shopId: user.shopId,
            branchId: branch!.id,
            productId: product.id,
            imei1: d.imei1 ?? null,
            imei2: d.imei2 ?? null,
            serialNo: d.serialNo ?? null,
            color: d.color ?? null,
            storageGb: d.storageGb ?? null,
            ramGb: d.ramGb ?? null,
            condition: d.condition as PhoneCondition,
            status: 'IN_STOCK',
            purchasePrice: D(d.agreedPrice),
            notes:
              `Bought second-hand from ${d.sellerName} (${d.sellerPhone}).` +
              (d.notes ? `\n${d.notes}` : ''),
          },
        });

        const intake = await tx.usedPhoneIntake.create({
          data: {
            id: intakeId,
            shopId: user.shopId,
            branchId: branch!.id,
            intakeNo,
            fyStart: fy,
            seqNumber,
            customerId: d.customerId ?? null,
            sellerName: d.sellerName,
            sellerPhone: d.sellerPhone,
            brand: d.brand,
            model: d.model,
            imei1: d.imei1 ?? null,
            imei2: d.imei2 ?? null,
            serialNo: d.serialNo ?? null,
            color: d.color ?? null,
            storageGb: d.storageGb ?? null,
            ramGb: d.ramGb ?? null,
            condition: d.condition as PhoneCondition,
            notes: d.notes ?? null,
            agreedPrice: D(d.agreedPrice),
            amountPaid: D(amountPaid),
            term: d.term as UsedIntakeTerm,
            status,
            createdById: user.sub,
          },
        });

        // Link the PhoneItem back.
        await tx.phoneItem.update({
          where: { id: phoneId },
          data: { usedIntakeId: intakeId },
        });

        // Track stock movement so reports can split second-hand inflow.
        await tx.stockMovement.create({
          data: {
            id: ulid(),
            shopId: user.shopId,
            branchId: branch!.id,
            productId: product.id,
            phoneItemId: phoneId,
            type: 'PURCHASE',
            quantity: 1,
            referenceId: intakeId,
            notes: `Used phone intake ${intakeNo}`,
            byUserId: user.sub,
          },
        });

        // Initial advance payment to seller (if any).
        if (amountPaid > 0) {
          // Optionally auto-log as Expense, then link the payment row to it.
          const expenseId = await maybeCreateExpense({
            tx,
            shopId: user.shopId,
            branchId: branch!.id,
            byUserId: user.sub,
            recordAsExpense: d.recordAsExpense,
            amount: amountPaid,
            paymentMode: d.paymentMode,
            category: 'Used Phone Purchase',
            note:
              `Paid ${d.sellerName} (${d.sellerPhone}) for used phone intake ${intakeNo} — ${d.brand} ${d.model}`,
          });
          await tx.usedPhonePayment.create({
            data: {
              id: ulid(),
              intakeId,
              amount: D(amountPaid),
              mode: d.paymentMode as any,
              reference: d.paymentReference ?? null,
              notes: 'Initial payout',
              paidById: user.sub,
              expenseId,
            },
          });
        }

        return intake;
      });

      const full = await prisma.usedPhoneIntake.findUnique({
        where: { id: result.id },
        include: {
          phoneItem: true,
          branch: { select: { id: true, name: true, code: true } },
          customer: { select: { id: true, name: true, phone: true } },
          payments: { orderBy: { paidAt: 'desc' } },
        },
      });
      return reply.code(201).send({ intake: full });
    },
  );

  /**
   * POST /used-intakes/:id/pay — record a follow-up payment to the seller.
   * Auto-flips status to SETTLED when amountPaid catches up to agreedPrice.
   */
  app.post(
    '/used-intakes/:id/pay',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'usedphone.pay');
      if (!user) return;
      const body = z
        .object({
          amount: z.number().positive(),
          mode: z
            .enum(['CASH', 'UPI', 'CARD', 'BANK_TRANSFER', 'CREDIT', 'MIXED'])
            .default('CASH'),
          reference: z.string().max(120).optional().nullable(),
          notes: z.string().max(240).optional().nullable(),
          recordAsExpense: z.boolean().default(false),
        })
        .safeParse(req.body);
      if (!body.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const { id } = req.params as { id: string };

      const intake = await prisma.usedPhoneIntake.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!intake) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (intake.status === 'CANCELLED') {
        return reply.code(400).send({
          error: 'CANCELLED',
          message: 'This intake was cancelled.',
        });
      }
      const remaining =
        Number(intake.agreedPrice) - Number(intake.amountPaid);
      if (body.data.amount > remaining + 1e-6) {
        return reply.code(400).send({
          error: 'OVERPAY',
          message: `Cannot pay more than the remaining ₹${remaining.toFixed(2)}.`,
          remaining,
        });
      }

      const result = await prisma.$transaction(async (tx) => {
        const expenseId = await maybeCreateExpense({
          tx,
          shopId: user.shopId,
          branchId: intake.branchId,
          byUserId: user.sub,
          recordAsExpense: body.data.recordAsExpense,
          amount: body.data.amount,
          paymentMode: body.data.mode,
          category: 'Used Phone Purchase',
          note:
            `Follow-up payout to ${intake.sellerName} (${intake.sellerPhone}) for intake ${intake.intakeNo} — ${intake.brand} ${intake.model}`,
        });
        await tx.usedPhonePayment.create({
          data: {
            id: ulid(),
            intakeId: intake.id,
            amount: D(body.data.amount),
            mode: body.data.mode as any,
            reference: body.data.reference ?? null,
            notes: body.data.notes ?? null,
            paidById: user.sub,
            expenseId,
          },
        });
        const newAmountPaid = Number(intake.amountPaid) + body.data.amount;
        const newStatus: UsedIntakeStatus =
          newAmountPaid >= Number(intake.agreedPrice) - 0.005
            ? 'SETTLED'
            : 'OPEN';
        return tx.usedPhoneIntake.update({
          where: { id: intake.id },
          data: { amountPaid: D(newAmountPaid), status: newStatus },
          include: {
            payments: { orderBy: { paidAt: 'desc' } },
            phoneItem: true,
          },
        });
      });
      return reply.send({ intake: result });
    },
  );

  /**
   * POST /used-intakes/:id/cancel — undo an intake.
   * Only allowed when no payment has been made AND the unit is still in
   * stock (not yet sold). Marks the PhoneItem DAMAGED (out of stock) and
   * the intake CANCELLED.
   */
  app.post(
    '/used-intakes/:id/cancel',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'usedphone.create');
      if (!user) return;
      const { id } = req.params as { id: string };
      const intake = await prisma.usedPhoneIntake.findFirst({
        where: { id, shopId: user.shopId },
        include: { phoneItem: true },
      });
      if (!intake) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (intake.status === 'CANCELLED') {
        return reply.code(400).send({ error: 'ALREADY_CANCELLED' });
      }
      if (Number(intake.amountPaid) > 0) {
        return reply.code(400).send({
          error: 'PAID_ALREADY',
          message: 'Cannot cancel — money was already paid to the seller.',
        });
      }
      if (intake.phoneItem && intake.phoneItem.status === 'SOLD') {
        return reply.code(400).send({
          error: 'ALREADY_SOLD',
          message: 'The unit has been resold — cannot cancel.',
        });
      }
      await prisma.$transaction(async (tx) => {
        if (intake.phoneItem) {
          await tx.phoneItem.update({
            where: { id: intake.phoneItem.id },
            data: { status: 'DAMAGED' },
          });
        }
        await tx.usedPhoneIntake.update({
          where: { id: intake.id },
          data: { status: 'CANCELLED' },
        });
      });
      return reply.send({ ok: true });
    },
  );

  /** GET /used-intakes — list with optional ?q= and ?status= filters. */
  app.get(
    '/used-intakes',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'usedphone.view');
      if (!user) return;
      const q = (req.query as any) ?? {};
      const where: Prisma.UsedPhoneIntakeWhereInput = {
        shopId: user.shopId,
      };
      if (q.status && q.status !== 'ALL') {
        where.status = q.status as UsedIntakeStatus;
      }
      if (q.q && (q.q as string).trim()) {
        const term = (q.q as string).trim();
        where.OR = [
          { intakeNo: { contains: term, mode: 'insensitive' } },
          { sellerName: { contains: term, mode: 'insensitive' } },
          { sellerPhone: { contains: term } },
          { brand: { contains: term, mode: 'insensitive' } },
          { model: { contains: term, mode: 'insensitive' } },
          { imei1: { contains: term } },
        ];
      }
      const rows = await prisma.usedPhoneIntake.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        take: 200,
        include: {
          phoneItem: {
            select: { id: true, status: true, soldInvoiceId: true },
          },
          customer: { select: { id: true, name: true, phone: true } },
          branch: { select: { id: true, name: true, code: true } },
        },
      });
      return reply.send({ intakes: rows });
    },
  );

  /** GET /used-intakes/:id — full detail. */
  app.get(
    '/used-intakes/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'usedphone.view');
      if (!user) return;
      const { id } = req.params as { id: string };
      const row = await prisma.usedPhoneIntake.findFirst({
        where: { id, shopId: user.shopId },
        include: {
          phoneItem: true,
          customer: true,
          branch: true,
          payments: {
            orderBy: { paidAt: 'desc' },
            include: {
              paidBy: { select: { id: true, name: true } },
            },
          },
          createdBy: { select: { id: true, name: true } },
        },
      });
      if (!row) return reply.code(404).send({ error: 'NOT_FOUND' });
      return reply.send({ intake: row });
    },
  );
}
