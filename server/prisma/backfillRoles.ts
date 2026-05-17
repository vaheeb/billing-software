/**
 * One-shot backfill that:
 *   1. Tops up every existing Owner role with the latest ALL_PERMISSIONS
 *      so newly-shipped permission keys (return.*, usedphone.*, etc.) are
 *      automatically granted to existing shop owners.
 *   2. Creates a "Branch Manager" role on every existing shop that doesn't
 *      already have one. Pre-loaded with BRANCH_MANAGER_PERMISSIONS so the
 *      shop owner can assign it to a user running another branch.
 *
 * Idempotent — safe to run repeatedly. Run with:
 *   npx tsx prisma/backfillRoles.ts
 */
import { PrismaClient, ShopRoleType } from '@prisma/client';
import { ulid } from 'ulid';
import {
  OWNER_PERMISSIONS,
  BRANCH_MANAGER_PERMISSIONS,
} from '../src/lib/permissionCatalog.js';

const prisma = new PrismaClient();

async function main() {
  console.log('🔧 Backfilling roles…\n');

  // 1. Top up every Owner-typed role with the full permission set.
  const owners = await prisma.role.findMany({
    where: { type: ShopRoleType.OWNER },
    select: { id: true, shopId: true, name: true, permissions: true },
  });
  let toppedUp = 0;
  for (const r of owners) {
    const missing = OWNER_PERMISSIONS.filter(
      (p) => !r.permissions.includes(p),
    );
    if (missing.length > 0) {
      await prisma.role.update({
        where: { id: r.id },
        data: { permissions: { set: OWNER_PERMISSIONS } },
      });
      toppedUp++;
      console.log(
        `  + Owner role on shop ${r.shopId}: granted ${missing.length} missing perm${missing.length === 1 ? '' : 's'} (${missing.join(', ')})`,
      );
    }
  }
  console.log(`Owner roles updated: ${toppedUp}/${owners.length}\n`);

  // 2. Add Branch Manager to every shop that doesn't have one yet.
  const shops = await prisma.shop.findMany({ select: { id: true, name: true } });
  let added = 0;
  for (const shop of shops) {
    const existing = await prisma.role.findUnique({
      where: { shopId_name: { shopId: shop.id, name: 'Branch Manager' } },
    });
    if (existing) continue;
    await prisma.role.create({
      data: {
        id: ulid(),
        shopId: shop.id,
        name: 'Branch Manager',
        type: ShopRoleType.MANAGER,
        permissions: BRANCH_MANAGER_PERMISSIONS,
      },
    });
    added++;
    console.log(`  + Added Branch Manager role to "${shop.name}"`);
  }
  console.log(`Branch Manager roles added: ${added}/${shops.length}\n`);

  console.log('✅ Backfill complete.');
}

main()
  .catch((e) => {
    console.error(e);
    process.exitCode = 1;
  })
  .finally(() => prisma.$disconnect());
