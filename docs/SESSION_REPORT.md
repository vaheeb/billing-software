# Vybix Smart Invoice — Build Report

> A full inventory of what shipped this session. Roughly grouped by
> impact area. Every item is wired end-to-end (server + mobile + docs
> where applicable) and validated with `tsc --noEmit` + `flutter
> analyze`. The API is live on `:4000`; mobile builds clean.

---

## 1. Bug fixes

### 1.1 New Bill screen hang
**Symptom:** Customers reported the New Bill screen freezing as soon as
a product was added to the cart; Save & Print never opened the preview.

**Root cause:** `_CartLineRow` used `Row(crossAxisAlignment:
CrossAxisAlignment.stretch)` with a fixed-width colored bar that needed
to stretch vertically. Without an `IntrinsicHeight` ancestor, Flutter
collapsed the row to **0 height** in some layouts so the entire cart
line painted invisibly. The card header showed but everything below it
was empty space.

**Fix:** Wrapped the row in `IntrinsicHeight` and bumped the line
background alpha from 0.045 → 0.10 + border 0.22 → 0.35 so it's clearly
visible in dark mode.

**File:** `mobile/lib/features/billing/new_bill_screen.dart`

### 1.2 Stock attendance daily reset
**Symptom:** Daily attendance didn't reset reliably.

**Root cause:** Server's `todayDate()` rounded to UTC midnight. For
Kerala that meant the day rolled over at 5:30 AM IST instead of
midnight. A check-in at 1 AM IST would land on the *previous* calendar
day's row.

**Fix:** Two-sided defence — server `todayDate(clientDate?)` accepts a
`YYYY-MM-DD` from the client and falls back to **IST-shifted** Y/M/D.
Mobile sends the device-local date on every attendance call. Cross-
midnight shifts handled: check-out falls back to the most recent open
shift if there's no record on "today".

**Files:** `server/src/routes/attendance.ts`,
`mobile/lib/features/attendance/attendance_api.dart`,
`mobile/lib/features/attendance/attendance_screen.dart`

### 1.3 API not-running recovery
Killed and restarted the dev server with the right migration sequence.
Documented the recovery commands.

---

## 2. Architecture — multi-tenant foundations

### 2.1 Branch login system
- New: per-branch login provisioning during branch creation
  (`POST /branches { …, admin: { name, phone, password, email } }`).
- New: `X-Active-Branch` HTTP header — owners can "enter" a branch and
  every subsequent request scopes to that branch.
- New: `lib/activeBranch.ts` server helper (`loadMe(req)`) that
  validates the header for OWNER/MANAGER and overrides
  `me.primaryBranchId`.
- Refactored 12 routes (invoices, expenses, incomes, products,
  services, suppliers, exchanges, used-phone intakes, stock audits) to
  use the helper.
- Mobile: `activeBranchProvider` Riverpod state, persisted to
  `SharedPreferences`, Dio interceptor stamps the header.
- UI: tap a branch card → "Branch session active" gradient banner with
  Exit button on the Branches screen.
- Branch creation form gained a "Create a login for this branch" toggle
  with name / phone / password / email fields.

**Files:** `server/src/lib/activeBranch.ts`,
`server/src/routes/branches.ts`, `mobile/lib/app/active_branch.dart`,
`mobile/lib/features/branches/branches_screen.dart`,
`mobile/lib/api/api_client.dart`.

---

## 3. Owner protection — alerts, audit, automation

### 3.1 Activity log + 4 owner-protection signals
New `ActivityLog` model + `ActivityKind` (28 values) + `ActivitySeverity`
(INFO/WARN/ALERT) with 4 indexes for fast filtering.

- **Unusual discount alerts** — every invoice creation evaluates
  `discount > shop.unusualDiscountPct%` OR `> shop.unusualDiscountAmount`
  (default 15% or ₹500). Owner-tunable in Settings → GST →
  "Unusual discount alerts".
