-- CreateEnum
CREATE TYPE "StockAuditItemStatus" AS ENUM ('PENDING', 'PRESENT', 'MISSING', 'DAMAGED', 'EXTRA');

-- CreateTable
CREATE TABLE "StockAudit" (
    "id" TEXT NOT NULL,
    "shopId" TEXT NOT NULL,
    "branchId" TEXT NOT NULL,
    "date" DATE NOT NULL,
    "startedById" TEXT NOT NULL,
    "startedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "completedAt" TIMESTAMP(3),
    "notes" TEXT,

    CONSTRAINT "StockAudit_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "StockAuditItem" (
    "id" TEXT NOT NULL,
    "auditId" TEXT NOT NULL,
    "phoneItemId" TEXT NOT NULL,
    "status" "StockAuditItemStatus" NOT NULL DEFAULT 'PENDING',
    "markedAt" TIMESTAMP(3),
    "markedById" TEXT,
    "notes" TEXT,

    CONSTRAINT "StockAuditItem_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "StockAudit_shopId_date_idx" ON "StockAudit"("shopId", "date");

-- CreateIndex
CREATE UNIQUE INDEX "StockAudit_branchId_date_key" ON "StockAudit"("branchId", "date");

-- CreateIndex
CREATE UNIQUE INDEX "StockAuditItem_auditId_phoneItemId_key" ON "StockAuditItem"("auditId", "phoneItemId");

-- AddForeignKey
ALTER TABLE "StockAudit" ADD CONSTRAINT "StockAudit_shopId_fkey" FOREIGN KEY ("shopId") REFERENCES "Shop"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "StockAudit" ADD CONSTRAINT "StockAudit_branchId_fkey" FOREIGN KEY ("branchId") REFERENCES "Branch"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "StockAudit" ADD CONSTRAINT "StockAudit_startedById_fkey" FOREIGN KEY ("startedById") REFERENCES "User"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "StockAuditItem" ADD CONSTRAINT "StockAuditItem_auditId_fkey" FOREIGN KEY ("auditId") REFERENCES "StockAudit"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "StockAuditItem" ADD CONSTRAINT "StockAuditItem_phoneItemId_fkey" FOREIGN KEY ("phoneItemId") REFERENCES "PhoneItem"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "StockAuditItem" ADD CONSTRAINT "StockAuditItem_markedById_fkey" FOREIGN KEY ("markedById") REFERENCES "User"("id") ON DELETE SET NULL ON UPDATE CASCADE;
