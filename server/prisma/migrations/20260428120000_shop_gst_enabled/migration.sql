-- Per-shop GST master switch. Defaults to true so existing shops keep
-- their current GST-on behaviour; owners can opt out from Settings.
ALTER TABLE "Shop" ADD COLUMN "gstEnabled" BOOLEAN NOT NULL DEFAULT true;