- **Invoice deletion (void) tracking** — new `POST /invoices/:id/void`
  with mandatory reason. Atomic: flips status to CANCELLED, restores
  stock, marks phone units IN_STOCK, writes `INVOICE_VOID` ALERT row.
  Schema additions: `Invoice.voidedAt`, `voidedById`, `voidReason`.
- **Stock mismatch alerts** — on stock-audit close, MISSING + DAMAGED
  units fire ALERT entries; EXTRA units fire WARN. Detail JSON carries
  audit ID + item IDs.
- **Activity logs per staff** — `GET /activity` with filters (user,
  severity, kind, date range, branch). New mobile screen at **Team →
  Activity Logs** with severity pill bar, staff dropdown, date-range
  picker, color-coded entry tiles.

**Files:** `server/src/lib/activityLogger.ts`,
`server/src/routes/activity.ts`,
`mobile/lib/features/activity/activity_api.dart`,
`mobile/lib/features/activity/activity_screen.dart`,
plus migrations `20260428190000_activity_log` &
`20260428120000_shop_gst_enabled`.

---

## 4. Reports & insights — 5 new analytics

### 4.1 Top profit products 💰
`GET /reports/top-profit-products` joins InvoiceLine × Product.costPrice
to compute `profit = revenue − units × cost` and `marginPct`. Reports
card lists each product with units / revenue / cost / profit / margin %.

### 4.2 Dead stock alert 📦
`GET /reports/dead-stock?days=30` — three-CTE query: last_sales,
accessory_stock, phone_stock — finds active products with stock > 0
and last sale older than the chosen window (30/60/90d). Card shows
total locked-up cash + per-product idle days + inventory value.

### 4.3 High return products 🔁
`GET /reports/high-return-products` — joins SalesReturnItem × Invoice
sales for the period to surface return rate %. Card highlights units
returned, return events, refund amount, % of sales returned.

### 4.4 Most valuable customers 👑
`GET /reports/top-customers` — top 10 by net revenue with bills count
+ outstanding balance + last bill date.

### 4.5 Daily profit summary 📈 + Home banner
- `GET /reports/daily-profit?date=YYYY-MM-DD` — IST-aware single-day
  P&L (sales, COGS, refunds, expenses, gross + net profit).
- New `_DailyProfitBanner` on the Home dashboard auto-shows
  yesterday's net profit. Gradient flips green/cyan for net positive,
  red/amber for net loss. Once-per-day dismiss via SharedPreferences.

**Files:** `server/src/routes/reports.ts`,
`mobile/lib/features/reports/reports_api.dart`,
`mobile/lib/features/reports/reports_screen.dart`,
`mobile/lib/features/home/home_screen.dart`.

---

## 5. POS / billing improvements

### 5.1 Share + Save PDF on bill saved
- New `mobile/lib/features/billing/bill_actions.dart` helper.
- Success dialog after `Save` now has 4 quick-action icons:
  - **📄 Save PDF** — system save dialog → writes PDF.
  - **💬 WhatsApp** — saves PDF to %TEMP% + opens `wa.me/<phone>` with
    pre-filled message.
  - **🔗 Share** — native Windows share charm / Android share sheet
    via `Printing.sharePdf()`.
  - **🖨 Print** — opens existing Print Preview.
- Same buttons appear on the Print Preview screen for symmetry.
- Added `url_launcher` dependency.

### 5.2 GST master switch
- New `Shop.gstEnabled` (default true) + migration.
- New Settings → GST card with explanatory ON/OFF state.
- Server forces `taxRatePct = 0` on all invoice lines when off.
- Mobile zeroes `totalTax` + hides CGST/SGST + adjusts cart line totals.

### 5.3 Default desktop printer + thermal printer
- New `Shop.defaultPrinterName` and `Shop.thermalPrinterName`.
- Settings → Receipts & print → **Printers** card lists installed
  Windows printers via `Printing.listPrinters()`.
