-- AlterTables — add optional expense link columns
ALTER TABLE "SalesReturn"      ADD COLUMN "refundExpenseId" TEXT;
ALTER TABLE "UsedPhonePayment" ADD COLUMN "expenseId"       TEXT;
ALTER TABLE "SalaryPayment"    ADD COLUMN "expenseId"       TEXT;
ALTER TABLE "Purchase"         ADD COLUMN "advanceExpenseId" TEXT;
ALTER TABLE "SupplierPayment"  ADD COLUMN "expenseId"       TEXT;

-- Unique indexes (one Expense ↔ one source row at most)
CREATE UNIQUE INDEX "SalesReturn_refundExpenseId_key"      ON "SalesReturn"("refundExpenseId");
CREATE UNIQUE INDEX "UsedPhonePayment_expenseId_key"       ON "UsedPhonePayment"("expenseId");
CREATE UNIQUE INDEX "SalaryPayment_expenseId_key"          ON "SalaryPayment"("expenseId");
CREATE UNIQUE INDEX "Purchase_advanceExpenseId_key"        ON "Purchase"("advanceExpenseId");
CREATE UNIQUE INDEX "SupplierPayment_expenseId_key"        ON "SupplierPayment"("expenseId");

-- Foreign keys (set-null on delete so deleting an Expense doesn't cascade-kill records)
ALTER TABLE "SalesReturn"      ADD CONSTRAINT "SalesReturn_refundExpenseId_fkey"      FOREIGN KEY ("refundExpenseId")  REFERENCES "Expense"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "UsedPhonePayment" ADD CONSTRAINT "UsedPhonePayment_expenseId_fkey"       FOREIGN KEY ("expenseId")        REFERENCES "Expense"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "SalaryPayment"    ADD CONSTRAINT "SalaryPayment_expenseId_fkey"          FOREIGN KEY ("expenseId")        REFERENCES "Expense"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "Purchase"         ADD CONSTRAINT "Purchase_advanceExpenseId_fkey"        FOREIGN KEY ("advanceExpenseId") REFERENCES "Expense"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "SupplierPayment"  ADD CONSTRAINT "SupplierPayment_expenseId_fkey"        FOREIGN KEY ("expenseId")        REFERENCES "Expense"("id") ON DELETE SET NULL ON UPDATE CASCADE;
