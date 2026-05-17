import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import bcrypt from 'bcryptjs';
import { ShopRoleType } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';
import { loadShopGates } from '../lib/billing/planGates.js';

export async function branchRoutes(app: FastifyInstance) {
  /** List branches with aggregate stats. */
  app.get(
    '/branches',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'branch.manage');
      if (!user) return;

      const branches = await prisma.branch.findMany({
        where: { shopId: user.shopId },
        orderBy: [{ isMain: 'desc' }, { name: 'asc' }],
      });

      const now = new Date();
      const monthStart = new Date(now.getFullYear(), now.getMonth(), 1);

      // Compute stats per branch
      const results = await Promise.all(
        branches.map(async (b) => {
          const [
            userCount,
            invoicesThisMonth,
            invoicesAll,
            phoneStock,
            branchStockAgg,
            admins,
          ] = await Promise.all([
            prisma.user.count({
              where: { primaryBranchId: b.id, active: true },
            }),
            prisma.invoice.aggregate({
              where: {
                branchId: b.id,
                status: { not: 'CANCELLED' },
                issuedAt: { gte: monthStart },
              },
              _sum: { total: true },
              _count: { _all: true },
            }),
            prisma.invoice.count({
              where: {
                branchId: b.id,
                status: { not: 'CANCELLED' },
              },
            }),
            prisma.phoneItem.count({
              where: { branchId: b.id, status: 'IN_STOCK' },
            }),
            prisma.branchStock.aggregate({
              where: { branchId: b.id },
              _sum: { quantity: true },
            }),
            // Up to 3 active users on this branch with MANAGER/OWNER role —
            // shown as "branch admins" on the card.
            prisma.user.findMany({
              where: {
                primaryBranchId: b.id,
                active: true,
                role: {
                  type: { in: [ShopRoleType.MANAGER, ShopRoleType.OWNER] },
                },
              },
              select: {
                id: true,
                name: true,
                phone: true,
                role: { select: { name: true, type: true } },
              },
              orderBy: { createdAt: 'asc' },
              take: 3,
            }),
          ]);
          return {
            ...b,
            admins: admins.map((u) => ({
              id: u.id,
              name: u.name,
              phone: u.phone,
              role: u.role.name,
              roleType: u.role.type,
            })),
            stats: {
              userCount,
              invoicesThisMonth: invoicesThisMonth._count._all,
              salesThisMonth: Number(invoicesThisMonth._sum.total ?? 0),
              invoicesAll,
              phoneUnitsInStock: phoneStock,
              accessoriesUnits:
                branchStockAgg._sum.quantity ?? 0,
            },
          };
        }),
      );
      return reply.send({ branches: results });
    },
  );

  /** Create a branch.
   *
   * Optionally provisions a login for the branch in the same transaction:
   * `admin: { name, phone, password, email? }`. The new user is attached to
   * the shop's "Branch Manager" role (MANAGER type) and bound to the new
   * branch via `primaryBranchId`, so they can only see / act on their own
   * branch's data on subsequent logins.
   */
  const adminBody = z.object({
    name: z.string().min(2).max(80),
    phone: z.string().min(4).max(20),
    password: z.string().min(8).max(128),
    email: z.string().email().optional().nullable(),
  });
  const createBody = z.object({
    name: z.string().min(2),
    code: z.string().min(2).max(12),
    address: z.string().optional().nullable(),
    phone: z.string().optional().nullable(),
    isMain: z.boolean().default(false),
    admin: adminBody.optional(),
  });

  app.post(
    '/branches',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'branch.manage');
      if (!user) return;
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;
      const existing = await prisma.branch.findFirst({
        where: {
          shopId: user.shopId,
          code: { equals: d.code, mode: 'insensitive' },
        },
      });
      if (existing) {
        return reply.code(409).send({
          error: 'CODE_TAKEN',
          message: 'A branch with this code already exists.',
        });
      }

      // ── Plan gate: Growth = 1 branch · Business = 3 · Enterprise unlim
      const gates = await loadShopGates(user.shopId);
      if (!gates) {
        return reply
          .code(402)
          .send({ error: 'PLAN_GATE', message: 'Subscription required.' });
      }
      const branchCount = await prisma.branch.count({
        where: { shopId: user.shopId },
      });
      if (
        gates.limits.maxBranches !== -1 &&
        branchCount >= gates.limits.maxBranches
      ) {
        return reply.code(402).send({
          error: 'PLAN_GATE',
          feature: 'maxBranches',
          requiredPlan:
            branchCount >= 3 ? 'ENTERPRISE' : 'BUSINESS',
          currentLimit: gates.limits.maxBranches,
          message:
            'You\'ve reached the branch limit on your current plan. ' +
            'Upgrade to add more.',
        });
      }

      // If admin creds provided, validate the phone is not already taken
      // BEFORE entering the transaction so we get a clean 409.
      if (d.admin) {
        const phoneClash = await prisma.user.findFirst({
          where: { phone: d.admin.phone },
          select: { id: true },
        });
        if (phoneClash) {
          return reply.code(409).send({
            error: 'PHONE_TAKEN',
            message:
              'That phone is already registered as a user. Pick a different one for the branch login.',
          });
        }
      }

      // Find (or fall back to) the Branch Manager role for this shop.
      let managerRoleId: string | null = null;
      if (d.admin) {
        const mgr = await prisma.role.findFirst({
          where: { shopId: user.shopId, type: ShopRoleType.MANAGER },
          select: { id: true },
        });
        if (!mgr) {
          return reply.code(400).send({
            error: 'NO_MANAGER_ROLE',
            message:
              'No Branch Manager role exists for this shop. Create one first.',
          });
        }
        managerRoleId = mgr.id;
      }

      const passwordHash = d.admin
        ? await bcrypt.hash(d.admin.password, 10)
        : null;

      const result = await prisma.$transaction(async (tx) => {
        if (d.isMain) {
          await tx.branch.updateMany({
            where: { shopId: user.shopId, isMain: true },
            data: { isMain: false },
          });
        }
        const branch = await tx.branch.create({
          data: {
            id: ulid(),
            shopId: user.shopId,
            name: d.name,
            code: d.code.toUpperCase(),
            address: d.address ?? null,
            phone: d.phone ?? null,
            isMain: d.isMain,
          },
        });
        let adminUser: { id: string; name: string; phone: string } | null =
          null;
        if (d.admin && managerRoleId && passwordHash) {
          const u = await tx.user.create({
            data: {
              id: ulid(),
              shopId: user.shopId,
              primaryBranchId: branch.id,
              roleId: managerRoleId,
              name: d.admin.name,
              phone: d.admin.phone,
              email: d.admin.email ?? null,
              passwordHash,
            },
            select: { id: true, name: true, phone: true },
          });
          adminUser = u;
        }
        return { branch, adminUser };
      });
      return reply.code(201).send({
        branch: result.branch,
        admin: result.adminUser,
      });
    },
  );

  /** Update branch. */
  const patchBody = z.object({
    name: z.string().min(2).optional(),
    code: z.string().min(2).max(12).optional(),
    address: z.string().optional().nullable(),
    phone: z.string().optional().nullable(),
    active: z.boolean().optional(),
  });
  app.patch(
    '/branches/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'branch.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = patchBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const existing = await prisma.branch.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!existing) return reply.code(404).send({ error: 'NOT_FOUND' });

      if (parsed.data.code && parsed.data.code !== existing.code) {
        const clash = await prisma.branch.findFirst({
          where: {
            shopId: user.shopId,
            code: {
              equals: parsed.data.code,
              mode: 'insensitive',
            },
            id: { not: id },
          },
        });
        if (clash) {
          return reply.code(409).send({ error: 'CODE_TAKEN' });
        }
      }

      // Don't allow deactivating the only active main branch.
      if (parsed.data.active === false && existing.isMain) {
        return reply.code(400).send({
          error: 'MAIN_BRANCH_CANT_DEACTIVATE',
          message:
            'Set another branch as main first, then deactivate this one.',
        });
      }

      const updated = await prisma.branch.update({
        where: { id },
        data: {
          ...(parsed.data.name !== undefined
            ? { name: parsed.data.name }
            : {}),
          ...(parsed.data.code !== undefined
            ? { code: parsed.data.code.toUpperCase() }
            : {}),
          ...(parsed.data.address !== undefined
            ? { address: parsed.data.address }
            : {}),
          ...(parsed.data.phone !== undefined
            ? { phone: parsed.data.phone }
            : {}),
          ...(parsed.data.active !== undefined
            ? { active: parsed.data.active }
            : {}),
        },
      });
      return reply.send({ branch: updated });
    },
  );

  /** Set branch as the main one (demotes others). */
  app.post(
    '/branches/:id/set-main',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'branch.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const branch = await prisma.branch.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!branch) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (!branch.active) {
        return reply.code(400).send({
          error: 'INACTIVE',
          message: 'Cannot set an inactive branch as main.',
        });
      }
      await prisma.$transaction([
        prisma.branch.updateMany({
          where: { shopId: user.shopId, id: { not: id } },
          data: { isMain: false },
        }),
        prisma.branch.update({
          where: { id },
          data: { isMain: true },
        }),
      ]);
      return reply.send({ ok: true });
    },
  );

  /** Delete a branch — only if empty of data. */
  app.delete(
    '/branches/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'branch.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const branch = await prisma.branch.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!branch) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (branch.isMain) {
        return reply.code(400).send({
          error: 'IS_MAIN',
          message:
            'Cannot delete the main branch. Set another as main first.',
        });
      }
      const [users, invoices, phoneItems, purchases, services] =
        await Promise.all([
          prisma.user.count({ where: { primaryBranchId: id } }),
          prisma.invoice.count({ where: { branchId: id } }),
          prisma.phoneItem.count({ where: { branchId: id } }),
          prisma.purchase.count({ where: { branchId: id } }),
          prisma.serviceJob.count({ where: { branchId: id } }),
        ]);
      if (users + invoices + phoneItems + purchases + services > 0) {
        return reply.code(400).send({
          error: 'HAS_DATA',
          message:
            'Branch has staff / invoices / stock / purchases / services attached. Deactivate it instead of deleting.',
          counts: { users, invoices, phoneItems, purchases, services },
        });
      }
      await prisma.branch.delete({ where: { id } });
      return reply.send({ ok: true });
    },
  );
}
