import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import {
  ProductCategory,
  PhoneCondition,
  PhoneItemStatus,
} from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission } from '../lib/permissions.js';
import { loadMe } from '../lib/activeBranch.js';

export async function productRoutes(app: FastifyInstance) {
  /**
   * List products for current shop with in-stock counts.
   * Query: ?q= (name/brand/model/barcode/sku), ?category=, ?includeInactive=true
   */
  app.get(
    '/products',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'product.view');
      if (!user) return;
      const q = (req.query ?? {}) as {
        q?: string;
        category?: string;
        includeInactive?: string;
      };
      const products = await prisma.product.findMany({
        where: {
          shopId: user.shopId,
          ...(q.includeInactive === 'true' ? {} : { active: true }),
          ...(q.category ? { category: q.category as any } : {}),
          ...(q.q
            ? {
                OR: [
                  { name: { contains: q.q, mode: 'insensitive' } },
                  { brand: { contains: q.q, mode: 'insensitive' } },
                  { model: { contains: q.q, mode: 'insensitive' } },
                  { sku: { contains: q.q, mode: 'insensitive' } },
                  { barcode: { contains: q.q } },
                ],
              }
            : {}),
        },
        orderBy: [{ category: 'asc' }, { name: 'asc' }],
        take: 200,
      });
      // Attach in-stock counts
      const results = await Promise.all(
        products.map(async (p) => {
          let inStock = 0;
          if (p.isSerialized) {
            inStock = await prisma.phoneItem.count({
              where: {
                shopId: user.shopId,
                productId: p.id,
                status: 'IN_STOCK',
              },
            });
          } else {
            const agg = await prisma.branchStock.aggregate({
              where: { productId: p.id },
              _sum: { quantity: true },
            });
            inStock = agg._sum.quantity ?? 0;
          }
          return { ...p, inStock };
        }),
      );
      return reply.send({ products: results });
    },
  );

  /**
   * List in-stock PhoneItems (serialized units) for a product.
   */
  app.get(
    '/products/:id/units',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'product.view');
      if (!user) return;
      const { id } = req.params as { id: string };
      const product = await prisma.product.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!product) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (!product.isSerialized) {
        return reply.send({ product, units: [] });
      }
      const units = await prisma.phoneItem.findMany({
        where: {
          productId: id,
          shopId: user.shopId,
          status: 'IN_STOCK',
        },
        orderBy: { createdAt: 'asc' },
      });
      return reply.send({ product, units });
    },
  );

  /** Full unit list with any status (stock mgmt view). */
  app.get(
    '/products/:id/all-units',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'product.view');
      if (!user) return;
      const { id } = req.params as { id: string };
      const product = await prisma.product.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!product) return reply.code(404).send({ error: 'NOT_FOUND' });
      const units = await prisma.phoneItem.findMany({
        where: { productId: id, shopId: user.shopId },
        orderBy: [{ status: 'asc' }, { createdAt: 'desc' }],
      });
      // Branch stock for non-serialized
      const branchStock = product.isSerialized
          ? []
          : await prisma.branchStock.findMany({
              where: { productId: id, branch: { shopId: user.shopId } },
              include: { branch: { select: { id: true, name: true, code: true } } },
            });
      return reply.send({ product, units, branchStock });
    },
  );

  /** Create a product */
  const createBody = z.object({
    sku: z.string().min(1),
    name: z.string().min(2),
    brand: z.string().optional().nullable(),
    model: z.string().optional().nullable(),
    category: z.enum([
      'PHONE',
      'COMPUTER',
      'ACCESSORY',
      'SIM',
      'REPAIR_SERVICE',
      'OTHER',
    ]),
    hsnCode: z.string().optional().nullable(),
    taxRatePct: z.number().nonnegative().default(18),
    unitPrice: z.number().nonnegative(),
    wholesalePrice: z.number().nonnegative().optional().nullable(),
    costPrice: z.number().nonnegative().optional().nullable(),
    barcode: z.string().optional().nullable(),
    isSerialized: z.boolean().default(false),
    /// Default warranty in months (0 / null = none).
    warrantyMonths: z.number().int().min(0).max(120).optional().nullable(),
    active: z.boolean().default(true),
  });

  app.post(
    '/products',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'product.create');
      if (!user) return;
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success) {
        return reply
          .code(400)
          .send({ error: 'INVALID_INPUT', details: parsed.error.flatten() });
      }
      const d = parsed.data;
      const existing = await prisma.product.findFirst({
        where: { shopId: user.shopId, sku: d.sku },
      });
      if (existing) {
        return reply.code(409).send({
          error: 'SKU_TAKEN',
          message: 'A product with this SKU already exists.',
        });
      }
      const created = await prisma.product.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          sku: d.sku,
          name: d.name,
          brand: d.brand ?? null,
          model: d.model ?? null,
          category: d.category as ProductCategory,
          hsnCode: d.hsnCode ?? null,
          taxRatePct: d.taxRatePct,
          unitPrice: d.unitPrice,
          wholesalePrice: d.wholesalePrice ?? null,
          costPrice: d.costPrice ?? null,
          barcode: d.barcode ?? null,
          isSerialized: d.isSerialized,
          warrantyMonths: d.warrantyMonths ?? null,
          active: d.active,
        },
      });
      return reply.code(201).send({ product: created });
    },
  );

  /** Update a product */
  app.patch(
    '/products/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'product.edit');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = createBody.partial().safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const existing = await prisma.product.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!existing) return reply.code(404).send({ error: 'NOT_FOUND' });
      // isSerialized can only be changed if no units/sales exist
      if (
        parsed.data.isSerialized !== undefined &&
        parsed.data.isSerialized !== existing.isSerialized
      ) {
        const phoneCount = await prisma.phoneItem.count({
          where: { productId: id },
        });
        if (phoneCount > 0) {
          return reply.code(400).send({
            error: 'CANT_CHANGE_SERIALIZATION',
            message:
              'Cannot change serialization — units already tracked for this product.',
          });
        }
      }
      // sku uniqueness if changed
      if (parsed.data.sku && parsed.data.sku !== existing.sku) {
        const clash = await prisma.product.findFirst({
          where: {
            shopId: user.shopId,
            sku: parsed.data.sku,
            id: { not: id },
          },
        });
        if (clash) {
          return reply.code(409).send({ error: 'SKU_TAKEN' });
        }
      }
      const updated = await prisma.product.update({
        where: { id },
        data: {
          ...(parsed.data.sku !== undefined ? { sku: parsed.data.sku } : {}),
          ...(parsed.data.name !== undefined ? { name: parsed.data.name } : {}),
          ...(parsed.data.brand !== undefined ? { brand: parsed.data.brand } : {}),
          ...(parsed.data.model !== undefined ? { model: parsed.data.model } : {}),
          ...(parsed.data.category !== undefined
            ? { category: parsed.data.category as ProductCategory }
            : {}),
          ...(parsed.data.hsnCode !== undefined
            ? { hsnCode: parsed.data.hsnCode }
            : {}),
          ...(parsed.data.taxRatePct !== undefined
            ? { taxRatePct: parsed.data.taxRatePct }
            : {}),
          ...(parsed.data.unitPrice !== undefined
            ? { unitPrice: parsed.data.unitPrice }
            : {}),
          ...(parsed.data.wholesalePrice !== undefined
            ? { wholesalePrice: parsed.data.wholesalePrice }
            : {}),
          ...(parsed.data.costPrice !== undefined
            ? { costPrice: parsed.data.costPrice }
            : {}),
          ...(parsed.data.barcode !== undefined
            ? { barcode: parsed.data.barcode }
            : {}),
          ...(parsed.data.isSerialized !== undefined
            ? { isSerialized: parsed.data.isSerialized }
            : {}),
          ...(parsed.data.warrantyMonths !== undefined
            ? { warrantyMonths: parsed.data.warrantyMonths }
            : {}),
          ...(parsed.data.active !== undefined ? { active: parsed.data.active } : {}),
        },
      });
      return reply.send({ product: updated });
    },
  );

  /** Add a serialized unit (IMEI/serial) in stock */
  const addUnitBody = z.object({
    imei1: z.string().optional().nullable(),
    imei2: z.string().optional().nullable(),
    serialNo: z.string().optional().nullable(),
    color: z.string().optional().nullable(),
    storageGb: z.number().int().optional().nullable(),
    ramGb: z.number().int().optional().nullable(),
    condition: z.enum(['NEW', 'USED', 'REFURBISHED']).default('NEW'),
    purchasePrice: z.number().nonnegative().optional().nullable(),
    sellingPrice: z.number().nonnegative().optional().nullable(),
    branchId: z.string().optional(),
    notes: z.string().optional().nullable(),
  });

  app.post(
    '/products/:id/units',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'product.edit');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = addUnitBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const product = await prisma.product.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!product) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (!product.isSerialized) {
        return reply.code(400).send({
          error: 'NOT_SERIALIZED',
          message:
            'This product is not serialized. Use stock-adjust for quantity.',
        });
      }
      if (!parsed.data.imei1 && !parsed.data.serialNo) {
        return reply.code(400).send({
          error: 'NEED_IDENTIFIER',
          message: 'Enter IMEI or serial number.',
        });
      }
      if (parsed.data.imei1) {
        const clash = await prisma.phoneItem.findFirst({
          where: { shopId: user.shopId, imei1: parsed.data.imei1 },
        });
        if (clash) {
          return reply
            .code(409)
            .send({ error: 'IMEI_TAKEN', message: 'That IMEI already exists.' });
        }
      }
      // Branch
      const me = await loadMe(req);
      let branchId = parsed.data.branchId ?? me?.primaryBranchId;
      if (!branchId) {
        const main = await prisma.branch.findFirst({
          where: { shopId: user.shopId, isMain: true },
        });
        branchId = main?.id;
      }
      if (!branchId) return reply.code(400).send({ error: 'NO_BRANCH' });
      const unit = await prisma.phoneItem.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          branchId,
          productId: id,
          imei1: parsed.data.imei1 ?? null,
          imei2: parsed.data.imei2 ?? null,
          serialNo: parsed.data.serialNo ?? null,
          color: parsed.data.color ?? null,
          storageGb: parsed.data.storageGb ?? null,
          ramGb: parsed.data.ramGb ?? null,
          condition: parsed.data.condition as PhoneCondition,
          status: 'IN_STOCK',
          purchasePrice: parsed.data.purchasePrice ?? null,
          sellingPrice: parsed.data.sellingPrice ?? null,
          notes: parsed.data.notes ?? null,
        },
      });
      await prisma.stockMovement.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          branchId,
          productId: id,
          phoneItemId: unit.id,
          type: 'PURCHASE',
          quantity: 1,
          byUserId: user.sub,
        },
      });
      return reply.code(201).send({ unit });
    },
  );

  /** Update a unit's status/condition */
  const patchUnitBody = z.object({
    status: z
      .enum([
        'IN_STOCK',
        'RESERVED',
        'EXCHANGED_IN',
        'RETURNED',
        'DAMAGED',
      ])
      .optional(),
    condition: z.enum(['NEW', 'USED', 'REFURBISHED']).optional(),
    sellingPrice: z.number().optional().nullable(),
    purchasePrice: z.number().optional().nullable(),
    notes: z.string().optional().nullable(),
  });

  app.patch(
    '/products/:id/units/:unitId',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'product.edit');
      if (!user) return;
      const { id, unitId } = req.params as { id: string; unitId: string };
      const parsed = patchUnitBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const unit = await prisma.phoneItem.findFirst({
        where: { id: unitId, productId: id, shopId: user.shopId },
      });
      if (!unit) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (unit.status === 'SOLD') {
        return reply.code(400).send({
          error: 'ALREADY_SOLD',
          message: 'Sold units can only be updated via a return.',
        });
      }
      const updated = await prisma.phoneItem.update({
        where: { id: unitId },
        data: {
          ...(parsed.data.status !== undefined
            ? { status: parsed.data.status as PhoneItemStatus }
            : {}),
          ...(parsed.data.condition !== undefined
            ? { condition: parsed.data.condition as PhoneCondition }
            : {}),
          ...(parsed.data.sellingPrice !== undefined
            ? { sellingPrice: parsed.data.sellingPrice }
            : {}),
          ...(parsed.data.purchasePrice !== undefined
            ? { purchasePrice: parsed.data.purchasePrice }
            : {}),
          ...(parsed.data.notes !== undefined ? { notes: parsed.data.notes } : {}),
        },
      });
      return reply.send({ unit: updated });
    },
  );

  /** Stock adjust for non-serialized items (per branch). */
  const adjustBody = z.object({
    branchId: z.string().optional(),
    delta: z.number(), // +N to add, -N to remove
    reason: z.string().optional(),
  });
  app.post(
    '/products/:id/stock-adjust',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'product.edit');
      if (!user) return;
      const { id } = req.params as { id: string };
      const parsed = adjustBody.safeParse(req.body);
      if (!parsed.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      const product = await prisma.product.findFirst({
        where: { id, shopId: user.shopId },
      });
      if (!product) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (product.isSerialized) {
        return reply.code(400).send({
          error: 'SERIALIZED',
          message: 'Use unit add/update for serialized products.',
        });
      }
      const me = await loadMe(req);
      let branchId = parsed.data.branchId ?? me?.primaryBranchId;
      if (!branchId) {
        const main = await prisma.branch.findFirst({
          where: { shopId: user.shopId, isMain: true },
        });
        branchId = main?.id;
      }
      if (!branchId) return reply.code(400).send({ error: 'NO_BRANCH' });

      const existing = await prisma.branchStock.findFirst({
        where: { branchId, productId: id },
      });
      const currentQty = existing?.quantity ?? 0;
      const newQty = Math.max(0, currentQty + Math.round(parsed.data.delta));

      const stock = existing
        ? await prisma.branchStock.update({
            where: { id: existing.id },
            data: { quantity: newQty },
          })
        : await prisma.branchStock.create({
            data: {
              id: ulid(),
              branchId,
              productId: id,
              quantity: newQty,
            },
          });
      await prisma.stockMovement.create({
        data: {
          id: ulid(),
          shopId: user.shopId,
          branchId,
          productId: id,
          type: parsed.data.delta >= 0 ? 'ADJUSTMENT' : 'ADJUSTMENT',
          quantity: Math.abs(Math.round(parsed.data.delta)),
          notes: parsed.data.reason ?? null,
          byUserId: user.sub,
        },
      });
      return reply.send({ stock });
    },
  );
}
