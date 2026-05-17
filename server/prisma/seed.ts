import { PrismaClient, PlatformRole, ShopRoleType, ProductCategory, PhoneItemStatus, PhoneCondition, ShopType } from '@prisma/client';
import bcrypt from 'bcryptjs';
import { ulid } from 'ulid';
import {
  OWNER_PERMISSIONS as ALL_PERMISSIONS,
  BRANCH_MANAGER_PERMISSIONS,
  CASHIER_PERMISSIONS,
} from '../src/lib/permissionCatalog.js';

const prisma = new PrismaClient();

const hash = (pw: string) => bcrypt.hashSync(pw, 10);

async function main() {
  console.log('🌱 Seeding database…\n');

  // ── Platform users ─────────────────────────────────────────────
  const existingAdmin = await prisma.platformUser.findUnique({
    where: { email: 'superadmin@vybix.ai' },
  });
  const superAdminId = existingAdmin?.id ?? ulid();
  await prisma.platformUser.upsert({
    where: { email: 'superadmin@vybix.ai' },
    update: {},
    create: {
      id: superAdminId,
      email: 'superadmin@vybix.ai',
      phone: '9999999999',
      name: 'Vybix Super Admin',
      passwordHash: hash('admin123'),
      role: PlatformRole.SUPER_ADMIN,
    },
  });
  console.log('✅ Super Admin — phone: 9999999999, password: admin123');

  // ── Demo Shop ──────────────────────────────────────────────────
  // Find an existing demo shop (by the well-known owner phone) to avoid duplicates.
  const existingDemoOwner = await prisma.user.findFirst({
    where: { phone: '8888888888' },
  });
  const shopId = existingDemoOwner?.shopId ?? ulid();
  await prisma.shop.upsert({
    where: { id: shopId },
    update: {},
    create: {
      id: shopId,
      name: 'Demo Mobile World',
      shopType: ShopType.BOTH,
      gstin: '32ABCDE1234F1Z5',
      ownerName: 'Demo Owner',
      ownerPhone: '8888888888',
      ownerEmail: 'owner@demomobile.test',
      addressLine: 'MG Road',
      city: 'Kochi',
      state: 'Kerala',
      pincode: '682016',
      onboardedById: superAdminId,
    },
  });

  // ── Main Branch ────────────────────────────────────────────────
  const existingBranch = await prisma.branch.findFirst({
    where: { shopId, code: 'KCH01' },
  });
  const branchId = existingBranch?.id ?? ulid();
  await prisma.branch.upsert({
    where: { shopId_code: { shopId, code: 'KCH01' } },
    update: {},
    create: {
      id: branchId,
      shopId,
      name: 'Kochi Main',
      code: 'KCH01',
      address: 'MG Road, Kochi',
      phone: '04844001234',
      isMain: true,
    },
  });

  // ── Roles ──────────────────────────────────────────────────────
  // Upsert so re-seeding refreshes permission lists on demo shop's roles.
  await prisma.role.upsert({
    where: { shopId_name: { shopId, name: 'Owner' } },
    update: { permissions: ALL_PERMISSIONS },
    create: {
      id: ulid(),
      shopId,
      name: 'Owner',
      type: ShopRoleType.OWNER,
      permissions: ALL_PERMISSIONS,
    },
  });
  const ownerRoleId = (await prisma.role.findUnique({
    where: { shopId_name: { shopId, name: 'Owner' } },
  }))!.id;

  await prisma.role.upsert({
    where: { shopId_name: { shopId, name: 'Branch Manager' } },
    update: { permissions: BRANCH_MANAGER_PERMISSIONS },
    create: {
      id: ulid(),
      shopId,
      name: 'Branch Manager',
      type: ShopRoleType.MANAGER,
      permissions: BRANCH_MANAGER_PERMISSIONS,
    },
  });

  await prisma.role.upsert({
    where: { shopId_name: { shopId, name: 'Cashier' } },
    update: { permissions: CASHIER_PERMISSIONS },
    create: {
      id: ulid(),
      shopId,
      name: 'Cashier',
      type: ShopRoleType.CASHIER,
      permissions: CASHIER_PERMISSIONS,
    },
  });
  const cashierRoleId = (await prisma.role.findUnique({
    where: { shopId_name: { shopId, name: 'Cashier' } },
  }))!.id;

  // ── Shop users ─────────────────────────────────────────────────
  await prisma.user.upsert({
    where: { shopId_phone: { shopId, phone: '8888888888' } },
    update: {},
    create: {
      id: ulid(),
      shopId,
      primaryBranchId: branchId,
      roleId: ownerRoleId,
      name: 'Demo Owner',
      phone: '8888888888',
      email: 'owner@demomobile.test',
      passwordHash: hash('owner123'),
    },
  });
  console.log('✅ Shop Owner  — phone: 8888888888, password: owner123');

  await prisma.user.upsert({
    where: { shopId_phone: { shopId, phone: '7777777777' } },
    update: {},
    create: {
      id: ulid(),
      shopId,
      primaryBranchId: branchId,
      roleId: cashierRoleId,
      name: 'Demo Cashier',
      phone: '7777777777',
      email: null,
      passwordHash: hash('cashier123'),
    },
  });
  console.log('✅ Cashier     — phone: 7777777777, password: cashier123');

  // ── Sample products ────────────────────────────────────────────
  const products = [
    {
      sku: 'IPH15-128',
      name: 'iPhone 15 128GB',
      brand: 'Apple',
      model: 'iPhone 15',
      category: ProductCategory.PHONE,
      hsnCode: '85171300',
      taxRatePct: 18,
      unitPrice: 82000,
      wholesalePrice: 77000,
      costPrice: 74000,
      isSerialized: true,
      barcode: '8901234500011',
    },
    {
      sku: 'SAMS24-256',
      name: 'Samsung Galaxy S24 256GB',
      brand: 'Samsung',
      model: 'Galaxy S24',
      category: ProductCategory.PHONE,
      hsnCode: '85171300',
      taxRatePct: 18,
      unitPrice: 79999,
      wholesalePrice: 74500,
      costPrice: 71000,
      isSerialized: true,
      barcode: '8901234500028',
    },
    {
      sku: 'RMN13-128',
      name: 'Redmi Note 13 128GB',
      brand: 'Xiaomi',
      model: 'Redmi Note 13',
      category: ProductCategory.PHONE,
      hsnCode: '85171300',
      taxRatePct: 18,
      unitPrice: 18500,
      wholesalePrice: 17000,
      costPrice: 16000,
      isSerialized: true,
      barcode: '8901234500035',
    },
    {
      sku: 'CHG-25W',
      name: '25W Type-C Fast Charger',
      brand: 'Generic',
      category: ProductCategory.ACCESSORY,
      hsnCode: '85044090',
      taxRatePct: 18,
      unitPrice: 599,
      wholesalePrice: 450,
      costPrice: 320,
      isSerialized: false,
      barcode: '8901234500042',
    },
    {
      sku: 'EAR-BT',
      name: 'Realme Buds Wireless',
      brand: 'Realme',
      category: ProductCategory.ACCESSORY,
      hsnCode: '85183000',
      taxRatePct: 18,
      unitPrice: 1899,
      wholesalePrice: 1400,
      costPrice: 1100,
      isSerialized: false,
      barcode: '8901234500059',
    },
  ];

  for (const p of products) {
    await prisma.product.upsert({
      where: { shopId_sku: { shopId, sku: p.sku } },
      update: {
        wholesalePrice: p.wholesalePrice,
        unitPrice: p.unitPrice,
        costPrice: p.costPrice,
      },
      create: { id: ulid(), shopId, ...p },
    });
  }

  // Sample phones (IMEI-tagged) in stock
  const iphone = await prisma.product.findUnique({
    where: { shopId_sku: { shopId, sku: 'IPH15-128' } },
  });
  if (iphone) {
    const imeis = ['355664128972554', '355664128972555'];
    for (const imei of imeis) {
      const exists = await prisma.phoneItem.findUnique({
        where: { shopId_imei1: { shopId, imei1: imei } },
      });
      if (!exists) {
        await prisma.phoneItem.create({
          data: {
            id: ulid(),
            shopId,
            branchId,
            productId: iphone.id,
            imei1: imei,
            color: 'Blue',
            storageGb: 128,
            condition: PhoneCondition.NEW,
            status: PhoneItemStatus.IN_STOCK,
            purchasePrice: 74000,
          },
        });
      }
    }
  }

  // Sample non-serialized stock
  const charger = await prisma.product.findUnique({
    where: { shopId_sku: { shopId, sku: 'CHG-25W' } },
  });
  if (charger) {
    await prisma.branchStock.upsert({
      where: {
        branchId_productId: { branchId, productId: charger.id },
      },
      update: { quantity: 50 },
      create: {
        id: ulid(),
        branchId,
        productId: charger.id,
        quantity: 50,
        reorderAt: 10,
      },
    });
  }

  console.log('\n✅ Seeded: 1 shop, 1 branch, 2 roles, 2 users, 5 products, 2 iPhone units in stock, 50 chargers.\n');
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
