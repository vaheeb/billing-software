-- ── Enums ────────────────────────────────────────────────────────
CREATE TYPE "ShopPlan" AS ENUM ('GROWTH', 'BUSINESS', 'ENTERPRISE');
CREATE TYPE "WhatsAppAddon" AS ENUM ('NONE', 'BASIC', 'PRO', 'ADVANCED');
CREATE TYPE "BillingCycle" AS ENUM ('MONTHLY', 'ANNUAL');
CREATE TYPE "ShopOfferKind" AS ENUM ('PERCENT_OFF', 'FLAT_OFF', 'FIXED_PRICE');
CREATE TYPE "BillingPaymentStatus" AS ENUM (
  'CREATED', 'AUTHORISED', 'CAPTURED', 'FAILED', 'REFUNDED'
);

-- ── Shop additions ───────────────────────────────────────────────
ALTER TABLE "Shop"
  ADD COLUMN "plan"           "ShopPlan"      NOT NULL DEFAULT 'GROWTH',
  ADD COLUMN "whatsappAddon"  "WhatsAppAddon" NOT NULL DEFAULT 'NONE',
  ADD COLUMN "billingCycle"   "BillingCycle"  NOT NULL DEFAULT 'MONTHLY',
  ADD COLUMN "planRenewsAt"   TIMESTAMP(3),
  ADD COLUMN "planCredits"    DECIMAL(12, 2)  NOT NULL DEFAULT 0;

-- ── Razorpay singleton ───────────────────────────────────────────
CREATE TABLE "RazorpayConfig" (
  "id"            TEXT NOT NULL DEFAULT 'singleton',
  "enabled"       BOOLEAN NOT NULL DEFAULT false,
  "mode"          TEXT NOT NULL DEFAULT 'TEST',
  "testKeyId"     TEXT,
  "testKeySecret" TEXT,
  "liveKeyId"     TEXT,
  "liveKeySecret" TEXT,
  "webhookSecret" TEXT,
  "callbackUrl"   TEXT,
  "updatedAt"     TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedById"   TEXT,
  CONSTRAINT "RazorpayConfig_pkey" PRIMARY KEY ("id")
);
INSERT INTO "RazorpayConfig" ("id") VALUES ('singleton');

-- ── ShopOffer (per-shop pricing override) ────────────────────────
CREATE TABLE "ShopOffer" (
  "id"                TEXT NOT NULL,
  "shopId"            TEXT NOT NULL,
  "kind"              "ShopOfferKind" NOT NULL,
  "value"             DECIMAL(12, 2) NOT NULL,
  "appliesToPlan"     BOOLEAN NOT NULL DEFAULT true,
  "appliesToWhatsApp" BOOLEAN NOT NULL DEFAULT false,
  "expiresAt"         TIMESTAMP(3),
  "note"              TEXT,
  "createdById"       TEXT NOT NULL,
  "createdAt"         TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt"         TIMESTAMP(3) NOT NULL,

  CONSTRAINT "ShopOffer_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "ShopOffer_shopId_key" UNIQUE ("shopId")
);
ALTER TABLE "ShopOffer"
  ADD CONSTRAINT "ShopOffer_shopId_fkey"
  FOREIGN KEY ("shopId") REFERENCES "Shop"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

-- ── BillingPayment ──────────────────────────────────────────────
CREATE TABLE "BillingPayment" (
  "id"                  TEXT NOT NULL,
  "shopId"              TEXT NOT NULL,
  "razorpayOrderId"     TEXT NOT NULL,
  "razorpayPaymentId"   TEXT,
  "status"              "BillingPaymentStatus" NOT NULL DEFAULT 'CREATED',
  "targetPlan"          "ShopPlan" NOT NULL,
  "targetCycle"         "BillingCycle" NOT NULL,
  "amount"              DECIMAL(12, 2) NOT NULL,
  "breakdown"           JSONB,
  "paidAt"              TIMESTAMP(3),
  "refundedAt"          TIMESTAMP(3),
  "refundAmount"        DECIMAL(12, 2),
  "refundReason"        TEXT,
  "errorMessage"        TEXT,
  "createdAt"           TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt"           TIMESTAMP(3) NOT NULL,

  CONSTRAINT "BillingPayment_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "BillingPayment_razorpayOrderId_key" UNIQUE ("razorpayOrderId"),
  CONSTRAINT "BillingPayment_razorpayPaymentId_key" UNIQUE ("razorpayPaymentId")
);

ALTER TABLE "BillingPayment"
  ADD CONSTRAINT "BillingPayment_shopId_fkey"
  FOREIGN KEY ("shopId") REFERENCES "Shop"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

CREATE INDEX "BillingPayment_shopId_createdAt_idx"
  ON "BillingPayment"("shopId", "createdAt");
