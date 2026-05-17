-- CreateEnum
CREATE TYPE "PrintSize" AS ENUM ('THERMAL_58', 'THERMAL_80', 'A5', 'A4');

-- CreateEnum
CREATE TYPE "PrintTemplate" AS ENUM ('CLASSIC', 'MODERN_COMPACT', 'MINIMAL_MONO', 'PREMIUM_BRANDED', 'DETAILED_GST');

-- AlterTable
ALTER TABLE "Shop" ADD COLUMN     "printSize" "PrintSize" NOT NULL DEFAULT 'THERMAL_80',
ADD COLUMN     "printTemplate" "PrintTemplate" NOT NULL DEFAULT 'MODERN_COMPACT',
ADD COLUMN     "receiptFooter" TEXT;
