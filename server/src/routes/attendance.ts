import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { prisma } from '../prisma.js';
import { requirePermission, requireShopUser } from '../lib/permissions.js';

/**
 * Returns the calendar date the client considers "today", as a UTC-midnight
 * Date that we use as the unique key in the Attendance table.
 *
 * Accepts an explicit `clientDate` (YYYY-MM-DD) so the timezone is decided by
 * the user's device, not the server. When the client doesn't send one we
 * fall back to IST (UTC+5:30) — the target market's timezone — instead of
 * UTC, so the day rolls over at midnight India time rather than 5:30 AM IST.
 */
function todayDate(clientDate?: string): Date {
  if (clientDate && /^\d{4}-\d{2}-\d{2}$/.test(clientDate)) {
    const [y, m, d] = clientDate.split('-').map((s) => Number(s));
    if (
      Number.isFinite(y) &&
      Number.isFinite(m) &&
      Number.isFinite(d) &&
      m >= 1 &&
      m <= 12 &&
      d >= 1 &&
      d <= 31
    ) {
      return new Date(Date.UTC(y, m - 1, d));
    }
  }
  // Fallback: derive Y/M/D in IST (UTC+5:30) from the server clock so the
  // "today" boundary aligns with India local midnight.
  const now = new Date();
  const istShifted = new Date(now.getTime() + 5.5 * 60 * 60 * 1000);
  const y = istShifted.getUTCFullYear();
  const m = istShifted.getUTCMonth();
  const d = istShifted.getUTCDate();
  return new Date(Date.UTC(y, m, d));
}

export async function attendanceRoutes(app: FastifyInstance) {
  // ── Check in (self) ─────────────────────────────────────────
  app.post(
    '/attendance/check-in',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'attendance.self');
      if (!user) return;

      const body = z
        .object({
          lat: z.number().optional(),
          lng: z.number().optional(),
          note: z.string().optional(),
          localDate: z
            .string()
            .regex(/^\d{4}-\d{2}-\d{2}$/)
            .optional(),
        })
        .safeParse(req.body ?? {});
      if (!body.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });

      const dbUser = await prisma.user.findUnique({
        where: { id: user.sub },
        include: { primaryBranch: true },
      });
      if (!dbUser) return reply.code(404).send({ error: 'USER_NOT_FOUND' });

      const today = todayDate(body.data.localDate);
      const existing = await prisma.attendance.findUnique({
        where: { userId_date: { userId: user.sub, date: today } },
      });

      if (existing && existing.checkInAt) {
        return reply
          .code(409)
          .send({ error: 'ALREADY_CHECKED_IN', attendance: existing });
      }

      const record = existing
        ? await prisma.attendance.update({
            where: { id: existing.id },
            data: {
              checkInAt: new Date(),
              checkInLat: body.data.lat,
              checkInLng: body.data.lng,
              note: body.data.note ?? existing.note,
            },
          })
        : await prisma.attendance.create({
            data: {
              id: ulid(),
              shopId: user.shopId,
              branchId: dbUser.primaryBranchId ?? '',
              userId: user.sub,
              date: today,
              checkInAt: new Date(),
              checkInLat: body.data.lat,
              checkInLng: body.data.lng,
              note: body.data.note,
            },
          });
      return reply.send({ attendance: record });
    },
  );

  // ── Check out (self) ────────────────────────────────────────
  app.post(
    '/attendance/check-out',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'attendance.self');
      if (!user) return;

      const body = z
        .object({
          lat: z.number().optional(),
          lng: z.number().optional(),
          localDate: z
            .string()
            .regex(/^\d{4}-\d{2}-\d{2}$/)
            .optional(),
        })
        .safeParse(req.body ?? {});
      if (!body.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });

      const today = todayDate(body.data.localDate);
      // Fall back to the most recent open shift if there's no record for
      // "today" — handles staff who clock in just before midnight and out
      // just after, where "today" has rolled over but the open shift is on
      // the previous calendar day.
      let existing = await prisma.attendance.findUnique({
        where: { userId_date: { userId: user.sub, date: today } },
      });
      if (!existing || !existing.checkInAt || existing.checkOutAt) {
        const openShift = await prisma.attendance.findFirst({
          where: {
            userId: user.sub,
            checkInAt: { not: null },
            checkOutAt: null,
          },
          orderBy: { date: 'desc' },
        });
        if (openShift) existing = openShift;
      }
      if (!existing || !existing.checkInAt) {
        return reply.code(400).send({
          error: 'NOT_CHECKED_IN',
          message: 'You need to check in before checking out.',
        });
      }
      if (existing.checkOutAt) {
        return reply.code(409).send({
          error: 'ALREADY_CHECKED_OUT',
          attendance: existing,
        });
      }

      const updated = await prisma.attendance.update({
        where: { id: existing.id },
        data: {
          checkOutAt: new Date(),
          checkOutLat: body.data.lat,
          checkOutLng: body.data.lng,
        },
      });
      return reply.send({ attendance: updated });
    },
  );

  // ── Today / me ──────────────────────────────────────────────
  app.get(
    '/attendance/me/today',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const q = (req.query ?? {}) as { localDate?: string };
      const today = todayDate(q.localDate);
      const a = await prisma.attendance.findUnique({
        where: { userId_date: { userId: user.sub, date: today } },
      });
      return reply.send({ attendance: a, date: today.toISOString() });
    },
  );

  // ── My history (defaults to last 30 days) ───────────────────
  app.get(
    '/attendance/me',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const q = (req.query ?? {}) as { from?: string; to?: string };
      let from: Date;
      let to: Date | undefined;
      if (q.from && /^\d{4}-\d{2}-\d{2}$/.test(q.from)) {
        const [y, m, d] = q.from.split('-').map(Number);
        from = new Date(Date.UTC(y, m - 1, d));
      } else {
        from = new Date();
        from.setDate(from.getDate() - 30);
      }
      if (q.to && /^\d{4}-\d{2}-\d{2}$/.test(q.to)) {
        const [y, m, d] = q.to.split('-').map(Number);
        to = new Date(Date.UTC(y, m - 1, d));
      }
      const list = await prisma.attendance.findMany({
        where: {
          userId: user.sub,
          date: {
            gte: from,
            ...(to ? { lte: to } : {}),
          },
        },
        orderBy: { date: 'desc' },
      });
      return reply.send({ attendance: list });
    },
  );

  // ── Owner: view any staff attendance ────────────────────────
  app.get(
    '/attendance',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'attendance.view_all');
      if (!user) return;
      const q = (req.query ?? {}) as {
        userId?: string;
        from?: string;
        to?: string;
      };
      const list = await prisma.attendance.findMany({
        where: {
          shopId: user.shopId,
          ...(q.userId ? { userId: q.userId } : {}),
          ...(q.from ? { date: { gte: new Date(q.from) } } : {}),
          ...(q.to ? { date: { lte: new Date(q.to) } } : {}),
        },
        include: {
          user: { select: { id: true, name: true, phone: true } },
        },
        orderBy: [{ date: 'desc' }, { checkInAt: 'desc' }],
        take: 200,
      });
      return reply.send({ attendance: list });
    },
  );
}
