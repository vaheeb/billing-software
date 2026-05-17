-- Per-shop default + thermal printer Windows names. Both nullable so the
-- desktop client falls back to the OS print chooser when not set.
ALTER TABLE "Shop" ADD COLUMN "defaultPrinterName" TEXT;
ALTER TABLE "Shop" ADD COLUMN "thermalPrinterName" TEXT;
