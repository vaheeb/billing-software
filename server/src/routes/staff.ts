import type { FastifyInstance } from 'fastify';
import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { ulid } from 'ulid';
import { prisma } from '../prisma.js';
import { requirePermission, requireShopUser } from '../lib/permissions.js';
import { maybeCreateExpense } from '../lib/autoLedger.js';
import { loadShopGates } from '../lib/billing/planGates.js';

function monthOf(d: Date): string {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  return `${y}-${m}`;
}

export async function staffRoutes(app: FastifyInstance) {
  // â”€â”€ List staff for current shop (with hours this month + salary paid) â”€â”€
  app.get(
    '/staff',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'staff.manage');
      if (!user) return;

      const staff = await prisma.user.findMany({
        where: { shopId: user.shopId },
        include: {
          role: { select: { id: true, name: true, type: true } },
          primaryBranch: { select: { id: true, name: true, code: true } },
        },
        orderBy: { createdAt: 'asc' },
      });

      const period = monthOf(new Date());
      const [attendanceRows, paymentsRows] = await Promise.all([
        prisma.attendance.findMany({
          where: {
            shopId: user.shopId,
            date: {
              gte: new Date(`${period}-01T00:00:00.000Z`),
            },
          },
          select: {
            userId: true,
            checkInAt: true,
            checkOutAt: true,
          },
        }),
        prisma.salaryPayment.findMany({
          where: { shopId: user.shopId, period },
          select: { userId: true, amount: true },
        }),
      ]);

      const hoursByUser = new Map<string, number>();
      for (const r of attendanceRows) {
        if (r.checkInAt && r.checkOutAt) {
          const h =
            (r.checkOutAt.getTime() - r.checkInAt.getTime()) / 3600000;
          hoursByUser.set(
            r.userId,
            (hoursByUser.get(r.userId) ?? 0) + h,
          );
        }
      }
      const paidByUser = new Map<string, number>();
      for (const p of paymentsRows) {
        paidByUser.set(
          p.userId,
          (paidByUser.get(p.userId) ?? 0) + Number(p.amount),
        );
      }

      return reply.send({
        staff: staff.map((s) => ({
          id: s.id,
          name: s.name,
          phone: s.phone,
          email: s.email,
          active: s.active,
          role: s.role,
          branch: s.primaryBranch,
          joinedOn: s.joinedOn,
          monthlySalary: s.monthlySalary,
          workingHoursPerDay: s.workingHoursPerDay,
          thisMonth: {
            hoursWorked:
              Math.round((hoursByUser.get(s.id) ?? 0) * 10) / 10,
            salaryPaid: paidByUser.get(s.id) ?? 0,
            period,
          },
        })),
      });
    },
  );

  // â”€â”€ Create staff â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const createBody = z.object({
    name: z.string().min(2),
    phone: z.string().min(6),
    email: z.string().email().optional().nullable(),
    password: z.string().min(8).max(128),
    roleId: z.string().min(1),
    branchId: z.string().optional().nullable(),
    joinedOn: z.string().optional().nullable(), // YYYY-MM-DD
    monthlySalary: z.number().optional().nullable(),
    workingHoursPerDay: z.number().optional().nullable(),
  });

  app.post(
    '/staff',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'staff.manage');
      if (!user) return;
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;

      // ── Plan gate: user-count cap (Growth=2, Business=5, Enterprise=∞)
      const gates = await loadShopGates(user.shopId);
      if (!gates) {
        return reply
          .code(402)
          .send({ error: 'PLAN_GATE', message: 'Subscription required.' });
      }
      const userCount = await prisma.user.count({
        where: { shopId: user.shopId, active: true },
      });
      if (
        gates.limits.maxUsers !== -1 &&
        userCount >= gates.limits.maxUsers
      ) {
        return reply.code(402).send({
          error: 'PLAN_GATE',
          feature: 'maxUsers',
          requiredPlan:
            userCount >= 5 ? 'ENTERPRISE' : 'BUSINESS',
          currentLimit: gates.limits.maxUsers,
          message:
            'You\'ve reached the active-user limit on your plan. ' +
            'Upgrade to add more.',
        });
      }

      const role = await prisma.role.findFirst({
        where: { id: d.roleId, shopId: user.shopId },
      });
      if (!role)
        return reply.code(400).send({ error: 'ROLE_NOT_IN_SHOP' });
      const branch = d.branchId
        ? await prisma.branch.findFirst({
            where: { id: d.branchId, shopId: user.shopId },
          })
        : await prisma.branch.findFirst({
            where: { shopId: user.shopId, isMain: true },
          });
      if (!branch)
        return reply.code(400).send({ error: 'BRANCH_NOT_IN_SHOP' });

      const existing = await prisma.user.findFirst({
        where: { phone: d.phone },
      });
      if (existing) {
        return reply
          .code(409)
          .send({
            error: 'PHONE_TAKEN',
            message: 'That phone is already registered.',
          });
      }

      const created = await prisma.user.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          primaryBranchId: branch.id,
          roleId: role.id,
          name: d.name,
          phone: d.phone,
          email: d.email ?? null,
          passwordHash: await bcrypt.hash(d.password, 10),
          joinedOn: d.joinedOn ? new Date(d.joinedOn) : null,
          monthlySalary: d.monthlySalary ?? null,
          workingHoursPerDay: d.workingHoursPerDay ?? 9,
        },
        include: {
          role: { select: { id: true, name: true, type: true } },
          primaryBranch: { select: { id: true, name: true, code: true } },
        },
      });
      return reply.code(201).send({ staff: created });
    },
  );

  // â”€â”€ Update staff (active / salary / role / branch) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const updateBody = z.object({
    active: z.boolean().optional(),
    roleId: z.string().optional(),
    branchId: z.string().optional(),
    joinedOn: z.string().optional().nullable(),
    monthlySalary: z.number().optional().nullable(),
    workingHoursPerDay: z.number().optional().nullable(),
    password: z.string().min(8).max(128).optional(),
  });

  app.patch(
    '/staff/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'staff.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = updateBody.safeParse(req.body);
      if (!parsed.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      const d = parsed.data;

      const target = await prisma.user.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!target) return reply.code(404).send({ error: 'NOT_FOUND' });

      const updated = await prisma.user.update({
        where: { id },
        data: {
          ...(d.active !== undefined ? { active: d.active } : {}),
          ...(d.roleId ? { roleId: d.roleId } : {}),
          ...(d.branchId ? { primaryBranchId: d.branchId } : {}),
          ...(d.joinedOn !== undefined
            ? { joinedOn: d.joinedOn ? new Date(d.joinedOn) : null }
            : {}),
          ...(d.monthlySalary !== undefined
            ? { monthlySalary: d.monthlySalary }
            : {}),
          ...(d.workingHoursPerDay !== undefined
            ? { workingHoursPerDay: d.workingHoursPerDay ?? 9 }
            : {}),
          ...(d.password
            ? { passwordHash: await bcrypt.hash(d.password, 10) }
            : {}),
        },
      });
      return reply.send({ staff: updated });
    },
  );

  // â”€â”€ Roles for this shop (for dropdowns in staff form) â”€â”€â”€â”€â”€â”€â”€
  app.get(
    '/roles',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const roles = await prisma.role.findMany({
        where: { shopId: user.shopId },
        orderBy: { name: 'asc' },
      });
      return reply.send({ roles });
    },
  );

  // â”€â”€ Salary payments: list for one staff â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  app.get(
    '/staff/:id/salary-payments',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'staff.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const payments = await prisma.salaryPayment.findMany({
        where: { userId: id, shopId: user.shopId },
        orderBy: { paidAt: 'desc' },
      });
      return reply.send({ payments });
    },
  );

  // â”€â”€ Salary payments: record one â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const payBody = z.object({
    period: z.string().regex(/^\d{4}-\d{2}$/), // YYYY-MM
    amount: z.number().positive(),
    mode: z
      .enum(['CASH', 'UPI', 'BANK_TRANSFER', 'OTHER'])
      .default('CASH'),
    reference: z.string().optional().nullable(),
    notes: z.string().optional().nullable(),
    paidAt: z.string().optional().nullable(), // ISO
    /// When true, also create a matching Expense row (category="Salary").
    recordAsExpense: z.boolean().default(false),
  });

  app.post(
    '/staff/:id/salary-payments',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'staff.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = payBody.safeParse(req.body);
      if (!parsed.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      const staff = await prisma.user.findFirst({
        where: { id, shopId: user.shopId },
        include: { primaryBranch: true },
      });
      if (!staff) return reply.code(404).send({ error: 'NOT_FOUND' });
      // Pick a branch — staff.primaryBranchId, else shop's main.
      let branchId = staff.primaryBranchId;
      if (!branchId) {
        const main = await prisma.branch.findFirst({
          where: { shopId: user.shopId, isMain: true },
        });
        branchId = main?.id ?? null;
      }
      if (!branchId) return reply.code(400).send({ error: 'NO_BRANCH' });

      const payment = await prisma.$transaction(async (tx) => {
        // The auto-ledger helper expects the unified PaymentMode enum
        // ('CASH'|'UPI'|'CARD'|'BANK_TRANSFER'|'CREDIT'|'MIXED'). Salary
        // mode is a narrower SalaryPaymentMode; map it.
        const salaryMode = parsed.data.mode;
        const ledgerMode =
          salaryMode === 'OTHER' ? 'CASH' : (salaryMode as any);
        const expenseId = await maybeCreateExpense({
          tx,
          shopId: user.shopId,
          branchId: branchId!,
          byUserId: user.sub,
          recordAsExpense: parsed.data.recordAsExpense,
          amount: parsed.data.amount,
          paymentMode: ledgerMode,
          category: 'Salary',
          note:
            `Salary paid to ${staff.name} (${staff.phone}) for ${parsed.data.period}` +
            (parsed.data.notes ? ` — ${parsed.data.notes}` : ''),
        });
        return tx.salaryPayment.create({
          data: {
            id: ulid(),
            shopId: user.shopId,
            userId: id,
            period: parsed.data.period,
            amount: parsed.data.amount,
            mode: parsed.data.mode,
            reference: parsed.data.reference ?? null,
            notes: parsed.data.notes ?? null,
            paidAt: parsed.data.paidAt
              ? new Date(parsed.data.paidAt)
              : new Date(),
            byUserId: user.sub,
            expenseId,
          },
        });
      });
      return reply.code(201).send({ payment });
    },
  );
}
