import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { ServiceDeviceType, ServiceStatus } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';
import { loadMe } from '../lib/activeBranch.js';
import { sendShopMessageBackground } from '../lib/whatsapp/sender.js';
import { ensureFeature, loadShopGates } from '../lib/billing/planGates.js';

/** FY that starts in April (Indian tax year). */
function fiscalYearOf(d: Date): number {
  return d.getMonth() < 3 ? d.getFullYear() - 1 : d.getFullYear();
}

function formatJobNo(branchCode: string, fy: number, seq: number) {
  const yyStart = String(fy).slice(2);
  const yyEnd = String(fy + 1).slice(2);
  return `${branchCode}/SRV/${yyStart}-${yyEnd}/${String(seq).padStart(4, '0')}`;
}

export async function serviceRoutes(app: FastifyInstance) {
  // ── Create a service job ────────────────────────────────────
  const createBody = z.object({
    branchId: z.string().optional(),
    customerId: z.string().optional().nullable(),
    customerNameCache: z.string().optional().nullable(),
    customerPhoneCache: z.string().optional().nullable(),
    deviceType: z.enum([
      'PHONE', 'LAPTOP', 'DESKTOP', 'TABLET', 'PRINTER', 'OTHER',
    ]),
    deviceBrand: z.string().optional().nullable(),
    deviceModel: z.string().optional().nullable(),
    serialOrImei: z.string().optional().nullable(),
    accessories: z.string().optional().nullable(),
    issueDescription: z.string().min(3),
    expectedReturnAt: z.string().optional().nullable(),
    estimatedCost: z.number().optional().nullable(),
    advancePaid: z.number().optional().nullable(),
    technicianId: z.string().optional().nullable(),
    notes: z.string().optional().nullable(),
  });

  app.post(
    '/services',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'service.create');
      if (!user) return;
      // Plan gate: Service module is Business+
      const gates = await loadShopGates(user.shopId);
      if (!gates) {
        return reply.code(402).send({ error: 'PLAN_GATE' });
      }
      const gate = ensureFeature(gates.limits, 'hasService', 'BUSINESS');
      if (!gate.ok) return reply.code(gate.statusCode).send(gate.body);
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply
          .code(400)
          .send({ error: 'INVALID_INPUT', details: parsed.error.flatten() });
      }
      const d = parsed.data;

      // Pick branch: requested, else user's primary, else main
      let branch = d.branchId
        ? await prisma.branch.findFirst({
            where: { id: d.branchId, shopId: user.shopId },
          })
        : null;
      if (!branch) {
        const me = await loadMe(req);
        if (me?.primaryBranchId) {
          branch = await prisma.branch.findFirst({
            where: { id: me.primaryBranchId },
          });
        }
      }
      if (!branch) {
        branch = await prisma.branch.findFirst({
          where: { shopId: user.shopId, isMain: true },
        });
      }
      if (!branch) {
        return reply.code(400).send({ error: 'NO_BRANCH' });
      }

      // Per-branch, per-FY sequence
      const fy = fiscalYearOf(new Date());
      const counter = await prisma.serviceCounter.upsert({
        where: { branchId_fyStart: { branchId: branch.id, fyStart: fy } },
        update: { lastNumber: { increment: 1 } },
        create: {
          id: ulid(),
          shopId: user.shopId,
          branchId: branch.id,
          fyStart: fy,
          lastNumber: 1,
        },
      });
      const seq = counter.lastNumber;
      const jobNumber = formatJobNo(branch.code, fy, seq);

      const job = await prisma.serviceJob.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          branchId: branch.id,
          jobNumber,
          fyStart: fy,
          seqNumber: seq,
          customerId: d.customerId ?? null,
          customerNameCache: d.customerNameCache ?? null,
          customerPhoneCache: d.customerPhoneCache ?? null,
          deviceType: d.deviceType as ServiceDeviceType,
          deviceBrand: d.deviceBrand ?? null,
          deviceModel: d.deviceModel ?? null,
          serialOrImei: d.serialOrImei ?? null,
          accessories: d.accessories ?? null,
          issueDescription: d.issueDescription,
          expectedReturnAt: d.expectedReturnAt
            ? new Date(d.expectedReturnAt)
            : null,
          estimatedCost: d.estimatedCost ?? null,
          advancePaid: d.advancePaid ?? 0,
          technicianId: d.technicianId ?? null,
          notes: d.notes ?? null,
          createdById: user.sub,
        },
      });
      return reply.code(201).send({ job });
    },
  );

  // ── List service jobs ───────────────────────────────────────
  app.get(
    '/services',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'service.view');
      if (!user) return;
      const q = (req.query ?? {}) as {
        status?: string;
        q?: string;
        branchId?: string;
      };
      const jobs = await prisma.serviceJob.findMany({
        where: {
          shopId: user.shopId,
          ...(q.status && q.status !== 'ALL'
            ? { status: q.status as ServiceStatus }
            : {}),
          ...(q.branchId ? { branchId: q.branchId } : {}),
          ...(q.q
            ? {
                OR: [
                  { jobNumber: { contains: q.q, mode: 'insensitive' } },
                  { customerNameCache: { contains: q.q, mode: 'insensitive' } },
                  { customerPhoneCache: { contains: q.q } },
                  { deviceBrand: { contains: q.q, mode: 'insensitive' } },
                  { deviceModel: { contains: q.q, mode: 'insensitive' } },
                  { serialOrImei: { contains: q.q } },
                ],
              }
            : {}),
        },
        include: {
          customer: { select: { id: true, name: true, phone: true } },
          branch: { select: { id: true, name: true, code: true } },
          technician: { select: { id: true, name: true } },
        },
        orderBy: [{ submittedAt: 'desc' }],
        take: 200,
      });
      return reply.send({ jobs });
    },
  );

  // ── Get one ─────────────────────────────────────────────────
  app.get(
    '/services/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'service.view');
      if (!user) return;
      const { id } = req.params as { id: string };
      const job = await prisma.serviceJob.findFirst({
        where: { id, shopId: user.shopId },
        include: {
          customer: true,
          branch: true,
          technician: { select: { id: true, name: true } },
          createdBy: { select: { id: true, name: true } },
        },
      });
      if (!job) return reply.code(404).send({ error: 'NOT_FOUND' });
      return reply.send({ job });
    },
  );

  // ── Update status / diagnosis / cost / etc. ─────────────────
  const updateBody = z.object({
    status: z.enum([
      'RECEIVED', 'IN_DIAGNOSIS', 'WAITING_FOR_PARTS',
      'IN_REPAIR', 'READY_FOR_PICKUP', 'DELIVERED', 'CANCELLED',
    ]).optional(),
    diagnosis: z.string().optional().nullable(),
    actionTaken: z.string().optional().nullable(),
    estimatedCost: z.number().optional().nullable(),
    actualCost: z.number().optional().nullable(),
    advancePaid: z.number().optional().nullable(),
    expectedReturnAt: z.string().optional().nullable(),
    technicianId: z.string().optional().nullable(),
    notes: z.string().optional().nullable(),
  });

  app.patch(
    '/services/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'service.edit');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = updateBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const d = parsed.data;

      const existing = await prisma.serviceJob.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!existing) return reply.code(404).send({ error: 'NOT_FOUND' });

      const updates: any = {};
      if (d.status !== undefined) updates.status = d.status;
      if (d.diagnosis !== undefined) updates.diagnosis = d.diagnosis;
      if (d.actionTaken !== undefined) updates.actionTaken = d.actionTaken;
      if (d.estimatedCost !== undefined)
        updates.estimatedCost = d.estimatedCost;
      if (d.actualCost !== undefined) updates.actualCost = d.actualCost;
      if (d.advancePaid !== undefined) updates.advancePaid = d.advancePaid;
      if (d.expectedReturnAt !== undefined) {
        updates.expectedReturnAt = d.expectedReturnAt
          ? new Date(d.expectedReturnAt)
          : null;
      }
      if (d.technicianId !== undefined)
        updates.technicianId = d.technicianId;
      if (d.notes !== undefined) updates.notes = d.notes;

      // Auto-set completed/delivered times from status transitions
      if (
        d.status === 'READY_FOR_PICKUP' &&
        !existing.completedAt
      ) {
        updates.completedAt = new Date();
      }
      if (d.status === 'DELIVERED' && !existing.deliveredAt) {
        updates.deliveredAt = new Date();
        if (!existing.completedAt) updates.completedAt = new Date();
      }

      const job = await prisma.serviceJob.update({
        where: { id },
        data: updates,
        include: {
          customer: true,
          branch: true,
          technician: { select: { id: true, name: true } },
        },
      });

      // ── WhatsApp: notify the customer when status crosses one of
      //    the four customer-facing milestones. We skip silent
      //    transitions like IN_DIAGNOSIS → WAITING_FOR_PARTS.
      if (
        d.status &&
        d.status !== existing.status &&
        ['RECEIVED', 'IN_REPAIR', 'READY_FOR_PICKUP', 'DELIVERED'].includes(
          d.status,
        )
      ) {
        const phone =
          job.customer?.phone ?? job.customerPhoneCache ?? '';
        const name =
          job.customer?.name ?? job.customerNameCache ?? 'Customer';
        if (phone) {
          const friendly = ({
            RECEIVED: 'received',
            IN_REPAIR: 'in repair',
            READY_FOR_PICKUP: 'ready for pickup',
            DELIVERED: 'delivered',
          } as const)[d.status as
            | 'RECEIVED'
            | 'IN_REPAIR'
            | 'READY_FOR_PICKUP'
            | 'DELIVERED'];
          sendShopMessageBackground({
            shopId: user.shopId,
            to: phone,
            recipientName: name,
            templateName: 'service_status',
            bodyVariables: [name, job.jobNumber, friendly],
            bodyPreview:
              `Hi ${name}, your repair job ${job.jobNumber} is now ${friendly}.`,
            category: 'SERVICE_STATUS',
            entityType: 'ServiceJob',
            entityId: job.id,
          });
        }
      }

      return reply.send({ job });
    },
  );
}
