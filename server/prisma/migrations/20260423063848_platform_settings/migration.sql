-- CreateTable
CREATE TABLE "PlatformSettings" (
    "id" TEXT NOT NULL DEFAULT 'singleton',
    "platformName" TEXT NOT NULL DEFAULT 'Vybix POS',
    "supportEmail" TEXT,
    "supportPhone" TEXT,
    "supportWebsite" TEXT,
    "trialDays" INTEGER NOT NULL DEFAULT 14,
    "termsUrl" TEXT,
    "privacyUrl" TEXT,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "updatedById" TEXT,

    CONSTRAINT "PlatformSettings_pkey" PRIMARY KEY ("id")
);
