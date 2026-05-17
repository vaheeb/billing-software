-- CreateEnum
CREATE TYPE "UsedIntakeTerm" AS ENUM ('IMMEDIATE_FULL', 'PARTIAL', 'ON_RESALE');

-- CreateEnum
CREATE TYPE "UsedIntakeStatus" AS ENUM ('OPEN', 'SETTLED', 'CANCELLED');

-- AlterTable
ALTER TABLE "PhoneItem" ADD COLUMN "usedIntakeId" TEXT;

-- CreateTable
CREATE TABLE "UsedPhoneIntake" (
    "id" TEXT NOT NULL,
    "shopId" TEXT NOT NULL,
    "branchId" TEXT NOT NULL,
    "intakeNo" TEXT NOT NULL,
    "fyStart" INTEGER NOT NULL,
    "seqNumber" INTEGER NOT NULL,
    "customerId" TEXT,
    "sellerName" TEXT NOT NULL,
    "sellerPhone" TEXT NOT NULL,
    "brand" TEXT NOT NULL,
    "model" TEXT NOT NULL,
    "imei1" TEXT,
    "imei2" TEXT,
    "serialNo" TEXT,
    "color" TEXT,
    "storageGb" INTEGER,
    "ramGb" INTEGER,
    "condition" "PhoneCondition" NOT NULL DEFAULT 'USED',
    "notes" TEXT,
    "agreedPrice" DECIMAL(12,2) NOT NULL,
    "amountPaid" DECIMAL(12,2) NOT NULL DEFAULT 0,
    "term" "UsedIntakeTerm" NOT NULL DEFAULT 'IMMEDIATE_FULL',
    "status" "UsedIntakeStatus" NOT NULL DEFAULT 'OPEN',
    "createdById" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "UsedPhoneIntake_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "UsedPhonePayment" (
    "id" TEXT NOT NULL,
    "intakeId" TEXT NOT NULL,
    "amount" DECIMAL(12,2) NOT NULL,
    "mode" "PaymentMode" NOT NULL,
    "reference" TEXT,
    "notes" TEXT,
    "paidById" TEXT NOT NULL,
    "paidAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "UsedPhonePayment_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "PhoneItem_usedIntakeId_key" ON "PhoneItem"("usedIntakeId");

-- CreateIndex
CREATE UNIQUE INDEX "UsedPhoneIntake_branchId_fyStart_seqNumber_key" ON "UsedPhoneIntake"("branchId", "fyStart", "seqNumber");

-- CreateIndex
CREATE INDEX "UsedPhoneIntake_shopId_status_idx" ON "UsedPhoneIntake"("shopId", "status");

-- CreateIndex
CREATE INDEX "UsedPhoneIntake_shopId_createdAt_idx" ON "UsedPhoneIntake"("shopId", "createdAt");

-- CreateIndex
CREATE INDEX "UsedPhonePayment_intakeId_paidAt_idx" ON "UsedPhonePayment"("intakeId", "paidAt");

-- AddForeignKey
ALTER TABLE "PhoneItem" ADD CONSTRAINT "PhoneItem_usedIntakeId_fkey" FOREIGN KEY ("usedIntakeId") REFERENCES "UsedPhoneIntake"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "UsedPhoneIntake" ADD CONSTRAINT "UsedPhoneIntake_shopId_fkey" FOREIGN KEY ("shopId") REFERENCES "Shop"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "UsedPhoneIntake" ADD CONSTRAINT "UsedPhoneIntake_branchId_fkey" FOREIGN KEY ("branchId") REFERENCES "Branch"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "UsedPhoneIntake" ADD CONSTRAINT "UsedPhoneIntake_customerId_fkey" FOREIGN KEY ("customerId") REFERENCES "Customer"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "UsedPhoneIntake" ADD CONSTRAINT "UsedPhoneIntake_createdById_fkey" FOREIGN KEY ("createdById") REFERENCES "User"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "UsedPhonePayment" ADD CONSTRAINT "UsedPhonePayment_intakeId_fkey" FOREIGN KEY ("intakeId") REFERENCES "UsedPhoneIntake"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "UsedPhonePayment" ADD CONSTRAINT "UsedPhonePayment_paidById_fkey" FOREIGN KEY ("paidById") REFERENCES "User"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
