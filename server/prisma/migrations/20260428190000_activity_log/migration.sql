-- ── Activity log: enums ───────────────────────────────────────────
CREATE TYPE "ActivityKind" AS ENUM (
  'INVOICE_CREATE',
  'INVOICE_VOID',
  'INVOICE_REPRINT',
  'EXCHANGE_CREATE',
  'RETURN_CREATE',
  'UNUSUAL_DISCOUNT',
  'STOCK_AUDIT_OPEN',
  'STOCK_AUDIT_CLOSE',
  'STOCK_MISMATCH',
  'STOCK_ADJUSTMENT',
  'EXPENSE_CREATE',
  'EXPENSE_DELETE',
  'INCOME_CREATE',
  'INCOME_DELETE',
  'PURCHASE_CREATE',
  'SUPPLIER_PAYMENT',
  'USED_PHONE_PAYMENT',
  'SALARY_PAYMENT',
  'STAFF_CREATE',
  'STAFF_DEACTIVATE',
  'ROLE_CHANGE',
  'PASSWORD_CHANGE',
  'LOGIN',
  'BRANCH_CREATE',
  'BRANCH_ENTER',
  'BRANCH_EXIT',
  'SETTINGS_CHANGE',
  'OTHER'
);

CREATE TYPE "ActivitySeverity" AS ENUM ('INFO', 'WARN', 'ALERT');

-- ── Activity log: table ───────────────────────────────────────────
CREATE TABLE "ActivityLog" (
  "id"          TEXT NOT NULL,
  "shopId"      TEXT NOT NULL,
  "branchId"    TEXT,
  "userId"      TEXT,
  "kind"        "ActivityKind" NOT NULL,
  "severity"    "ActivitySeverity" NOT NULL DEFAULT 'INFO',
  "entityType"  TEXT,
  "entityId"    TEXT,
  "summary"     TEXT NOT NULL,
  "detail"      JSONB,
  "createdAt"   TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "ActivityLog_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "ActivityLog_shopId_createdAt_idx"
  ON "ActivityLog"("shopId", "createdAt");
CREATE INDEX "ActivityLog_shopId_severity_createdAt_idx"
  ON "ActivityLog"("shopId", "severity", "createdAt");
CREATE INDEX "ActivityLog_userId_createdAt_idx"
  ON "ActivityLog"("userId", "createdAt");
CREATE INDEX "ActivityLog_shopId_kind_createdAt_idx"
  ON "ActivityLog"("shopId", "kind", "createdAt");

ALTER TABLE "ActivityLog"
  ADD CONSTRAINT "ActivityLog_shopId_fkey"
  FOREIGN KEY ("shopId") REFERENCES "Shop"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "ActivityLog"
  ADD CONSTRAINT "ActivityLog_branchId_fkey"
  FOREIGN KEY ("branchId") REFERENCES "Branch"("id")
  ON DELETE SET NULL ON UPDATE CASCADE;

ALTER TABLE "ActivityLog"
  ADD CONSTRAINT "ActivityLog_userId_fkey"
  FOREIGN KEY ("userId") REFERENCES "User"("id")
  ON DELETE SET NULL ON UPDATE CASCADE;

-- ── Shop discount thresholds ──────────────────────────────────────
ALTER TABLE "Shop"
  ADD COLUMN "unusualDiscountPct"     DECIMAL(6, 2) DEFAULT 15.0,
  ADD COLUMN "unusualDiscountAmount"  DECIMAL(12, 2) DEFAULT 500.0;

-- ── Invoice void provenance ───────────────────────────────────────
ALTER TABLE "Invoice"
  ADD COLUMN "voidedAt"   TIMESTAMP(3),
  ADD COLUMN "voidedById" TEXT,
  ADD COLUMN "voidReason" TEXT;

ALTER TABLE "Invoice"
  ADD CONSTRAINT "Invoice_voidedById_fkey"
  FOREIGN KEY ("voidedById") REFERENCES "User"("id")
  ON DELETE SET NULL ON UPDATE CASCADE;
