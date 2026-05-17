import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { Prisma, InvoiceStatus, PaymentMode } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission, requireShopUser } from '../lib/permissions.js';
import { loadMe } from '../lib/activeBranch.js';
import {
  evaluateUnusualDiscount,
  logActivity,
} from '../lib/activityLogger.js';
import { ActivityKind, ActivitySeverity } from '@prisma/client';
import { sendShopMessageBackground } from '../lib/whatsapp/sender.js';

function fiscalYearOf(d: Date): number {
  // India FY starts April 1.
  return d.getMonth() < 3 ? d.getFullYear() - 1 : d.getFullYear();
}

function formatInvoiceNo(branchCode: string, fy: number, seq: number) {
  const yyStart = String(fy).slice(2);
  const yyEnd = String(fy + 1).slice(2);
  return `${branchCode}/${yyStart}-${yyEnd}/${String(seq).padStart(4, '0')}`;
}

const D = (v: number | string) => new Prisma.Decimal(v);
const round2 = (n: number) => Math.round(n * 100) / 100;

export async function invoiceRoutes(app: FastifyInstance) {
  const lineSchema = z.object({
    productId: z.string(),
    phoneItemId: z.string().optional().nullable(),
    description: z.string().optional(), // override display
    quantity: z.number().positive().default(1),
    unitPrice: z.number().nonnegative(),
    discount: z.number().nonnegative().default(0),
    taxRatePct: z.number().nonnegative().optional(), // override
    /// Optional per-line warranty override (in months). Falls back to
    /// the product's default warrantyMonths when omitted.
    warrantyMonths: z.number().int().min(0).max(120).optional().nullable(),
  });

  const createBody = z.object({
    branchId: z.string().optional(),
    customerId: z.string().optional().nullable(),
    customerNameCache: z.string().optional().nullable(),
    customerPhoneCache: z.string().optional().nullable(),
    priceTier: z.enum(['RETAIL', 'WHOLESALE']).default('RETAIL'),
    lines: z.array(lineSchema).min(1),
    discount: z.number().nonnegative().default(0),
    roundOff: z.number().default(0),
    paymentMode: z
      .enum(['CASH', 'UPI', 'CARD', 'BANK_TRANSFER', 'CREDIT', 'MIXED'])
      .default('CASH'),
    amountPaid: z.number().nonnegative().default(0),
    paymentReference: z.string().optional().nullable(),
    notes: z.string().optional().nullable(),
  });

  /**
   * POST /invoices — create an invoice atomically.
   * Handles tax split (CGST/SGST for intra-state Kerala, IGST otherwise),
   * marks sold PhoneItems, decrements non-serialized stock, records Payment.
   */
  app.post(
    '/invoices',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'invoice.create');
      if (!user) return;
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;

      // Pick branch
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

      // Master GST switch + owner-set unusual-discount thresholds.
      const shopMeta = await prisma.shop.findUnique({
        where: { id: user.shopId },
        select: {
          gstEnabled: true,
          unusualDiscountPct: true,
          unusualDiscountAmount: true,
        },
      });
      const gstEnabled = shopMeta?.gstEnabled ?? true;
      const pctThreshold = Number(shopMeta?.unusualDiscountPct ?? 15);
      const amountThreshold =
        Number(shopMeta?.unusualDiscountAmount ?? 500);

      // Fetch products + optional phone items, validate everything belongs to shop
      const productIds = Array.from(new Set(d.lines.map((l) => l.productId)));
      const products = await prisma.product.findMany({
        where: { shopId: user.shopId, id: { in: productIds } },
      });
      const productById = new Map(products.map((p) => [p.id, p]));
      for (const l of d.lines) {
        if (!productById.has(l.productId)) {
          return reply.code(400).send({
            error: 'PRODUCT_NOT_IN_SHOP',
            productId: l.productId,
          });
        }
      }

      // Validate phone items (if any) are IN_STOCK and belong to shop
      const phoneItemIds = d.lines
        .map((l) => l.phoneItemId)
        .filter((x): x is string => !!x);
      if (phoneItemIds.length !== new Set(phoneItemIds).size) {
        return reply.code(400).send({
          error: 'DUPLICATE_PHONE_ITEMS',
          message: 'Each serialized unit can only be billed once per invoice.',
        });
      }
      if (phoneItemIds.length > 0) {
        const found = await prisma.phoneItem.findMany({
          where: {
            id: { in: phoneItemIds },
            shopId: user.shopId,
            status: 'IN_STOCK',
          },
        });
        if (found.length !== phoneItemIds.length) {
          return reply.code(400).send({
            error: 'PHONE_NOT_AVAILABLE',
            message: 'One or more phones are not in stock.',
          });
        }
      }

      // Customer (if any)
      if (d.customerId) {
        const c = await prisma.customer.findFirst({
          where: { id: d.customerId, shopId: user.shopId },
        });
        if (!c) return reply.code(400).send({ error: 'CUSTOMER_NOT_FOUND' });
      }

      // Line calculations
      let subtotal = 0;
      let totalTax = 0;
      const lineCalcs = d.lines.map((l) => {
        const p = productById.get(l.productId)!;
        const qty = l.quantity;
        const priceBeforeDiscount = l.unitPrice * qty;
        const discount = Math.min(l.discount, priceBeforeDiscount);
        const net = priceBeforeDiscount - discount;
        const taxRate = gstEnabled
          ? (l.taxRatePct ?? Number(p.taxRatePct) ?? 0)
          : 0;
        const taxAmount = round2((net * taxRate) / 100);
        const lineTotal = round2(net + taxAmount);
        subtotal += net;
        totalTax += taxAmount;
        // Warranty: per-line override wins, otherwise snapshot the
        // product's current default. NULL = no warranty on this line.
        const warrantyMonths =
          l.warrantyMonths !== undefined && l.warrantyMonths !== null
            ? l.warrantyMonths
            : (p.warrantyMonths ?? null);
        return {
          product: p,
          phoneItemId: l.phoneItemId ?? null,
          description: l.description ?? p.name,
          quantity: qty,
          unitPrice: l.unitPrice,
          discount,
          taxRatePct: taxRate,
          taxAmount,
          lineTotal,
          warrantyMonths,
        };
      });
      subtotal = round2(subtotal);
      totalTax = round2(totalTax);

      // Intra-state Kerala split 50/50 CGST + SGST
      const cgst = round2(totalTax / 2);
      const sgst = round2(totalTax - cgst);

      const discount = d.discount;
      const roundOff = d.roundOff;

      // ── Discount sanity guards ───────────────────────────────────
      // Line discounts already reduced `subtotal`. The invoice-level
      // `discount` is then subtracted again. Guard against a cashier
      // accidentally double-discounting:
      //   1. The bill-level discount alone cannot exceed the (already
      //      line-discounted) subtotal — that would invert the bill.
      //   2. The final total cannot go negative.
      // Also: combined line+invoice discount is capped at the gross
      // subtotal so the shop cannot end up paying the customer.
      if (discount > subtotal + 0.005) {
        return reply.code(400).send({
          error: 'DISCOUNT_TOO_HIGH',
          message:
            `Bill discount (₹${discount.toFixed(2)}) exceeds the line subtotal ` +
            `after line-level discounts (₹${subtotal.toFixed(2)}). ` +
            `Did you already discount individual lines?`,
          subtotal,
          discount,
        });
      }
      const total = round2(subtotal + totalTax - discount + roundOff);
      if (total < 0) {
        return reply.code(400).send({
          error: 'NEGATIVE_TOTAL',
          message:
            `Invoice total cannot be negative (₹${total.toFixed(2)}). ` +
            `Reduce the discount or round-off.`,
          total,
        });
      }
      const amountPaid = Math.min(d.amountPaid, total);

      // Status
      let status: InvoiceStatus = 'ISSUED';
      if (amountPaid >= total) status = 'PAID';
      else if (amountPaid > 0) status = 'PARTIALLY_PAID';

      // Resolve invoice counter
      const fy = fiscalYearOf(new Date());

      // Create everything in a transaction
      const invoiceId = ulid();
      const result = await prisma.$transaction(async (tx) => {
        const counter = await tx.invoiceCounter.upsert({
          where: { branchId_fyStart: { branchId: branch!.id, fyStart: fy } },
          update: { lastNumber: { increment: 1 } },
          create: {
            id: ulid(),
            shopId: user.shopId,
            branchId: branch!.id,
            fyStart: fy,
            lastNumber: 1,
          },
        });
        const seqNumber = counter.lastNumber;
        const invoiceNo = formatInvoiceNo(branch!.code, fy, seqNumber);

        const invoice = await tx.invoice.create({
          data: {
            id: invoiceId,
            shopId: user.shopId,
            branchId: branch!.id,
            invoiceNo,
            fyStart: fy,
            seqNumber,
            customerId: d.customerId ?? null,
            customerNameCache: d.customerNameCache ?? null,
            status,
            paymentMode: d.paymentMode as PaymentMode,
            subtotal: D(subtotal),
            discount: D(discount),
            cgst: D(cgst),
            sgst: D(sgst),
            igst: D(0),
            roundOff: D(roundOff),
            total: D(total),
            amountPaid: D(amountPaid),
            notes: d.notes ?? null,
            createdById: user.sub,
          },
        });

        for (const l of lineCalcs) {
          await tx.invoiceLine.create({
            data: {
              id: ulid(),
              invoiceId: invoice.id,
              productId: l.product.id,
              phoneItemId: l.phoneItemId,
              description: l.description,
              hsnCode: l.product.hsnCode,
              quantity: D(l.quantity),
              unitPrice: D(l.unitPrice),
              discount: D(l.discount),
              taxRatePct: D(l.taxRatePct),
              taxAmount: D(l.taxAmount),
              lineTotal: D(l.lineTotal),
              warrantyMonths: l.warrantyMonths,
            },
          });
          // Mark phone as SOLD
          if (l.phoneItemId) {
            await tx.phoneItem.update({
              where: { id: l.phoneItemId },
              data: {
                status: 'SOLD',
                soldInvoiceId: invoice.id,
              },
            });
          } else if (!l.product.isSerialized) {
            // Decrement non-serialized stock for the current branch
            const bs = await tx.branchStock.findFirst({
              where: { branchId: branch!.id, productId: l.product.id },
            });
            if (bs) {
              await tx.branchStock.update({
                where: { id: bs.id },
                data: {
                  quantity: {
                    decrement: Math.round(l.quantity),
                  },
                },
              });
            }
          }
          // Stock movement audit
          await tx.stockMovement.create({
            data: {
              id: ulid(),
              shopId: user.shopId,
              branchId: branch!.id,
              productId: l.product.id,
              phoneItemId: l.phoneItemId,
              type: 'SALE',
              quantity: Math.round(l.quantity),
              referenceId: invoice.id,
              byUserId: user.sub,
            },
          });
        }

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

        return { invoice };
      });

      // Return enriched invoice
      const full = await prisma.invoice.findUnique({
        where: { id: result.invoice.id },
        include: {
          lines: { include: { product: true } },
          customer: true,
          branch: true,
          payments: true,
          createdBy: { select: { id: true, name: true } },
        },
      });

      // ── Activity logging (post-transaction, best-effort) ─────────
      const totalDiscount =
        Number(d.discount ?? 0) +
        d.lines.reduce(
          (acc, l) => acc + Math.min(l.discount, l.unitPrice * l.quantity),
          0,
        );
      const subtotalAbs = Number(full?.subtotal ?? 0);
      // 1. Always log the create itself.
      await logActivity({
        shopId: user.shopId,
        branchId: branch.id,
        userId: user.sub,
        kind: ActivityKind.INVOICE_CREATE,
        severity: ActivitySeverity.INFO,
        entityType: 'Invoice',
        entityId: result.invoice.id,
        summary:
          `Created invoice ${full?.invoiceNo ?? ''} for ` +
          `₹${Number(full?.total ?? 0).toFixed(0)}`,
        detail: {
          total: Number(full?.total ?? 0),
          subtotal: subtotalAbs,
          discount: totalDiscount,
          paymentMode: d.paymentMode,
          customerId: d.customerId ?? null,
        },
      });
      // 2. Discount sanity check.
      const flag = evaluateUnusualDiscount({
        discount: totalDiscount,
        subtotal: subtotalAbs,
        pctThreshold,
        amountThreshold,
      });
      if (flag) {
        await logActivity({
          shopId: user.shopId,
          branchId: branch.id,
          userId: user.sub,
          kind: ActivityKind.UNUSUAL_DISCOUNT,
          severity: ActivitySeverity.ALERT,
          entityType: 'Invoice',
          entityId: result.invoice.id,
          summary:
            `Unusual discount on ${full?.invoiceNo ?? ''}: ${flag.reason}`,
          detail: {
            invoiceNo: full?.invoiceNo,
            discount: totalDiscount,
            subtotal: subtotalAbs,
            pct: flag.pct,
          },
        });
      }

      // ── WhatsApp transactional send (fire-and-forget) ───────────
      // Picks up the customer's phone (or the walk-in cache), runs the
      // shop's per-event opt-in + credentials gate, posts the
      // "invoice_ready" template. Failures are silently logged in
      // WhatsAppMessage so the bill save itself never depends on
      // Meta's availability.
      const customerPhone =
        full?.customer?.phone ?? d.customerPhoneCache ?? '';
      const customerName =
        full?.customer?.name ?? d.customerNameCache ?? 'Customer';
      if (customerPhone && full) {
        const shopName = (
          await prisma.shop.findUnique({
            where: { id: user.shopId },
            select: { name: true },
          })
        )?.name ?? 'Vybix';
        sendShopMessageBackground({
          shopId: user.shopId,
          to: customerPhone,
          recipientName: customerName,
          templateName: 'invoice_ready',
          bodyVariables: [
            customerName,
            full.invoiceNo,
            shopName,
            Number(full.total).toFixed(0),
          ],
          bodyPreview:
            `Hi ${customerName}, your invoice ${full.invoiceNo} ` +
            `from ${shopName} for ₹${Number(full.total).toFixed(0)} is ready.`,
          category: 'INVOICE',
          entityType: 'Invoice',
          entityId: full.id,
        });
      }

      return reply.code(201).send({ invoice: full });
    },
  );

  /** GET /invoices — recent list with filters */
  app.get(
    '/invoices',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'invoice.view');
      if (!user) return;
      const q = (req.query ?? {}) as {
        q?: string;
        status?: string;
        from?: string;
        to?: string;
      };
      const invoices = await prisma.invoice.findMany({
        where: {
          shopId: user.shopId,
          ...(q.status && q.status !== 'ALL'
            ? { status: q.status as InvoiceStatus }
            : {}),
          ...(q.from ? { issuedAt: { gte: new Date(q.from) } } : {}),
          ...(q.to
            ? {
                issuedAt: {
                  ...(q.from ? { gte: new Date(q.from) } : {}),
                  lte: new Date(q.to),
                },
              }
            : {}),
          ...(q.q
            ? {
                OR: [
                  { invoiceNo: { contains: q.q, mode: 'insensitive' } },
                  { customerNameCache: { contains: q.q, mode: 'insensitive' } },
                  { customer: { name: { contains: q.q, mode: 'insensitive' } } },
                  { customer: { phone: { contains: q.q } } },
                ],
              }
            : {}),
        },
        include: {
          customer: { select: { id: true, name: true, phone: true } },
          branch: { select: { id: true, name: true, code: true } },
        },
        orderBy: { issuedAt: 'desc' },
        take: 100,
      });
      return reply.send({ invoices });
    },
  );

  /** GET /invoices/:id — full detail */
  app.get(
    '/invoices/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'invoice.view');
      if (!user) return;
      const { id } = req.params as { id: string };
      const invoice = await prisma.invoice.findFirst({
        where: { id, shopId: user.shopId },
        include: {
          lines: { include: { product: true } },
          customer: true,
          branch: true,
          payments: true,
          createdBy: { select: { id: true, name: true } },
          phonesSold: true,
        },
      });
      if (!invoice) return reply.code(404).send({ error: 'NOT_FOUND' });
      return reply.send({ invoice });
    },
  );

  /**
   * POST /invoices/:id/void
   *
   * Cancels an invoice. Atomic: flips status to CANCELLED, restores
   * stock (BranchStock + PhoneItem), and writes an INVOICE_VOID
   * ALERT entry to the activity log with the reason. Permission: an
   * explicit `invoice.void`.
   */
  const voidBody = z.object({
    reason: z.string().min(3).max(500),
  });
  app.post(
    '/invoices/:id/void',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'invoice.void');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = voidBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          message: 'A reason (3-500 chars) is required.',
        });
      }
      const invoice = await prisma.invoice.findFirst({
        where: { id, shopId: user.shopId },
        include: {
          lines: { select: { productId: true, quantity: true } },
          phonesSold: { select: { id: true } },
        },
      });
      if (!invoice) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (invoice.status === 'CANCELLED') {
        return reply.code(409).send({
          error: 'ALREADY_VOID',
          message: 'This invoice is already void.',
        });
      }

      await prisma.$transaction(async (tx) => {
        // 1. Restore non-serialised stock per line. Skip lines without a
        //    product (service / repair / labour lines have productId = null).
        for (const line of invoice.lines) {
          if (!line.productId) continue;
          const productId = line.productId;
          await tx.branchStock.upsert({
            where: {
              branchId_productId: {
                branchId: invoice.branchId,
                productId,
              },
            },
            create: {
              id: ulid(),
              branchId: invoice.branchId,
              productId,
              quantity: Number(line.quantity),
            },
            update: {
              quantity: { increment: Number(line.quantity) },
            },
          });
          await tx.stockMovement.create({
            data: {
              id: ulid(),
              shopId: invoice.shopId,
              branchId: invoice.branchId,
              productId,
              type: 'RETURN',
              quantity: Number(line.quantity),
              referenceId: invoice.id,
              notes: `Invoice ${invoice.invoiceNo} voided: ${parsed.data.reason}`,
              byUserId: user.sub,
            },
          });
        }
        // 2. Restore serialised phones to IN_STOCK.
        if (invoice.phonesSold.length > 0) {
          await tx.phoneItem.updateMany({
            where: { id: { in: invoice.phonesSold.map((p) => p.id) } },
            data: { status: 'IN_STOCK' },
          });
        }
        // 3. Mark invoice CANCELLED with provenance.
        await tx.invoice.update({
          where: { id: invoice.id },
          data: {
            status: 'CANCELLED',
            voidedAt: new Date(),
            voidedById: user.sub,
            voidReason: parsed.data.reason,
          },
        });
        // 4. Activity log — ALERT severity so it surfaces in the
        //    owner's "needs attention" filter.
        await logActivity({
          tx,
          shopId: invoice.shopId,
          branchId: invoice.branchId,
          userId: user.sub,
          kind: ActivityKind.INVOICE_VOID,
          severity: ActivitySeverity.ALERT,
          entityType: 'Invoice',
          entityId: invoice.id,
          summary:
            `Voided invoice ${invoice.invoiceNo} ` +
            `(₹${Number(invoice.total).toFixed(0)}) — ${parsed.data.reason}`,
          detail: {
            invoiceNo: invoice.invoiceNo,
            total: Number(invoice.total),
            reason: parsed.data.reason,
          },
        });
      });

      return reply.send({ ok: true });
    },
  );

  /**
   * POST /invoices/:id/payments — record an additional payment against
   * an outstanding invoice (CREDIT / PARTIALLY_PAID). Updates the
   * status and fires the `payment_received` WhatsApp template.
   */
  const addPaymentBody = z.object({
    amount: z.number().positive(),
    mode: z.enum(['CASH', 'UPI', 'CARD', 'BANK_TRANSFER', 'CREDIT', 'MIXED']),
    reference: z.string().optional().nullable(),
    notes: z.string().optional().nullable(),
  });
  app.post(
    '/invoices/:id/payments',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'invoice.create');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = addPaymentBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const inv = await prisma.invoice.findFirst({
        where: { id, shopId: user.shopId },
        include: {
          customer: { select: { name: true, phone: true } },
        },
      });
      if (!inv) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (inv.status === 'CANCELLED') {
        return reply.code(400).send({ error: 'INVOICE_VOID' });
      }
      const newPaid = Number(inv.amountPaid) + parsed.data.amount;
      const total = Number(inv.total);
      const newStatus: InvoiceStatus =
        newPaid >= total - 0.5
          ? InvoiceStatus.PAID
          : newPaid > 0
            ? InvoiceStatus.PARTIALLY_PAID
            : inv.status;

      await prisma.$transaction(async (tx) => {
        await tx.payment.create({
          data: {
            id: ulid(),
            invoiceId: inv.id,
            amount: parsed.data.amount,
            mode: parsed.data.mode as PaymentMode,
            reference: parsed.data.reference ?? null,
          },
        });
        await tx.invoice.update({
          where: { id: inv.id },
          data: {
            amountPaid: newPaid,
            status: newStatus,
          },
        });
      });

      // Fire payment_received WhatsApp (best-effort, never blocks).
      const phone = inv.customer?.phone ?? '';
      const name =
        inv.customer?.name ?? inv.customerNameCache ?? 'Customer';
      if (phone) {
        sendShopMessageBackground({
          shopId: user.shopId,
          to: phone,
          recipientName: name,
          templateName: 'payment_received',
          bodyVariables: [
            name,
            parsed.data.amount.toFixed(0),
            inv.invoiceNo,
          ],
          bodyPreview:
            `Hi ${name}, we have received your payment of ` +
            `₹${parsed.data.amount.toFixed(0)} towards invoice ` +
            `${inv.invoiceNo}.`,
          category: 'PAYMENT',
          entityType: 'Invoice',
          entityId: inv.id,
        });
      }

      return reply.send({ ok: true, newStatus, newAmountPaid: newPaid });
    },
  );
}
