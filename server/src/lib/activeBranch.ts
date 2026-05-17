import type { FastifyRequest } from 'fastify';
import { prisma } from '../prisma.js';

/**
 * Loads the current shop user from the DB and resolves the *effective*
 * `primaryBranchId`.
 *
 * Owners / Managers can switch into any branch of their shop by sending the
 * header `X-Active-Branch: <branchId>`. When that header is present and
 * valid, this helper returns the user with `primaryBranchId` overridden so
 * downstream code that already keys off `me.primaryBranchId` automatically
 * scopes new records (purchases, invoices, expenses…) to that branch.
 *
 * Non-owners can never override their assigned branch — the header is
 * silently ignored.
 */
export async function loadMe(req: FastifyRequest) {
  const p = req.user;
  if (!p || p.kind !== 'shop') return null;

  const me = await prisma.user.findUnique({
    where: { id: p.sub },
    include: { role: { select: { type: true } } },
  });
  if (!me) return null;

  const headerBranchId = req.headers['x-active-branch'];
  const requested =
    typeof headerBranchId === 'string' && headerBranchId.length > 0
      ? headerBranchId
      : null;

  // Only OWNER / MANAGER may switch active branch context.
  if (
    requested &&
    (me.role.type === 'OWNER' || me.role.type === 'MANAGER')
  ) {
    const ok = await prisma.branch.findFirst({
      where: { id: requested, shopId: p.shopId, active: true },
      select: { id: true },
    });
    if (ok) {
      return { ...me, primaryBranchId: ok.id, _activeBranchOverride: true };
    }
  }
  return { ...me, _activeBranchOverride: false };
}