- Searchable printer picker dialog (typeahead, Windows-default chip,
  empty-state with "Open Windows printer settings" button).
- Test print button per printer fires a tiny branded test page using
  `Printing.directPrintPdf()`.
- Print routing logic everywhere (Save & Print, success dialog, Print
  Preview) now picks: **thermal** for THERMAL_58/80 sizes, else
  **default**, else falls back to OS chooser.

### 5.4 Barcode session
- Added `barcode` package.
- After **Add product → Save**, a two-step dialog flow:
  1. **Save a barcode?** — auto-fills SKU, live preview rendered with
     `CustomPainter` (auto-picks EAN-13 / UPC-A / CODE-128 by length /
     digits), saves via PATCH.
  2. **Print barcode now?** — pick label size (30×20, 40×25, 50×30,
     60×40 mm), copies stepper + ×5/×10/×25 quick-picks, sends to the
     saved thermal printer with `Printing.directPrintPdf()`.
- New `barcode_label.dart` PDF builder; layout adapts per size (drops
  shop / brand / warranty on smaller stickers).

**Files:** `mobile/lib/features/stock/barcode_flow.dart`,
`mobile/lib/features/stock/barcode_label.dart`,
`mobile/lib/features/stock/product_form_dialog.dart`,
`mobile/lib/features/stock/stock_screen.dart`.

---

## 6. Settings — proper desktop layout

Replaced the old single-scroll Settings page with a **modern sidebar +
content shell**:

- 248-px sidebar (wide ≥920px) or horizontal pill rail (narrow).
- 6 grouped sections: Account · Shop · Receipts · Messaging · Billing
  · Help · App.
- 10 tabs: Profile · Sign-in & security · Shop information · GST ·
  Receipts & print · WhatsApp · Subscription · Help & support ·
  Appearance · About.
- Per-tab accent color, active-tab gradient bar, tinted icon tile.
- Header on each pane with breadcrumb-style icon + subtitle.
- All existing section widgets reused unchanged — only the shell got
  rewritten.

**File:** `mobile/lib/features/shop_settings/shop_settings_screen.dart`.

---

## 7. WhatsApp Business — full v1 → v3

### 7.1 Foundation (v1)
- 4 new schema models: `WhatsAppPlatformConfig` (singleton),
  `WhatsAppShopConfig` (per-shop), `WhatsAppMessage` (audit log),
  `WhatsAppTemplate` (registry). Migration seeds 5 system templates:
  `invoice_ready`, `payment_received`, `service_status`, `owner_alert`,
  `payment_reminder`.
- `lib/whatsapp/cloudApi.ts` — fetch-based Meta Cloud API client
  (`sendTemplate`, `sendText`, `verifyWebhook`, `parseStatusUpdates`).
- `lib/whatsapp/sender.ts` — multi-tenant sender:
  - `resolveCredentials(shopId)` picks dedicated → shared → null.
  - `categoryEnabled()` gate on per-event opt-ins.
  - Atomic message logging (QUEUED → SENT → FAILED).
  - `sendShopMessageBackground()` — fire-and-forget, never throws.
- `routes/whatsapp.ts` — webhook + platform config + shop config +
  recent messages + send-test + templates.
- Wired invoice creation → `invoice_ready`.
- Mobile: `whatsapp_api.dart`, `whatsapp_settings_section.dart`
  (status banner, 8 toggles, owner phone, send-test card, recent
  messages list).
- Super Admin: new "WhatsApp" sidebar tab → Configuration sub-tab
  (creds + master toggle + 7-step setup runbook).

### 7.2 v2 — every transactional flow + crons
| Trigger | Template | Category |
|---|---|---|
| Bill created | `invoice_ready` | INVOICE |
| Subsequent payment via new `POST /invoices/:id/payments` | `payment_received` | PAYMENT |
| `PATCH /services/:id` status flips (RECEIVED / IN_REPAIR / READY_FOR_PICKUP / DELIVERED) | `service_status` | SERVICE_STATUS |
| Any `severity: ALERT` activity log | `owner_alert` | OWNER_ALERT |

