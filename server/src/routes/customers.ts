import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';

export async function customerRoutes(app: FastifyInstance) {
  /** Search customers with aggregate totals. Query: ?q= */
  app.get(
    '/customers',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'customer.view');
      if (!user) return;
      const q = (req.query ?? {}) as { q?: string; withTotals?: string };
      const customers = await prisma.customer.findMany({
        where: {
          shopId: user.shopId,
          ...(q.q
            ? {
                OR: [
                  { name: { contains: q.q, mode: 'insensitive' } },
                  { phone: { contains: q.q } },
                  { email: { contains: q.q, mode: 'insensitive' } },
                ],
              }
            : {}),
        },
        orderBy: { name: 'asc' },
        take: 200,
      });
      if (q.withTotals === 'false') {
        return reply.send({ customers });
      }
      // Aggregate invoice totals per customer
      const ids = customers.map((c) => c.id);
      const groups = await prisma.invoice.groupBy({
        by: ['customerId'],
        where: {
          shopId: user.shopId,
          customerId: { in: ids },
          status: { not: 'CANCELLED' },
        },
        _sum: { total: true, amountPaid: true },
        _count: { _all: true },
        _max: { issuedAt: true },
      });
      const map = new Map(groups.map((g) => [g.customerId!, g]));
      return reply.send({
        customers: customers.map((c) => {
          const g = map.get(c.id);
          const purchased = Number(g?._sum.total ?? 0);
          const paid = Number(g?._sum.amountPaid ?? 0);
          return {
            ...c,
            totals: {
              invoiceCount: g?._count._all ?? 0,
              purchased,
              paid,
              outstanding: Math.max(0, purchased - paid),
              lastPurchaseAt: g?._max.issuedAt ?? null,
            },
          };
        }),
      });
    },
  );

  /** Get one customer with purchase history. */
  app.get(
    '/customers/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'customer.view');
      if (!user) return;
      const { id } = req.params as { id: string };
      const customer = await prisma.customer.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!customer) return reply.code(404).send({ error: 'NOT_FOUND' });
      const invoices = await prisma.invoice.findMany({
        where: { customerId: id, shopId: user.shopId },
        orderBy: { issuedAt: 'desc' },
        include: {
          branch: { select: { id: true, name: true, code: true } },
        },
      });
      const totals = invoices.reduce(
        (acc, inv) => {
          if (inv.status === 'CANCELLED') return acc;
          acc.purchased += Number(inv.total);
          acc.paid += Number(inv.amountPaid);
          return acc;
        },
        { purchased: 0, paid: 0 },
      );
      return reply.send({
        customer,
        invoices,
        totals: {
          invoiceCount: invoices.filter((i) => i.status !== 'CANCELLED').length,
          purchased: totals.purchased,
          paid: totals.paid,
          outstanding: Math.max(0, totals.purchased - totals.paid),
        },
      });
    },
  );

  /** Update a customer. */
  app.patch(
    '/customers/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'customer.edit');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = createBody.partial().safeParse(req.body);
      if (!parsed.success) {
        return reply
          .code(400)
          .send({ error: 'INVALID_INPUT', details: parsed.error.flatten() });
      }
      const existing = await prisma.customer.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!existing) return reply.code(404).send({ error: 'NOT_FOUND' });
      // If phone is being changed, ensure uniqueness
      if (parsed.data.phone && parsed.data.phone !== existing.phone) {
        const clash = await prisma.customer.findFirst({
          where: {
            shopId: user.shopId,
            phone: parsed.data.phone,
            id: { not: id },
          },
        });
        if (clash)
          return reply.code(409).send({
            error: 'PHONE_TAKEN',
            message: 'Another customer already has this phone.',
          });
      }
      const updated = await prisma.customer.update({
        where: { id },
        data: parsed.data,
      });
      return reply.send({ customer: updated });
    },
  );

  const createBody = z.object({
    name: z.string().min(2),
    phone: z.string().min(6),
    altPhone: z.string().optional().nullable(),
    email: z.string().email().optional().nullable(),
    gstin: z.string().optional().nullable(),
    address: z.string().optional().nullable(),
    city: z.string().optional().nullable(),
    pincode: z.string().optional().nullable(),
    notes: z.string().optional().nullable(),
  });

  app.post(
    '/customers',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'customer.create');
      if (!user) return;
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;
      // If a customer with this phone already exists in shop, return it.
      const existing = await prisma.customer.findFirst({
        where: { shopId: user.shopId, phone: d.phone },
      });
      if (existing) {
        return reply.code(200).send({ customer: existing, existed: true });
      }
      const created = await prisma.customer.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          name: d.name,
          phone: d.phone,
          altPhone: d.altPhone ?? null,
          email: d.email ?? null,
          gstin: d.gstin ?? null,
          address: d.address ?? null,
          city: d.city ?? null,
          pincode: d.pincode ?? null,
          notes: d.notes ?? null,
        },
      });
      return reply.code(201).send({ customer: created });
    },
  );
}
