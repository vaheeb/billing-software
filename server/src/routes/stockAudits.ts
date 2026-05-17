import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { StockAuditItemStatus } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';
import { loadMe } from '../lib/activeBranch.js';
import { logActivity } from '../lib/activityLogger.js';
import { ActivityKind, ActivitySeverity } from '@prisma/client';

function todayDate() {
  const d = new Date();
  d.setUTCHours(0, 0, 0, 0);
  return d;
}

export async function stockAuditRoutes(app: FastifyInstance) {
  // ── Today's audit for my branch (auto-resolves branch) ─────
  app.get(
    '/stock-audits/today',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'stock.audit');
      if (!user) return;

      const me = await loadMe(req);
      let branchId = me?.primaryBranchId;
      if (!branchId) {
        const mainBranch = await prisma.branch.findFirst({
          where: { shopId: user.shopId, isMain: true },
        });
        branchId = mainBranch?.id;
      }
      if (!branchId) {
        return reply.code(400).send({ error: 'NO_BRANCH' });
      }

      const today = todayDate();
      const audit = await prisma.stockAudit.findUnique({
        where: { branchId_date: { branchId, date: today } },
        include: {
          items: {
            include: {
              phoneItem: {
                include: {
                  product: {
                    select: { id: true, name: true, brand: true, model: true },
                  },
                },
              },
            },
            orderBy: { phoneItem: { createdAt: 'asc' } },
          },
          startedBy: { select: { id: true, name: true } },
        },
      });

      // Expected items right now (everything in stock)
      const expectedCount = await prisma.phoneItem.count({
        where: { branchId, status: 'IN_STOCK' },
      });

      return reply.send({
        audit,
        branchId,
        expectedCount,
      });
    },
  );

  // ── Start a new audit for today ────────────────────────────
  app.post(
    '/stock-audits',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'stock.audit');
      if (!user) return;

      const me = await loadMe(req);
      let branchId = me?.primaryBranchId;
      if (!branchId) {
        const mainBranch = await prisma.branch.findFirst({
          where: { shopId: user.shopId, isMain: true },
        });
        branchId = mainBranch?.id;
      }
      if (!branchId) return reply.code(400).send({ error: 'NO_BRANCH' });

      const today = todayDate();
      const existing = await prisma.stockAudit.findUnique({
        where: { branchId_date: { branchId, date: today } },
      });
      if (existing) {
        return reply.code(409).send({
          error: 'ALREADY_STARTED',
          message: "Today's audit was already started.",
          audit: existing,
        });
      }

      const items = await prisma.phoneItem.findMany({
        where: { branchId, status: 'IN_STOCK' },
        select: { id: true },
      });

      const auditId = ulid();
      await prisma.$transaction([
        prisma.stockAudit.create({
          data: {
            id: auditId,
            shopId: user.shopId,
            branchId,
            date: today,
            startedById: user.sub,
          },
        }),
        ...items.map((it) =>
          prisma.stockAuditItem.create({
            data: {
              id: ulid(),
              auditId,
              phoneItemId: it.id,
              status: 'PENDING',
            },
          }),
        ),
      ]);

      const audit = await prisma.stockAudit.findUnique({
        where: { id: auditId },
        include: {
          items: {
            include: {
              phoneItem: {
                include: {
                  product: {
                    select: { id: true, name: true, brand: true, model: true },
                  },
                },
              },
            },
          },
        },
      });
      return reply.code(201).send({ audit });
    },
  );

  // ── Mark a single item ─────────────────────────────────────
  const markBody = z.object({
    status: z.enum(['PRESENT', 'MISSING', 'DAMAGED', 'EXTRA', 'PENDING']),
    notes: z.string().optional().nullable(),
  });
  app.patch(
    '/stock-audits/:id/items/:itemId',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'stock.audit');
      if (!user) return;
      const { id, itemId } = req.params as { id: string; itemId: string };
      const parsed = markBody.safeParse(req.body);
      if (!parsed.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });

      const audit = await prisma.stockAudit.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!audit) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (audit.completedAt) {
        return reply.code(400).send({
          error: 'COMPLETED',
          message: 'This audit is already completed.',
        });
      }

      // Tenancy guard: itemId must belong to THIS audit (which we already
      // verified belongs to user.shopId). updateMany returns count=0 if not.
      const result = await prisma.stockAuditItem.updateMany({
        where: { id: itemId, auditId: id },
        data: {
          status: parsed.data.status as StockAuditItemStatus,
          markedAt: new Date(),
          markedById: user.sub,
          notes: parsed.data.notes ?? null,
        },
      });
      if (result.count === 0) {
        return reply.code(404).send({ error: 'NOT_FOUND' });
      }
      const updated = await prisma.stockAuditItem.findUnique({
        where: { id: itemId },
      });
      return reply.send({ item: updated });
    },
  );

  // ── Mark by IMEI/serial (for scan workflow) ────────────────
  const markByScan = z.object({
    identifier: z.string().min(1),
    status: z
      .enum(['PRESENT', 'MISSING', 'DAMAGED', 'EXTRA', 'PENDING'])
      .default('PRESENT'),
  });
  app.post(
    '/stock-audits/:id/scan',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'stock.audit');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = markByScan.safeParse(req.body);
      if (!parsed.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      const audit = await prisma.stockAudit.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!audit) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (audit.completedAt) {
        return reply.code(400).send({ error: 'COMPLETED' });
      }
      const identifier = parsed.data.identifier.trim();

      // Match audit item whose phoneItem has this IMEI1/IMEI2/serial
      const item = await prisma.stockAuditItem.findFirst({
        where: {
          auditId: id,
          phoneItem: {
            OR: [
              { imei1: identifier },
              { imei2: identifier },
              { serialNo: identifier },
            ],
          },
        },
      });
      if (!item) {
        return reply.code(404).send({
          error: 'NOT_IN_AUDIT',
          message: 'No device in this audit matches that identifier.',
        });
      }
      const updated = await prisma.stockAuditItem.update({
        where: { id: item.id },
        data: {
          status: parsed.data.status as StockAuditItemStatus,
          markedAt: new Date(),
          markedById: user.sub,
        },
      });
      return reply.send({ item: updated });
    },
  );

  // ── Bulk mark (mark all remaining pending as PRESENT) ──────
  const bulkBody = z.object({
    fromStatus: z
      .enum(['PENDING', 'PRESENT', 'MISSING', 'DAMAGED'])
      .default('PENDING'),
    toStatus: z.enum(['PRESENT', 'MISSING', 'DAMAGED']),
  });
  app.post(
    '/stock-audits/:id/bulk-mark',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'stock.audit');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = bulkBody.safeParse(req.body);
      if (!parsed.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      const audit = await prisma.stockAudit.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!audit) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (audit.completedAt) {
        return reply.code(400).send({ error: 'COMPLETED' });
      }
      const { count } = await prisma.stockAuditItem.updateMany({
        where: {
          auditId: id,
          status: parsed.data.fromStatus as StockAuditItemStatus,
        },
        data: {
          status: parsed.data.toStatus as StockAuditItemStatus,
          markedAt: new Date(),
          markedById: user.sub,
        },
      });
      return reply.send({ count });
    },
  );

  // ── Complete the audit ─────────────────────────────────────
  app.post(
    '/stock-audits/:id/complete',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'stock.audit');
      if (!user) return;
      const { id } = req.params as { id: string };

      const audit = await prisma.stockAudit.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!audit) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (audit.completedAt) {
        return reply.code(400).send({ error: 'ALREADY_COMPLETED' });
      }

      // Auto-mark any remaining PENDING items as MISSING
      await prisma.stockAuditItem.updateMany({
        where: { auditId: id, status: 'PENDING' },
        data: {
          status: 'MISSING',
          markedAt: new Date(),
          markedById: user.sub,
        },
      });

      const updated = await prisma.stockAudit.update({
        where: { id },
        data: { completedAt: new Date() },
        include: {
          items: {
            include: {
              phoneItem: {
                include: {
                  product: {
                    select: { id: true, name: true, brand: true, model: true },
                  },
                },
              },
            },
          },
        },
      });

      // ── Activity log: count discrepancies and emit ALERT entries ──
      const missing = updated.items.filter((i) => i.status === 'MISSING');
      const damaged = updated.items.filter((i) => i.status === 'DAMAGED');
      const extra = updated.items.filter((i) => i.status === 'EXTRA');
      const totalIssues = missing.length + damaged.length + extra.length;

      // 1. Always log the close itself.
      await logActivity({
        shopId: user.shopId,
        branchId: updated.branchId,
        userId: user.sub,
        kind: ActivityKind.STOCK_AUDIT_CLOSE,
        severity:
          totalIssues > 0 ? ActivitySeverity.WARN : ActivitySeverity.INFO,
        entityType: 'StockAudit',
        entityId: updated.id,
        summary: totalIssues > 0
          ? `Stock audit closed with ${totalIssues} discrepanc${totalIssues === 1 ? 'y' : 'ies'} ` +
              `(${missing.length} missing, ${damaged.length} damaged, ${extra.length} extra)`
          : 'Stock audit closed — everything matched',
        detail: {
          auditId: updated.id,
          missing: missing.length,
          damaged: damaged.length,
          extra: extra.length,
          totalItems: updated.items.length,
        },
      });

      // 2. One ALERT row per discrepancy class so owners get a precise
      //    breakdown in the Activity Logs screen.
      const briefList = (xs: typeof missing, max = 5) =>
        xs
          .slice(0, max)
          .map((i) => {
            const p = i.phoneItem?.product;
            const id =
              i.phoneItem?.imei1 ?? i.phoneItem?.serialNo ?? i.phoneItemId;
            return p ? `${p.brand ?? ''} ${p.model ?? p.name} (${id})` : id;
          })
          .filter(Boolean)
          .join(', ') + (xs.length > max ? ` …and ${xs.length - max} more` : '');

      if (missing.length > 0) {
        await logActivity({
          shopId: user.shopId,
          branchId: updated.branchId,
          userId: user.sub,
          kind: ActivityKind.STOCK_MISMATCH,
          severity: ActivitySeverity.ALERT,
          entityType: 'StockAudit',
          entityId: updated.id,
          summary:
            `${missing.length} unit${missing.length === 1 ? '' : 's'} ` +
            `missing in stock audit: ${briefList(missing)}`,
          detail: {
            auditId: updated.id,
            kind: 'MISSING',
            count: missing.length,
            ids: missing.map((i) => i.phoneItemId),
          },
        });
      }
      if (damaged.length > 0) {
        await logActivity({
          shopId: user.shopId,
          branchId: updated.branchId,
          userId: user.sub,
          kind: ActivityKind.STOCK_MISMATCH,
          severity: ActivitySeverity.ALERT,
          entityType: 'StockAudit',
          entityId: updated.id,
          summary:
            `${damaged.length} unit${damaged.length === 1 ? '' : 's'} ` +
            `marked damaged: ${briefList(damaged)}`,
          detail: {
            auditId: updated.id,
            kind: 'DAMAGED',
            count: damaged.length,
            ids: damaged.map((i) => i.phoneItemId),
          },
        });
      }
      if (extra.length > 0) {
        await logActivity({
          shopId: user.shopId,
          branchId: updated.branchId,
          userId: user.sub,
          kind: ActivityKind.STOCK_MISMATCH,
          severity: ActivitySeverity.WARN,
          entityType: 'StockAudit',
          entityId: updated.id,
          summary:
            `${extra.length} extra unit${extra.length === 1 ? '' : 's'} ` +
            `found in stock audit: ${briefList(extra)}`,
          detail: {
            auditId: updated.id,
            kind: 'EXTRA',
            count: extra.length,
            ids: extra.map((i) => i.phoneItemId),
          },
        });
      }

      return reply.send({ audit: updated });
    },
  );

  // ── History (last 30) ──────────────────────────────────────
  app.get(
    '/stock-audits',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'stock.audit');
      if (!user) return;
      const audits = await prisma.stockAudit.findMany({
        where: { shopId: user.shopId },
        include: {
          branch: { select: { id: true, name: true, code: true } },
          startedBy: { select: { id: true, name: true } },
          _count: { select: { items: true } },
          items: {
            select: { status: true },
          },
        },
        orderBy: { date: 'desc' },
        take: 30,
      });
      // Build summary counts per audit
      const list = audits.map((a) => {
        const counts = {
          present: 0, missing: 0, damaged: 0, extra: 0, pending: 0,
        };
        for (const it of a.items) {
          if (it.status === 'PRESENT') counts.present++;
          else if (it.status === 'MISSING') counts.missing++;
          else if (it.status === 'DAMAGED') counts.damaged++;
          else if (it.status === 'EXTRA') counts.extra++;
          else counts.pending++;
        }
        return {
          id: a.id,
          date: a.date,
          startedAt: a.startedAt,
          completedAt: a.completedAt,
          branch: a.branch,
          startedBy: a.startedBy,
          totalItems: a.items.length,
          counts,
        };
      });
      return reply.send({ audits: list });
    },
  );
}
