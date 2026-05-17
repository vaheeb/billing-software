import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { LeaveType, LeaveStatus } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission, requireShopUser } from '../lib/permissions.js';

export async function leaveRoutes(app: FastifyInstance) {
  // ── Staff: request leave ────────────────────────────────────
  const requestBody = z.object({
    leaveType: z.enum([
      'CASUAL', 'SICK', 'HALF_DAY', 'UNPAID', 'EMERGENCY', 'OTHER',
    ]),
    startDate: z.string(), // YYYY-MM-DD
    endDate: z.string(),
    reason: z.string().min(3),
  });

  app.post(
    '/leaves',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'leave.request');
      if (!user) return;
      const parsed = requestBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;
      const start = new Date(d.startDate);
      const end = new Date(d.endDate);
      if (end.getTime() < start.getTime()) {
        return reply.code(400).send({
          error: 'INVALID_DATES',
          message: 'End date cannot be before start date.',
        });
      }
      const leave = await prisma.leaveRequest.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          userId: user.sub,
          leaveType: d.leaveType as LeaveType,
          startDate: start,
          endDate: end,
          reason: d.reason,
        },
      });
      return reply.code(201).send({ leave });
    },
  );

  // ── Staff: my leaves ────────────────────────────────────────
  app.get(
    '/leaves/me',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const list = await prisma.leaveRequest.findMany({
        where: { userId: user.sub },
        orderBy: { createdAt: 'desc' },
        include: {
          reviewer: { select: { id: true, name: true } },
        },
      });
      return reply.send({ leaves: list });
    },
  );

  // ── Staff: cancel own pending leave ─────────────────────────
  app.post(
    '/leaves/:id/cancel',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const { id } = req.params as { id: string };
      const leave = await prisma.leaveRequest.findFirst({
        where: { id, userId: user.sub },
      });
      if (!leave) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (leave.status !== 'PENDING') {
        return reply.code(400).send({
          error: 'NOT_CANCELLABLE',
          message: 'Only pending requests can be cancelled.',
        });
      }
      const updated = await prisma.leaveRequest.update({
        where: { id },
        data: { status: 'CANCELLED' },
      });
      return reply.send({ leave: updated });
    },
  );

  // ── Owner: list all leaves ──────────────────────────────────
  app.get(
    '/leaves',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'leave.approve');
      if (!user) return;
      const q = (req.query ?? {}) as { status?: string };
      const list = await prisma.leaveRequest.findMany({
        where: {
          shopId: user.shopId,
          ...(q.status && q.status !== 'ALL'
            ? { status: q.status as LeaveStatus }
            : {}),
        },
        include: {
          user: { select: { id: true, name: true, phone: true } },
          reviewer: { select: { id: true, name: true } },
        },
        orderBy: [{ status: 'asc' }, { createdAt: 'desc' }],
      });
      return reply.send({ leaves: list });
    },
  );

  // ── Owner: approve / reject ─────────────────────────────────
  const reviewBody = z.object({
    status: z.enum(['APPROVED', 'REJECTED']),
    note: z.string().optional().nullable(),
  });
  app.patch(
    '/leaves/:id/review',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'leave.approve');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = reviewBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const leave = await prisma.leaveRequest.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!leave) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (leave.status !== 'PENDING') {
        return reply.code(400).send({
          error: 'NOT_PENDING',
          message: 'Only pending requests can be reviewed.',
        });
      }
      const updated = await prisma.leaveRequest.update({
        where: { id },
        data: {
          status: parsed.data.status,
          reviewedById: user.sub,
          reviewedAt: new Date(),
          reviewNote: parsed.data.note ?? null,
        },
        include: {
          user: { select: { id: true, name: true, phone: true } },
          reviewer: { select: { id: true, name: true } },
        },
      });
      return reply.send({ leave: updated });
    },
  );
}