- Owner-alert routing extends `lib/activityLogger.ts` — every ALERT row
  also pings the owner's phone (resolved from
  `WhatsAppShopConfig.ownerPhoneOverride` → `Shop.ownerPhone`),
  gated on `notifyOwnerAlerts`.
- Added `node-cron` dependency. Two scheduled jobs registered at boot
  in `lib/whatsapp/cron.ts`:
  - **09:00 IST daily** — daily digest of yesterday's net profit for
    every shop with `notifyDailyDigest = true`.
  - **09:30 IST daily** — payment reminders to customers on invoices
    `ISSUED`/`PARTIALLY_PAID` for ≥ 7 days with outstanding > ₹50.

### 7.3 v3 (realistic subset) — Super Admin tabs + marketing
- Super Admin → WhatsApp now has a 3-tab pill strip:
  - **Configuration** (existing)
  - **Usage** — 7/30/90-day window, 4 stat tiles (Total / Sent / Read /
    Failed), per-shop table with mode chip + delivery counts. Backed by
    `GET /platform/whatsapp/usage` and a single grouped SQL query.
  - **Templates** — full CRUD: `GET/POST/PATCH/DELETE
    /platform/whatsapp/templates`. System templates can only be
    enabled/disabled (protects against drift from Meta-approved
    bodies). New custom dialog with name validation, category dropdown
    (UTILITY/MARKETING/AUTHENTICATION), language dropdown
    (en/ml/hi), body editor, comma-separated variable list.
- New `_MarketingCard` on the Shop's Settings → WhatsApp tab:
  - Pick a Meta-approved template name + body variables.
  - Pick a customer segment: All / Bought in last 30d / Haven't bought
    30d+.
  - **Dry run** (returns recipient count + 25-row preview without
    sending) and **Send campaign** (real fire).
  - Server-side `POST /whatsapp/campaigns` enforces
    `notifyMarketing = true` on the shop config (Meta opt-in rule).

### 7.4 Deferred to v4 (clearly scoped)
- Two-way chat — needs inbound message webhook handlers, conversation
  schema, real-time push (SSE/WebSocket), inbox UI, staff assignment.
- AI-suggested replies / smart timing — needs LLM provider integration.
- SMS fallback — needs paid gateway (Twilio / MSG91) + India DLT.
- Auto-language detection — needs detection lib + Malayalam / Hindi
  templates approved by Meta.

**Docs:** `docs/WHATSAPP.md` covers architecture, API surface, setup
runbook, .env, failure handling.

---

## 8. Branded Windows installer

### 8.1 Custom Flutter installer (separate project)
A whole new Flutter Windows app at `installer/` that **is** the
installer UI for Vybix Smart Invoice — same design language as the
main app.

5 stages, branded animations:
1. **Welcome** — animated spinning logo, gradient brand title.
2. **Features** — 6-card auto-rotating carousel
   (Lightning-fast billing · Multi-branch · Auto-Expense ledger · Phones
   tracked unit by unit · Repair workshop · Beautiful prints).
3. **Permissions** — 6 toggles, all default ON, with a green ★ Recommended
   badge on Desktop shortcut: Desktop shortcut · Start Menu entry · Pin to
   taskbar · Toast notifications · Start with Windows · Allow firewall.
4. **Installing** — branded progress bar, rotating tip card.
5. **Finish** — green/red ring, Launch button or error dump.

Windows integration services:
- `payload_service.dart` — extracts bundled `app_payload.zip`.
- `shortcut_service.dart` — `.lnk` via `WScript.Shell`, "Pin to taskbar"
  via PowerShell.
- `registry_service.dart` — Add/Remove Programs + autostart +
  AppUserModelID via `win32_registry`.
