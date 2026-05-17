import type { Prisma } from '@prisma/client';
import { ulid } from 'ulid';

/**
 * Inputs that every "auto-log as Expense" call site needs.
 * Uses the route's existing `tx` (Prisma TransactionClient) so the
 * Expense row is created atomically with whatever other rows the route
 * is already writing.
 */
export interface AutoExpenseArgs {
  tx: Prisma.TransactionClient;
  shopId: string;
  branchId: string;
  byUserId: string;

  /// Toggle from the request body. When false, this returns null and
  /// the caller does not link anything.
  recordAsExpense: boolean;
  /// Cash actually moved out — must be > 0 to log.
  amount: number;
  paymentMode:
    | 'CASH'
    | 'UPI'
    | 'CARD'
    | 'BANK_TRANSFER'
    | 'CREDIT'
    | 'MIXED';

  /// "Refund" / "Salary" / "Purchase" / "Supplier" / etc. Free-form so
  /// the owner can sort/filter later.
  category: string;
  /// Free-text description that will land on the Expense row's note.
  /// Should reference the source (invoice no, intake no, ticket no…).
  note: string;
}

/**
 * Atomically creates an `Expense` row when `args.recordAsExpense` is true
 * and `args.amount > 0`. Returns the created expense's id (for the source
 * row's FK column) or null if no expense was created.
 *
 * Skips when:
 *   • flag is false (cashier said no in the popup)
 *   • amount ≤ 0 (no cash actually moved — credit / store-credit refunds)
 *   • paymentMode is "CREDIT" (we're owing, not paying out)
 */
export async function maybeCreateExpense(
  args: AutoExpenseArgs,
): Promise<string | null> {
  if (!args.recordAsExpense) return null;
  if (args.amount <= 0) return null;
  if (args.paymentMode === 'CREDIT') return null;

  const id = ulid();
  await args.tx.expense.create({
    data: {
      id,
      shopId: args.shopId,
      branchId: args.branchId,
      category: args.category,
      amount: args.amount,
      paymentMode: args.paymentMode as any,
      note: args.note,
      byUserId: args.byUserId,
    },
  });
  return id;
}
