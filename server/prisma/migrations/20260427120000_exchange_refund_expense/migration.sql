-- AlterTable
ALTER TABLE "Exchange" ADD COLUMN "refundExpenseId" TEXT;

-- CreateIndex
CREATE UNIQUE INDEX "Exchange_refundExpenseId_key" ON "Exchange"("refundExpenseId");

-- AddForeignKey
ALTER TABLE "Exchange" ADD CONSTRAINT "Exchange_refundExpenseId_fkey" FOREIGN KEY ("refundExpenseId") REFERENCES "Expense"("id") ON DELETE SET NULL ON UPDATE CASCADE;
