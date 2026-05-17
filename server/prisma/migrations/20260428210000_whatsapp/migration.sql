-- ── Enums ─────────────────────────────────────────────────────────
CREATE TYPE "WhatsAppMode" AS ENUM ('SHARED', 'DEDICATED');

CREATE TYPE "WhatsAppMessageStatus" AS ENUM (
  'QUEUED', 'SENT', 'DELIVERED', 'READ', 'FAILED'
);

-- ── Platform-wide WABA singleton ─────────────────────────────────
CREATE TABLE "WhatsAppPlatformConfig" (
  "id"                  TEXT NOT NULL DEFAULT 'singleton',
  "enabled"             BOOLEAN NOT NULL DEFAULT false,
  "phoneNumberId"       TEXT,
  "businessAccountId"   TEXT,
  "accessToken"         TEXT,
  "webhookVerifyToken"  TEXT,
  "rateLimitPerSecond"  INTEGER NOT NULL DEFAULT 20,
  "updatedAt"           TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedById"         TEXT,
  CONSTRAINT "WhatsAppPlatformConfig_pkey" PRIMARY KEY ("id")
);

-- Seed the singleton row
INSERT INTO "WhatsAppPlatformConfig" ("id") VALUES ('singleton');

-- ── Per-shop config ──────────────────────────────────────────────
CREATE TABLE "WhatsAppShopConfig" (
  "id"                    TEXT NOT NULL,
  "shopId"                TEXT NOT NULL,
  "mode"                  "WhatsAppMode" NOT NULL DEFAULT 'SHARED',
  "enabled"               BOOLEAN NOT NULL DEFAULT true,
  "phoneNumberId"         TEXT,
  "businessAccountId"     TEXT,
  "accessToken"           TEXT,
  "notifyInvoice"         BOOLEAN NOT NULL DEFAULT true,
  "notifyPayment"         BOOLEAN NOT NULL DEFAULT true,
  "notifyReturn"          BOOLEAN NOT NULL DEFAULT true,
  "notifyServiceStatus"   BOOLEAN NOT NULL DEFAULT true,
  "notifyOwnerAlerts"     BOOLEAN NOT NULL DEFAULT true,
  "notifyDailyDigest"     BOOLEAN NOT NULL DEFAULT false,
  "notifyMarketing"       BOOLEAN NOT NULL DEFAULT false,
  "ownerPhoneOverride"    TEXT,
  "createdAt"             TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt"             TIMESTAMP(3) NOT NULL,

  CONSTRAINT "WhatsAppShopConfig_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "WhatsAppShopConfig_shopId_key" UNIQUE ("shopId")
);

ALTER TABLE "WhatsAppShopConfig"
  ADD CONSTRAINT "WhatsAppShopConfig_shopId_fkey"
  FOREIGN KEY ("shopId") REFERENCES "Shop"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

-- ── Outbound message log ─────────────────────────────────────────
CREATE TABLE "WhatsAppMessage" (
  "id"            TEXT NOT NULL,
  "shopId"        TEXT NOT NULL,
  "shopConfigId"  TEXT NOT NULL,
  "recipient"     TEXT NOT NULL,
  "recipientName" TEXT,
  "templateName"  TEXT,
  "category"      TEXT NOT NULL DEFAULT 'OTHER',
  "bodyPreview"   TEXT NOT NULL,
  "status"        "WhatsAppMessageStatus" NOT NULL DEFAULT 'QUEUED',
  "wamid"         TEXT,
  "errorCode"     TEXT,
  "errorMessage"  TEXT,
  "attempts"      INTEGER NOT NULL DEFAULT 0,
  "createdAt"     TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "sentAt"        TIMESTAMP(3),
  "deliveredAt"   TIMESTAMP(3),
  "readAt"        TIMESTAMP(3),
  "failedAt"      TIMESTAMP(3),
  "entityType"    TEXT,
  "entityId"      TEXT,

  CONSTRAINT "WhatsAppMessage_pkey" PRIMARY KEY ("id")
);

ALTER TABLE "WhatsAppMessage"
  ADD CONSTRAINT "WhatsAppMessage_shopId_fkey"
  FOREIGN KEY ("shopId") REFERENCES "Shop"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "WhatsAppMessage"
  ADD CONSTRAINT "WhatsAppMessage_shopConfigId_fkey"
  FOREIGN KEY ("shopConfigId") REFERENCES "WhatsAppShopConfig"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

CREATE INDEX "WhatsAppMessage_shopId_createdAt_idx"
  ON "WhatsAppMessage"("shopId", "createdAt");
CREATE INDEX "WhatsAppMessage_shopId_status_createdAt_idx"
  ON "WhatsAppMessage"("shopId", "status", "createdAt");
CREATE INDEX "WhatsAppMessage_wamid_idx" ON "WhatsAppMessage"("wamid");

-- ── Template registry ────────────────────────────────────────────
CREATE TABLE "WhatsAppTemplate" (
  "id"          TEXT NOT NULL,
  "name"        TEXT NOT NULL,
  "language"    TEXT NOT NULL DEFAULT 'en',
  "category"    TEXT NOT NULL DEFAULT 'UTILITY',
  "body"        TEXT NOT NULL,
  "variables"   TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  "metaStatus"  TEXT NOT NULL DEFAULT 'APPROVED',
  "enabled"     BOOLEAN NOT NULL DEFAULT true,
  "isSystem"    BOOLEAN NOT NULL DEFAULT false,
  "createdAt"   TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt"   TIMESTAMP(3) NOT NULL,

  CONSTRAINT "WhatsAppTemplate_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "WhatsAppTemplate_name_key" UNIQUE ("name")
);

-- ── Seed default templates ───────────────────────────────────────
INSERT INTO "WhatsAppTemplate"
  ("id", "name", "language", "category", "body", "variables", "isSystem", "updatedAt")
VALUES
  ('whatsapp_tpl_invoice_ready', 'invoice_ready', 'en', 'UTILITY',
   'Hi {{1}}, your invoice {{2}} from {{3}} for ₹{{4}} is ready. Thank you for your purchase!',
   ARRAY['customer_name', 'invoice_no', 'shop_name', 'amount'],
   true, CURRENT_TIMESTAMP),
  ('whatsapp_tpl_payment_received', 'payment_received', 'en', 'UTILITY',
   'Hi {{1}}, we have received your payment of ₹{{2}} towards invoice {{3}}. Thank you!',
   ARRAY['customer_name', 'amount', 'invoice_no'],
   true, CURRENT_TIMESTAMP),
  ('whatsapp_tpl_service_status', 'service_status', 'en', 'UTILITY',
   'Hi {{1}}, your repair job {{2}} is now {{3}}. We will keep you posted.',
   ARRAY['customer_name', 'service_no', 'status'],
   true, CURRENT_TIMESTAMP),
  ('whatsapp_tpl_owner_alert', 'owner_alert', 'en', 'UTILITY',
   'Vybix alert: {{1}}. Branch: {{2}}. Time: {{3}}.',
   ARRAY['summary', 'branch', 'time'],
   true, CURRENT_TIMESTAMP),
  ('whatsapp_tpl_payment_reminder', 'payment_reminder', 'en', 'UTILITY',
   'Hi {{1}}, a friendly reminder — invoice {{2}} of ₹{{3}} is still pending. Please pay at your earliest. — {{4}}',
   ARRAY['customer_name', 'invoice_no', 'amount', 'shop_name'],
   true, CURRENT_TIMESTAMP);
