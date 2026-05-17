import type { FastifyInstance } from 'fastify';
import {
  ActivityKind,
  ActivitySeverity,
  Prisma,
} from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';

/**
 * Owner-facing activity log endpoints.
 *
 * Permission `attendance.view_all` is reused as the gate — owners /
 * managers who can see everyone's attendance also see everyone's
 * activity. Cashiers and regular staff cannot reach this route.
 */
export async function activityRoutes(app: FastifyInstance) {
  /**
   * GET /activity
   *   ?userId=…
   *   ?severity=INFO|WARN|ALERT
   *   ?kind=INVOICE_VOID,UNUSUAL_DISCOUNT  (csv)
   *   ?from=YYYY-MM-DD&to=YYYY-MM-DD
   *   ?branchId=…
   *   ?limit=200 (max 500)
   */
  app.get(
    '/activity',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(
        req,
        reply,
        'attendance.view_all',
      );
      if (!user) return;

      const q = (req.query ?? {}) as {
        userId?: string;
        severity?: string;
        kind?: string;
        from?: string;
        to?: string;
        branchId?: string;
        limit?: string;
      };

      const where: Prisma.ActivityLogWhereInput = { shopId: user.shopId };

      if (q.userId) where.userId = q.userId;
      if (q.branchId) where.branchId = q.branchId;
      if (q.severity && q.severity !== 'ALL') {
        where.severity = q.severity as ActivitySeverity;
      }
      if (q.kind) {
        const kinds = q.kind
          .split(',')
          .map((s) => s.trim())
          .filter(Boolean) as ActivityKind[];
        if (kinds.length > 0) where.kind = { in: kinds };
      }
      if (q.from || q.to) {
        const range: { gte?: Date; lte?: Date } = {};
        if (q.from && /^\d{4}-\d{2}-\d{2}$/.test(q.from)) {
          const [y, m, d] = q.from.split('-').map(Number);
          range.gte = new Date(Date.UTC(y, m - 1, d));
        }
        if (q.to && /^\d{4}-\d{2}-\d{2}$/.test(q.to)) {
          const [y, m, d] = q.to.split('-').map(Number);
          // Inclusive end of day.
          range.lte = new Date(Date.UTC(y, m - 1, d, 23, 59, 59));
        }
        where.createdAt = range;
      }

      const limit = Math.min(
        Math.max(Number(q.limit ?? 200), 1),
        500,
      );

      const rows = await prisma.activityLog.findMany({
        where,
        include: {
          user: { select: { id: true, name: true, phone: true } },
          branch: { select: { id: true, name: true, code: true } },
        },
        orderBy: { createdAt: 'desc' },
        take: limit,
      });

      return reply.send({ activity: rows });
    },
  );

  /**
   * GET /activity/summary
   *
   * Totals by severity over the last 30 days — used to power the
   * dashboard / settings badge ("3 alerts in last 7 days").
   */
  app.get(
    '/activity/summary',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(
        req,
        reply,
        'attendance.view_all',
      );
      if (!user) return;

      const since = new Date();
      since.setDate(since.getDate() - 30);

      const [grouped, alertCount, latestAlert] = await Promise.all([
        prisma.activityLog.groupBy({
          by: ['severity'],
          where: { shopId: user.shopId, createdAt: { gte: since } },
          _count: { _all: true },
        }),
        prisma.activityLog.count({
          where: {
            shopId: user.shopId,
            severity: 'ALERT',
            createdAt: { gte: since },
          },
        }),
        prisma.activityLog.findFirst({
          where: { shopId: user.shopId, severity: 'ALERT' },
          orderBy: { createdAt: 'desc' },
          select: { id: true, summary: true, createdAt: true, kind: true },
        }),
      ]);

      const totals: Record<string, number> = {
        INFO: 0,
        WARN: 0,
        ALERT: 0,
      };
      for (const g of grouped) totals[g.severity] = g._count._all;

      return reply.send({
        last30: totals,
        alertsLast30: alertCount,
        latestAlert,
      });
    },
  );
}
