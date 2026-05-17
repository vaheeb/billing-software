-- CreateEnum
CREATE TYPE "ShopType" AS ENUM ('MOBILE', 'COMPUTER', 'BOTH');

-- AlterTable
ALTER TABLE "Shop" ADD COLUMN     "shopType" "ShopType" NOT NULL DEFAULT 'BOTH';
