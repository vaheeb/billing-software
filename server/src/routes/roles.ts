import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { ShopRoleType } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';
import {
  PERMISSION_CATALOG,
  ALL_PERMISSIONS,
} from '../lib/permissionCatalog.js';

// Catalog imported above — keep the local var names so the rest of this
// file works unchanged. The block below was the old inlined catalog and
// is now dead code, kept (commented) only as a fallback marker.
const _LEGACY_CATALOG_UNUSED: Array<{
  group: string;
  items: Array<{ key: string; label: string; hint?: string }>;
}> = [
  {
    group: 'Sales & Billing',
    items: [
      { key: 'invoice.create', label: 'Create invoices' },
      { key: 'invoice.view', label: 'View invoices' },
      { key: 'invoice.void', label: 'Void invoices' },
      { key: 'exchange.create', label: 'Create phone exchanges' },
      { key: 'exchange.view', label: 'View exchanges' },
      { key: 'return.create', label: 'Record sales returns / refunds' },
      { key: 'return.view', label: 'View sales returns' },
      { key: 'usedphone.view', label: 'View second-hand phone purchases' },
      { key: 'usedphone.create', label: 'Buy second-hand phones from customers' },
      { key: 'usedphone.pay', label: 'Pay sellers for second-hand phones' },
    ],
  },
  {
    group: 'Customers',
    items: [
      { key: 'customer.view', label: 'View customers' },
      { key: 'customer.create', label: 'Add customers' },
      { key: 'customer.edit', label: 'Edit customers' },
    ],
  },
  {
    group: 'Inventory',
    items: [
      { key: 'product.view', label: 'View products' },
      { key: 'product.create', label: 'Add products' },
      { key: 'product.edit', label: 'Edit products' },
      { key: 'product.delete', label: 'Delete products' },
      { key: 'stock.audit', label: 'Daily stock attendance' },
    ],
  },
  {
    group: 'Service & Repair',
    items: [
      { key: 'service.create', label: 'Create repair jobs' },
      { key: 'service.view', label: 'View repair jobs' },
      { key: 'service.edit', label: 'Update repair jobs' },
      { key: 'service.delete', label: 'Delete repair jobs' },
    ],
  },
  {
    group: 'Finance',
    items: [
      { key: 'expense.view', label: 'View expenses' },
      { key: 'expense.create', label: 'Record expenses' },
      { key: 'income.view', label: 'View income' },
      { key: 'income.create', label: 'Record income' },
      { key: 'supplier.view', label: 'View suppliers' },
      { key: 'supplier.manage', label: 'Manage suppliers & purchases' },
    ],
  },
  {
    group: 'Team',
    items: [
      { key: 'staff.manage', label: 'Manage staff' },
      { key: 'role.manage', label: 'Manage roles & permissions' },
      { key: 'attendance.self', label: 'Check in / check out' },
      { key: 'attendance.view_all', label: "See everyone's attendance" },
      { key: 'leave.request', label: 'Request leave' },
      { key: 'leave.approve', label: 'Approve / reject leave' },
    ],
  },
  {
    group: 'Insights',
    items: [
      { key: 'dashboard.view', label: 'View dashboard' },
      { key: 'reports.view', label: 'View reports' },
    ],
  },
  {
    group: 'Partners',
    items: [
      { key: 'partners.view', label: "View partner shops' stock" },
      { key: 'partners.manage', label: 'Manage partner network' },
    ],
  },
  {
    group: 'Shop settings',
    items: [
      { key: 'branch.manage', label: 'Manage branches' },
      { key: 'settings.manage', label: 'Edit shop info & logo' },
    ],
  },
];

// (PERMISSION_CATALOG + ALL_PERMISSIONS imported from lib/permissionCatalog.ts)
// Suppress "declared but unused" for the old local placeholder list above.
void _LEGACY_CATALOG_UNUSED;

export async function roleRoutes(app: FastifyInstance) {
  /** Permissions catalog (static, for UI) */
  app.get(
    '/permissions-catalog',
    { onRequest: [app.authenticate] },
    async (_req, reply) => {
      return reply.send({ catalog: PERMISSION_CATALOG });
    },
  );

  /** Create a role. */
  const createBody = z.object({
    name: z.string().min(2),
    permissions: z.array(z.string()).default([]),
  });
  app.post(
    '/roles',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'role.manage');
      if (!user) return;
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const existing = await prisma.role.findFirst({
        where: { shopId: user.shopId, name: parsed.data.name },
      });
      if (existing) {
        return reply.code(409).send({
          error: 'NAME_TAKEN',
          message: 'A role with this name already exists.',
        });
      }
      // Filter permissions to valid set
      const perms = parsed.data.permissions.filter((p) =>
        ALL_PERMISSIONS.includes(p),
      );
      const created = await prisma.role.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          name: parsed.data.name,
          type: ShopRoleType.CUSTOM,
          permissions: perms,
        },
      });
      return reply.code(201).send({ role: created });
    },
  );

  /** Update role (name + permissions). */
  const patchBody = z.object({
    name: z.string().min(2).optional(),
    permissions: z.array(z.string()).optional(),
  });
  app.patch(
    '/roles/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'role.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = patchBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const role = await prisma.role.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!role) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (role.name === 'Owner' && parsed.data.permissions) {
        return reply.code(400).send({
          error: 'OWNER_LOCKED',
          message: "The Owner role's permissions cannot be edited.",
        });
      }
      // Validate name uniqueness
      if (parsed.data.name && parsed.data.name !== role.name) {
        const clash = await prisma.role.findFirst({
          where: {
            shopId: user.shopId,
            name: parsed.data.name,
            id: { not: id },
          },
        });
        if (clash) {
          return reply.code(409).send({ error: 'NAME_TAKEN' });
        }
      }
      const perms = parsed.data.permissions
        ?.filter((p) => ALL_PERMISSIONS.includes(p));
      const updated = await prisma.role.update({
        where: { id },
        data: {
          ...(parsed.data.name !== undefined
            ? { name: parsed.data.name }
            : {}),
          ...(perms !== undefined ? { permissions: perms } : {}),
        },
      });
      return reply.send({ role: updated });
    },
  );

  /** Delete role (only if zero users). */
  app.delete(
    '/roles/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'role.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const role = await prisma.role.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!role) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (role.type === 'OWNER') {
        return reply.code(400).send({
          error: 'SYSTEM_ROLE',
          message: 'Cannot delete the Owner role.',
        });
      }
      const userCount = await prisma.user.count({
        where: { roleId: id },
      });
      if (userCount > 0) {
        return reply.code(400).send({
          error: 'HAS_USERS',
          message: `${userCount} staff members are assigned to this role. Move them first.`,
        });
      }
      await prisma.role.delete({ where: { id } });
      return reply.send({ ok: true });
    },
  );

  /**
   * Extended roles list with user counts for the Roles screen.
   * (Plain /roles GET still exists in staff.ts for dropdowns.)
   */
  app.get(
    '/roles/with-counts',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'role.manage');
      if (!user) return;
      const roles = await prisma.role.findMany({
        where: { shopId: user.shopId },
        orderBy: [{ type: 'asc' }, { name: 'asc' }],
      });
      const counts = await prisma.user.groupBy({
        by: ['roleId'],
        where: { shopId: user.shopId },
        _count: { _all: true },
      });
      const countMap = new Map(counts.map((c) => [c.roleId, c._count._all]));
      return reply.send({
        roles: roles.map((r) => ({
          ...r,
          userCount: countMap.get(r.id) ?? 0,
        })),
      });
    },
  );
}
