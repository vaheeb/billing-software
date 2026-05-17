import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { PaymentMode } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';
import { loadMe } from '../lib/activeBranch.js';

export async function expenseRoutes(app: FastifyInstance) {
  // ── Expenses ────────────────────────────────────────────────
  app.get(
    '/expenses',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'expense.view');
      if (!user) return;
      const q = (req.query ?? {}) as {
        q?: string;
        category?: string;
        from?: string;
        to?: string;
      };
      const expenses = await prisma.expense.findMany({
        where: {
          shopId: user.shopId,
          ...(q.category && q.category !== 'ALL'
            ? { category: q.category }
            : {}),
          ...(q.from
            ? {
                spentAt: {
                  gte: new Date(q.from),
                  ...(q.to ? { lte: new Date(q.to) } : {}),
                },
              }
            : q.to
                ? { spentAt: { lte: new Date(q.to) } }
                : {}),
          ...(q.q
            ? {
                OR: [
                  { category: { contains: q.q, mode: 'insensitive' } },
                  { note: { contains: q.q, mode: 'insensitive' } },
                ],
              }
            : {}),
        },
        include: {
          byUser: { select: { id: true, name: true } },
          branch: { select: { id: true, name: true, code: true } },
        },
        orderBy: { spentAt: 'desc' },
        take: 300,
      });
      const totalsByCat = await prisma.expense.groupBy({
        by: ['category'],
        where: { shopId: user.shopId },
        _sum: { amount: true },
        _count: { _all: true },
      });
      return reply.send({
        expenses,
        totalsByCategory: totalsByCat.map((t) => ({
          category: t.category,
          total: Number(t._sum.amount ?? 0),
          count: t._count._all,
        })),
      });
    },
  );

  const createBody = z.object({
    branchId: z.string().optional(),
    category: z.string().min(2),
    amount: z.number().positive(),
    paymentMode: z
      .enum(['CASH', 'UPI', 'CARD', 'BANK_TRANSFER', 'CREDIT', 'MIXED'])
      .default('CASH'),
    note: z.string().optional().nullable(),
    spentAt: z.string().optional().nullable(),
  });

  app.post(
    '/expenses',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'expense.create');
      if (!user) return;
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;
      const me = await loadMe(req);
      let branchId = d.branchId ?? me?.primaryBranchId;
      if (!branchId) {
        const main = await prisma.branch.findFirst({
          where: { shopId: user.shopId, isMain: true },
        });
        branchId = main?.id;
      }
      if (!branchId) return reply.code(400).send({ error: 'NO_BRANCH' });
      const created = await prisma.expense.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          branchId,
          category: d.category,
          amount: d.amount,
          paymentMode: d.paymentMode as PaymentMode,
          note: d.note ?? null,
          spentAt: d.spentAt ? new Date(d.spentAt) : new Date(),
          byUserId: user.sub,
        },
      });
      return reply.code(201).send({ expense: created });
    },
  );

  app.delete(
    '/expenses/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'expense.create');
      if (!user) return;
      const { id } = req.params as { id: string };
      const exp = await prisma.expense.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!exp) return reply.code(404).send({ error: 'NOT_FOUND' });
      await prisma.expense.delete({ where: { id } });
      return reply.send({ ok: true });
    },
  );
}