- `firewall_service.dart` — `netsh advfirewall` rules.

Build pipeline (`scripts/package_installer.ps1`):
1. `flutter build windows --release` on the main app.
2. Zip the main-app build into `installer/assets/payload/app_payload.zip`.
3. `flutter build windows --release` on the installer.
4. 7z-archive the installer's release folder.
5. Concatenate `7zSD.sfx + sfx-config + bundle.7z` → single signed
   `dist\VybixSmartInvoice-Setup-1.0.0.exe`.

**Docs:** `installer/README.md`.

---

## 9. Documentation

| File | Purpose |
|---|---|
| `FEATURES.md` | Full 35-section feature catalogue of the platform |
| `docs/WHATSAPP.md` | WhatsApp architecture + runbook + API + .env |
| `docs/SESSION_REPORT.md` | This document |
| `installer/README.md` | Installer build pipeline + runtime docs |

Plus: detailed printer spec sheet drafted for hardware vendor sourcing
(80mm thermal bill printer + label/sticker printer).

---

## 10. Database migrations applied this session

| Migration | What it adds |
|---|---|
| `20260427120000_exchange_refund_expense` | (existing — referenced in earlier session) |
| `20260427150000_auto_expense_links` | (existing) |
| `20260428120000_shop_gst_enabled` | `Shop.gstEnabled` |
| `20260428180000_shop_printer_names` | `Shop.defaultPrinterName`, `thermalPrinterName` |
| `20260428190000_activity_log` | `ActivityLog` model + enums + Shop discount thresholds + Invoice void provenance |
| `20260428210000_whatsapp` | 4 WhatsApp models + 5 seeded templates |

---

## 11. New mobile features visible in the UI

- Branches → tap a branch to enter session (with banner + Exit button).
- Settings → modern sidebar + content layout.
- Settings → GST tab with master toggle + thresholds.
- Settings → Receipts & print → Printers card with searchable picker.
- Settings → WhatsApp tab (status banner, 8 toggles, owner phone,
  test send, marketing campaign card, recent messages).
- Reports → 4 new cards (Top profit, Most valuable customers, High
  return products, Dead stock alert).
- Home dashboard → daily profit summary banner.
- Team → Activity Logs (filter by staff, severity, date range).
- New Bill → cart line painted correctly + 4-action success dialog.
- Stock → Add product → barcode save + print flow.
- Invoice detail → Void button (red).
- Super Admin → new WhatsApp tab with Configuration / Usage /
  Templates sub-tabs.

---

## 12. Build status at end of session

| Component | Status |
|---|---|
| `npx tsc --noEmit` (server) | ✅ Clean |
| `flutter analyze` (mobile) | ✅ No issues |
| `flutter analyze` (installer) | ✅ No issues |
| Migrations | ✅ All applied |
| Prisma client | ✅ Regenerated |
| API health | ✅ `200 OK` on `:4000` |
| Cron jobs | ✅ Registered (`[whatsapp-cron] daily-digest 09:00 IST + payment-reminders 09:30 IST registered`) |

---

## 13. What's deferred / next-up

| Area | Item | Reason for deferral |
|---|---|---|
| WhatsApp v4 | Two-way chat | Needs inbound webhook + conversation schema + SSE/WebSocket + inbox UI |
| WhatsApp v4 | AI suggestions | Needs LLM provider integration + per-shop quota |
| WhatsApp v4 | SMS fallback | Needs paid gateway (Twilio / MSG91) + India DLT |
| WhatsApp v4 | Auto-language detection | Needs detection lib + ml/hi template approval |
| Deployment | VPS provisioning | User has been quoted by external provider; awaiting confirmation |
| Installer | Code signing | Optional EV cert (~₹15,000/yr) removes SmartScreen warning |
| Activity log | Wire more ALERT sources | Salary anomalies, supplier-payment spikes, etc. — easy follow-up |
