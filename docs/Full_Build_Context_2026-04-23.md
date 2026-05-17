# Vybix POS — Full Build Context & History

> Complete reference of what's been built, decisions made, and how everything fits together.
> Last updated: 2026-04-23

---

## 1. Project Overview

A billing + shop management platform **specifically for mobile and computer shops** (not a generic POS). Built in Kerala, India, for Indian small-shop workflows — GST invoicing, IMEI tracking, Malayalam shop owners, phone exchanges, partner networks, supplier books, etc.

### MVP target
- 10 shops (2 free pilot → rest paid)
- Kerala only (GST intra-state: CGST + SGST)
- Windows desktop app (billing counter) + Android app (staff on the go)
- Web admin later

### Users
- **Super Admin** (platform owner = you, Vaheeb) — onboards shops, manages platform
- **Platform Admin** (your staff) — onboards shops on your behalf
- **Shop Owner** — everything inside their shop
- **Shop Staff** (any role defined by owner) — whatever permissions the owner grants

---

## 2. Tech Stack

| Layer | Tech | Why |
|---|---|---|
| Backend | Node.js 22 + Fastify 4 + TypeScript + Prisma 5 | Modern, fast, type-safe |
| Database | PostgreSQL 16 (Docker) | Reliable, SQL, great Prisma support |
| Mobile/Desktop | Flutter 3.38 (Windows + Android) | One codebase, true desktop + mobile |
| State mgmt | flutter_riverpod (Notifier / FutureProvider) | Type-safe, modern |
| HTTP | Dio with JWT interceptor + auto-refresh | Battle-tested |
| Charts | fl_chart | Native Flutter line charts |
| Theme | Material 3 + Google Fonts (Inter) | Clean, consistent |
| Auth | JWT (access 15m + refresh 30d) | Standard, stateless |
| Uploads | fastify-multipart + fastify-static | Logos etc. served from `/uploads/*` |
| Connectivity | connectivity_plus | Real-time online/offline detection |

### Dropped for MVP
- **macOS / iOS** — no Kerala demand + $99/yr + Mac hardware requirement
- **Offline sync** — deferred. Currently online-first. Drift + SQLite planned for Phase 2.
- **Printing** — placeholder. Will wire ESC/POS thermal printer integration later.

---

## 3. Folder Structure

```
D:\Vybix\Mobile Shops Billing\
├── docker-compose.yml                # Postgres container
├── .gitignore
├── server/
│   ├── package.json                  # Fastify + Prisma + bcrypt + ulid + zod
│   ├── .env                          # DATABASE_URL, JWT_SECRET, PORT
│   ├── tsconfig.json
│   ├── uploads/                      # Shop logos
│   ├── prisma/
│   │   ├── schema.prisma             # Full data model (50+ models)
│   │   ├── migrations/               # 9 applied migrations
│   │   └── seed.ts                   # Seeds Super Admin + demo shop + products
│   └── src/
│       ├── index.ts                  # Fastify server + JWT + CORS + multipart + static
│       ├── prisma.ts                 # Prisma client singleton
│       ├── types.ts                  # FastifyJWT type augmentation
│       ├── lib/
│       │   └── permissions.ts        # requireShopUser, requirePermission helpers
│       └── routes/
│           ├── auth.ts               # /auth/login, /auth/refresh
│           ├── me.ts                 # /me (both platform + shop users)
│           ├── platform.ts           # /platform/* (stats, shops, admins, settings)
│           ├── shopSettings.ts       # /shop/me, /my-shop (shop profile + logo)
│           ├── products.ts           # /products CRUD + units + adjust
│           ├── customers.ts          # /customers CRUD + ledger
│           ├── invoices.ts           # /invoices create + list + detail
│           ├── expenses.ts           # /expenses CRUD
│           ├── incomes.ts            # /incomes CRUD
│           ├── reports.ts            # /reports/summary + sales-by-day + top
│           ├── staff.ts              # /staff, /roles (basic), salary payments
│           ├── roles.ts              # /roles with-counts + permissions-catalog
│           ├── attendance.ts         # /attendance check-in/out + owner list
│           ├── leaves.ts             # /leaves request + approve
│           ├── services.ts           # /services repair jobs
│           ├── stockAudits.ts        # /stock-audits daily roll-call
│           ├── suppliers.ts          # /suppliers + purchases + payments
│           └── partners.ts           # /partners shop-to-shop network
├── mobile/
│   ├── pubspec.yaml                  # All Flutter deps
│   └── lib/
│       ├── main.dart                 # Riverpod + MaterialApp.router
│       ├── api/
│       │   └── api_client.dart       # Dio provider + TokenStore + resolveBaseUrl + absoluteUrl
│       ├── app/
│       │   ├── theme.dart            # VybixTheme + VybixColors + themeModeProvider
│       │   └── router.dart           # go_router with auth + tutorial redirects
│       ├── core/
│       │   └── connectivity.dart     # onlineProvider stream
│       └── features/
│           ├── splash_screen.dart
│           ├── onboarding/           # First-install tutorial (4 animated slides)
│           │   ├── onboarding_state.dart
│           │   ├── onboarding_screen.dart
│           │   └── slides/{welcome,imei,offline,complete}.dart
│           ├── auth/
│           │   ├── auth_controller.dart
│           │   └── login_screen.dart # Split-panel gradient + form
│           ├── super_admin/          # Platform side (pink-themed)
│           │   ├── super_admin_home.dart
│           │   ├── platform_api.dart
│           │   ├── sections/
│           │   │   ├── admin_dashboard.dart
│           │   │   ├── shops_list.dart
│           │   │   ├── onboard_shop.dart
│           │   │   ├── platform_admins.dart
│           │   │   ├── admin_settings.dart
│           │   │   └── admin_placeholder.dart
│           │   └── widgets/
│           │       ├── shop_logo.dart
│           │       └── status_chip.dart
│           ├── home/
│           │   └── home_screen.dart  # Shop owner/staff shell with sidebar + filtered nav
│           ├── shop_settings/        # Shop profile + password + logo + theme
│           ├── billing/              # New Bill (customer + cart + totals + payment)
│           ├── invoices/             # List + detail (receipt-like)
│           ├── customers/            # Grid of tier-badged cards + detail
│           ├── stock/                # Product CRUD + IMEI units + branch stock adjust
│           ├── stock_audit/          # Daily scan-based roll-call
│           ├── staff/                # Staff + salary payments
│           ├── attendance/           # Check-in/out + owner team view
│           ├── leaves/               # Staff request, owner approve
│           ├── services/             # Repair jobs with status lifecycle
│           ├── suppliers/            # Suppliers list + ledger + purchases
│           ├── partners/             # Shop-to-shop stock visibility
│           ├── finance/              # Generic Expenses + Income screen
│           ├── reports/              # Dashboard with chart + P&L + GST + top products
│           └── roles/                # Custom roles + permission grid
└── docs/
    ├── Initial_Doc_2026-04-22.md     # Day-1 planning doc
    └── Full_Build_Context_2026-04-23.md   # ← this file
```

---

## 4. Database Schema (Prisma)

Located at `server/prisma/schema.prisma`. Key tenant model: every shop-scoped row has `shopId` for strict isolation.

### Platform level
- **`PlatformSettings`** (singleton) — `platformName`, `supportEmail`, `supportPhone`, `trialDays`, `termsUrl`, etc.
- **`PlatformUser`** — Super Admin + Platform Admins (`role: SUPER_ADMIN | PLATFORM_ADMIN`)

### Shop level
- **`Shop`** — `name`, `logoUrl`, `shopType: MOBILE|COMPUTER|BOTH`, GSTIN, owner info, address, `subscriptionStatus: FREE_TRIAL|ACTIVE|SUSPENDED|CANCELLED`
- **`Branch`** — shop branches (KCH01 etc.), multi-branch support
- **`Role`** — `name`, `type: OWNER|MANAGER|CASHIER|STAFF|CUSTOM`, `permissions: String[]`
- **`User`** — shop staff with `primaryBranchId`, `roleId`, `monthlySalary`, `joinedOn`, `workingHoursPerDay`

### Inventory
- **`Product`** — `sku`, `name`, `brand`, `model`, `category: PHONE|COMPUTER|ACCESSORY|SIM|REPAIR_SERVICE|OTHER`, `hsnCode`, `taxRatePct`, **three price tiers: `unitPrice` (retail) / `wholesalePrice` / `costPrice`**, `barcode`, `isSerialized`, `active`
- **`PhoneItem`** — one row per serialized unit (IMEI1/IMEI2/serialNo, color, storage, RAM, condition, status: `IN_STOCK|RESERVED|SOLD|EXCHANGED_IN|RETURNED|DAMAGED`)
- **`BranchStock`** — quantity per branch for non-serialized items
- **`StockMovement`** — audit log of all stock changes (PURCHASE, SALE, EXCHANGE_IN, TRANSFER_IN/OUT, ADJUSTMENT, DAMAGE, RETURN)
- **`StockAudit`** + **`StockAuditItem`** — daily stock roll-call with PENDING/PRESENT/MISSING/DAMAGED statuses

### Sales
- **`Invoice`** — GST invoice with per-branch/per-FY sequential number (e.g. `KCH01/25-26/0042`), subtotal + cgst + sgst + igst + discount + roundOff + total + amountPaid, `status: DRAFT|ISSUED|PAID|PARTIALLY_PAID|CANCELLED|REFUNDED`, `paymentMode: CASH|UPI|CARD|BANK_TRANSFER|CREDIT|MIXED`
- **`InvoiceLine`** — line items with qty, unit price, discount, tax rate, tax amount, line total
- **`Payment`** — individual payment records
- **`InvoiceCounter`** — sequential numbering per branch per FY

### Customers
- **`Customer`** — name, phone, altPhone, email, gstin, address, city, pincode, notes

### Exchange
- **`Exchange`** — unified model with signed `priceDifference` (handles all 3 scenarios: straight swap, customer pays extra, shop refunds)

### Service & Repair
- **`ServiceJob`** — device info, issue, diagnosis, action taken, `status: RECEIVED|IN_DIAGNOSIS|WAITING_FOR_PARTS|IN_REPAIR|READY_FOR_PICKUP|DELIVERED|CANCELLED`, submittedAt/expectedReturnAt/completedAt/deliveredAt timeline, estimatedCost/actualCost/advancePaid
- **`ServiceCounter`** — per-branch sequential numbering (`KCH01/SRV/25-26/0001`)

### Money in/out
- **`Expense`** — category, amount, paymentMode, spentAt, branch, user
- **`Income`** — non-sales earnings (repairs, services, refunds)

### Team
- **`Attendance`** — one row per user per day (checkInAt/checkOutAt + geo coords)
- **`SalaryPayment`** — per-staff salary records with period (YYYY-MM)
- **`LeaveRequest`** — type (CASUAL/SICK/HALF_DAY/UNPAID/EMERGENCY/OTHER), status (PENDING/APPROVED/REJECTED/CANCELLED), reviewer, review note

### Suppliers & Purchases
- **`Supplier`** — wholesaler directory with openingBalance
- **`Purchase`** — each purchase invoice from supplier (supplierInvoiceNo, items, subtotal, tax, discount, total, amountPaid)
- **`PurchaseItem`** — line items
- **`SupplierPayment`** — payments made to supplier

### Partner Network (shop-to-shop)
- **`PartnerLink`** — `ownerShopId` ⇄ `viewerShopId`, `status: PENDING|ACTIVE|REJECTED|REVOKED`
  - Viewer sees owner's stock with **wholesale prices only** (never cost, never retail)
  - Either side can revoke

### Sync (future use)
- **`SyncLog`** — audit trail for offline device sync

---

## 5. Authentication & Permissions

### Auth
- JWT tokens: `kind: 'platform' | 'shop'` in payload
- `accessToken` (15m) + `refreshToken` (30d) via `/auth/login`
- Auto-refresh interceptor on 401 responses
- Tokens persisted in `SharedPreferences`

### Permission catalog (30+ permissions across 9 groups)
Stored as `String[]` on `Role.permissions`. Checked on server via `requirePermission()` middleware and on Flutter via `auth.user.permissions.contains(...)`.

**Groups:** Sales & Billing · Customers · Inventory · Service & Repair · Finance · Team · Insights · Partners · Shop settings

**Special flags:**
- `attendance.view_all` hides check-in/out card (so owners just see team view)
- `settings.manage` gates editing shop info (everyone can edit their own profile & password)
- `partners.manage` vs `partners.view` — owner sends/approves requests, cashier just browses partner stock

Owner role is locked system-wide — all permissions always granted, cannot be edited (can still be renamed).

---

## 6. Screens Built (Shop Owner / Staff side)

Sidebar nav structure (permission-filtered per user):

```
Dashboard                  [dashboard.view]        ← Stats + chart + quick actions + recent
──
SALES
 ├─ New Bill              [invoice.create]         ← Full POS: customer + cart + tax + payment
 ├─ Invoices              [invoice.view]           ← List + full receipt detail
 ├─ Customers             [customer.view]          ← Redesigned compact card grid with tier badges
 ├─ Exchange              [exchange.view]          ← Trade-in flow: old phone in + new phone out + signed price diff
 └─ Service & Repair      [service.view]           ← Job list + status lifecycle + diagnosis
──
INVENTORY
 ├─ Stock                 [product.view]           ← Products CRUD + IMEI units + branch stock
 ├─ Stock Attendance      [stock.audit]            ← Daily scan-based roll-call with progress ring
 ├─ Barcodes              [product.view]           ← Placeholder
 └─ Partner Network       [partners.view]          ← Request/approve + view partner stock (wholesale)
──
FINANCE
 ├─ Suppliers             [supplier.view]          ← List + ledger + purchases + payments
 ├─ Expenses              [expense.view]           ← Red-gradient hero + category filter + CRUD
 ├─ Income                [income.view]            ← Same layout, green-themed
 └─ Reports               [reports.view]           ← P&L + GST + outstanding + chart + top products + payment breakdown
──
TEAM
 ├─ Staff                 [staff.manage]           ← List + salary + add + record payment
 ├─ Roles & Permissions   [role.manage]            ← Custom roles + grouped permission toggles
 ├─ Attendance            [attendance.self]        ← Check-in/out clock + history (+ owner team view)
 ├─ Leave Requests        [leave.request]          ← Staff request; owner approve/reject
 └─ Branches              [branch.manage]          ← CRUD + set-main + stats per branch + strict delete
──
SYSTEM
 └─ Settings              (always visible)         ← Profile + password + shop info + theme + support
```

### Super Admin side (pink-themed)
- Dashboard — platform stats + recent shops + welcome banner
- Shops — searchable list with status filter + suspend/activate
- Onboard Shop — full form with logo upload, shop type chip selector, owner credentials
- Platform Admins — list + invite form
- Settings — Super Admin profile, password change, platform settings (trial days, support info, branding)

---

## 7. Key Design Decisions

### Multi-tenancy
Every shop-scoped row carries `shopId`. Middleware `requireShopUser` extracts from JWT. Prevents cross-shop leakage at DB level.

### Price tiers
Three prices per product: `costPrice` (internal only) / `wholesalePrice` (shown to partner shops) / `unitPrice` (retail to customers). New Bill screen has Retail ↔ Wholesale toggle that recalculates all line prices.

### IMEI/Serial tracking
Phones + laptops tracked as individual `PhoneItem` rows with unique IMEI1/IMEI2/serialNo. Each can only be in one status at a time. Sold items move to `status: SOLD` with `soldInvoiceId` set. Non-serialized products use `BranchStock` quantity.

### Invoice numbering
Per branch, per FY (April-March), sequential. Format `KCH01/25-26/0042`. Atomic via `prisma.$transaction` with `InvoiceCounter` increment.

### Tax split
Kerala intra-state: `totalTax / 2` each for CGST and SGST. Inter-state would use IGST (not implemented yet).

### Shop-to-shop partner network
Request model: Shop A requests access → Shop B approves. Only wholesale prices exposed, no cost prices. Either side can revoke anytime → instant 403.

### Stock audit
Daily scan-first workflow. Scanner auto-focuses input, each scan marks that IMEI as PRESENT. Remaining items marked MISSING on complete. Bulk "mark all remaining as present" for fast days.

### Connectivity
`connectivity_plus` stream provider. Dashboard shows:
- Live clock pill (updates every second)
- Offline warning banner (red card) when disconnected
- Online/Offline pill updates in real-time

### Theme
Dark-first by default. Toggle persisted via `SharedPreferences`. Indigo + cyan accent across the product. Material 3 with Inter font.

### Role permissions
Everything is a permission string stored on `Role.permissions[]`. UI reads from `auth.user.permissions.contains('key')` to show/hide. No hardcoded role checks — pure capability-based.

---

## 8. Notable Bugs Fixed

| Bug | Root cause | Fix |
|---|---|---|
| Platform Admin screen blank | Theme had `minimumSize: Size.fromHeight(50)` which is actually `Size(∞, 50)` — every FilledButton in a Row demanded infinite width and crashed | Changed theme minimumSize to `Size(64, 44)` |
| Customers screen blank with error | Leftover `LayoutBuilder` inside `SliverPadding.sliver` (expects sliver, got render-box) | Removed the LayoutBuilder wrapper |
| Stale builds | Flutter process held exe lock; `flutter build` silently failed | Always `Stop-Process vybix_pos` before rebuild |
| Seed re-run crash | Shop re-upserting with new ULID each run → FK violations | Query existing demo shop by owner phone |
| Multipart plugin mismatch | `@fastify/multipart@9` requires Fastify 5; ours is Fastify 4 | Pinned to `@fastify/multipart@^8` |
| Port 4000 in use after restart | Two node processes on 4000 | Kill-by-port before `npm run dev` |

---

## 9. API Endpoints (cheat sheet)

### Auth / profile
- `POST /auth/login` — phone+password → tokens + user (works for both platform & shop)
- `POST /auth/refresh` — refresh → new access
- `GET /me` — current user (auth required)
- `PATCH /shop/me` — shop user edits own profile
- `POST /shop/me/password` — shop user changes password
- `GET /my-shop` — shop info + platform support info
- `PATCH /my-shop` — owner edits shop (requires `settings.manage`)
- `POST /my-shop/logo` — multipart logo upload

### Platform
- `GET /platform/stats`
- `GET /platform/shops` / `POST /platform/shops` (onboard) / `PATCH /platform/shops/:id/status`
- `POST /platform/shops/:id/logo` — multipart logo for any shop
- `GET /platform/admins` / `POST /platform/admins` / `PATCH /platform/admins/:id` (super admin only)
- `GET /platform/settings` / `PUT /platform/settings` (super admin only)
- `PATCH /platform/me` / `POST /platform/me/password`

### Sales
- `GET/POST/PATCH /branches` + `POST /branches/:id/set-main` + `DELETE /branches/:id`
- `POST /exchanges` — atomic: invoice + line + new phone SOLD + Exchange row + old PhoneItem EXCHANGED_IN + payment + 2 stock movements
- `GET /exchanges` / `GET /exchanges/:id`
- `GET /products` (with `?q= & ?category= & ?includeInactive=true`)
- `GET /products/:id/units` (in-stock only) / `/all-units` (any status)
- `POST /products` / `PATCH /products/:id`
- `POST /products/:id/units` / `PATCH /products/:id/units/:unitId`
- `POST /products/:id/stock-adjust`
- `GET/POST/PATCH /customers` + `GET /customers/:id` (with invoices)
- `POST /invoices` — atomic create (lines + payment + phone sold + counter + stock movement)
- `GET /invoices` / `GET /invoices/:id`

### Finance
- `GET/POST/DELETE /expenses`
- `GET/POST/DELETE /incomes`
- `GET /reports/summary?period={today|7d|30d|mtd|ytd}`
- `GET /reports/sales-by-day?period=...`
- `GET /reports/top-products?period=...`

### Team
- `GET/POST/PATCH /staff` + `GET /staff/:id/salary-payments` + `POST /staff/:id/salary-payments`
- `GET /roles` (dropdowns) + `GET /roles/with-counts` (mgmt)
- `POST/PATCH/DELETE /roles`
- `GET /permissions-catalog`
- `POST /attendance/check-in` / `/check-out` / `GET /attendance/me/today` / `/me` / (owner) `/attendance`
- `POST /leaves` + `GET /leaves/me` + `GET /leaves` + `PATCH /leaves/:id/review`
- `GET/POST/PATCH /services` + `GET /services/:id`

### Inventory ops
- `GET /stock-audits/today` / `POST /stock-audits` (start)
- `PATCH /stock-audits/:id/items/:itemId` / `POST /stock-audits/:id/scan` / `POST /stock-audits/:id/bulk-mark` / `POST /stock-audits/:id/complete`

### Suppliers
- `GET/POST/PATCH /suppliers`
- `GET /suppliers/:id/ledger` — interleaved purchases + payments with running balance
- `POST /purchases` (with optional advance payment)
- `POST /supplier-payments`

### Partner network
- `GET /partners/lookup?phone=...`
- `POST /partners/requests`
- `GET /partners/outgoing` / `GET /partners/incoming`
- `PATCH /partners/:id/approve` / `/reject` / `/revoke`
- `GET /partners/:id/stock` (wholesale prices only)

### Uploads
- `GET /uploads/shop-logos/:filename` — static file serving

---

## 10. Running the Stack

### One-time setup
```powershell
# Start Postgres
cd "D:\Vybix\Mobile Shops Billing"
docker compose up -d

# Install server deps + migrate + seed
cd server
npm install
npx prisma migrate dev
npx tsx prisma/seed.ts

# Install Flutter deps
cd ../mobile
flutter pub get
```

### Daily dev loop
```powershell
# Terminal 1 — API
cd "D:\Vybix\Mobile Shops Billing\server"
npm run dev              # tsx watch → auto-reloads on save

# Terminal 2 — Windows app
cd "D:\Vybix\Mobile Shops Billing\mobile"
flutter run -d windows   # press 'r' for hot reload, 'R' for hot restart, 'q' to quit

# Always QUIT the running app before: flutter build windows
# Otherwise the exe is locked and build silently fails
```

### Seeded credentials

| Role | Phone | Password |
|---|---|---|
| Super Admin | `9999999999` | `admin123` |
| Shop Owner | `8888888888` | `owner123` |
| Cashier | `7777777777` | `cashier123` |

Seeded demo shop: "Demo Mobile World" (Kochi, shopType BOTH) with 5 products (iPhone 15, Galaxy S24, Redmi Note 13, 25W Charger, Realme Buds), 2 iPhone IMEI units in stock, 50 chargers.

### Hosting plan (when deployed)

| Item | Cost (monthly) |
|---|---|
| DigitalOcean Droplet 2GB — Bangalore | ₹850 |
| DO Automatic Backups | ₹170 |
| Domain (external registrar — fine) | — |
| Play Store account (one-time) | ₹2,100 |
| **Total recurring** | **~₹1,020/mo** |

---

## 11. Feature Timeline (Chronological)

The order things were built:

1. **Planning & docs** (Apr 22) — platform plan, tech stack decisions
2. **Postgres via Docker** — `docker-compose.yml`
3. **Prisma schema — all 13 features from original ask** — branches, roles, users, products, IMEI, branch stock, invoice counters, invoices + lines + payments, customers, exchanges, expenses, income, attendance, stock movements, sync log
4. **Minimal Fastify API** — `/health`, `/auth/login`, `/me` + seed
5. **Flutter scaffold** — Windows + Android targets, Riverpod + Dio + go_router + Drift
6. **Theme redesign** — dark mode, gradient login, animated backdrop, premium dashboard, sidebar + top bar
7. **First-install tutorial** — 4 animated slides with custom illustrations
8. **Super Admin UI** — dashboard, shops list, onboard shop form, logo upload
9. **Shop type (Mobile / Computer / Both)** — chip selector, dashboard pill, tutorial copy update
10. **Staff management** — `User.monthlySalary`, `SalaryPayment` model, staff list with stats, record payment
11. **Attendance** — check-in/out clock, geo-coords, owner team view
12. **Leaves** — request + approve/reject
13. **Service & Repair** — full lifecycle with timeline
14. **Stock Attendance redesign** — scan-first with circular progress ring + bulk mark
15. **Platform Admins screen** — invite + disable + reset password
16. **Settings (Super Admin)** — profile, platform settings, appearance, about
17. **Settings (Shop user)** — works for all users (profile + password always, shop info for owners)
18. **Partner Network** — shop-to-shop stock visibility with wholesale-only pricing
19. **Suppliers + Purchases + Payments** — full supplier book with ledger
20. **Live clock + offline banner** on dashboard
21. **New Bill** — full POS flow with price tier toggle
22. **Invoices list + detail** — receipt-like detail page
23. **Customers** — list + detail with purchase history
24. **Customers redesign** — tier-badged grid cards (then simplified to compact cards after feedback)
25. **Stock** — product CRUD + IMEI units + non-serialized adjust
26. **Expenses + Income + Reports** — full finance module
27. **Roles & Permissions** — custom roles with grouped permission toggles, UI auto-filters nav
28. **Branches** — CRUD + per-branch stats (users / invoices / stock / purchases / services), set-main atomically demotes others, strict delete blocks if any references exist
29. **Exchange** — unified trade-in: customer brings old phone + buys new one. Single atomic transaction creates invoice + line + Exchange + marks new PhoneItem SOLD + old PhoneItem EXCHANGED_IN + payment + EXCHANGE_OUT/EXCHANGE_IN stock movements. `totalDue = newPrice + tax − oldValuation`; `priceDifference = newPrice − oldValuation` is signed (+ customer pays / − shop refunds). FK note: `exchangeInId` lives on the PhoneItem side, so Exchange row must be created before the inbound PhoneItem row.

---

## 12. What's Still Pending

- **Printing / PDF receipts** — thermal printer integration (ESC/POS for Windows, BT for Android)
- **Barcode scanning from camera** (`mobile_scanner` already in pubspec)
- **Offline sync** — Drift SQLite + outbox queue (full architecture planned but not implemented)
- **Record payment against customer outstanding** (money in from customer)
- **Web admin (Next.js)** — post-MVP
- **Malayalam i18n** — post-MVP
- **Razorpay subscription** — post-MVP (manual billing for now)
- **SMS invoice delivery** — post-MVP
- **Purchase → stock auto-increment** — currently manual

---

## 13. Open Product Decisions

- [ ] **Product name / brand** — currently "Vybix POS"
- [ ] **App icon / logo**
- [ ] **Invoice template design** (letterhead, colors, terms)
- [ ] **Exact permission keys** — tweak as we see real shop workflows
- [ ] **BT printer models officially supported** (Android)
- [ ] **USB printer models officially supported** (Windows)
- [ ] **Subscription pricing** — ₹X/month per shop?
- [ ] **Domain name** for the platform

---

## 14. Local Dev Credentials & Secrets

> ⚠️ Local only. **Never commit `.env` to git.**

| Item | Value (local dev) |
|---|---|
| Postgres user | `vybix` |
| Postgres password | `vybix_dev_password` |
| Postgres DB | `vybix_pos` |
| Postgres port | `5432` |
| API port | `4000` |
| JWT secret | stored in `server/.env` |

Production secrets will be generated fresh on the VPS.

---

## 15. Important Commands Reference

### Postgres
```powershell
docker compose up -d            # start
docker compose down             # stop
docker compose down -v          # stop + wipe data
docker compose ps               # status
```

### Prisma
```powershell
cd server
npx prisma studio               # visual DB browser at :5555
npx prisma migrate dev --name <desc>   # create + apply migration
npx prisma generate             # regen client after schema change
npx tsx prisma/seed.ts          # run seed
```

### Flutter
```powershell
cd mobile
flutter run -d windows          # dev run, hot-reload
flutter build windows --debug   # full rebuild (exe must be closed first!)
flutter analyze                 # lint
flutter pub get                 # install deps
flutter clean                   # nuke build cache
```

### Kill stuck processes
```powershell
powershell -Command "Stop-Process -Name vybix_pos -Force -ErrorAction SilentlyContinue"
powershell -Command "Get-NetTCPConnection -LocalPort 4000 -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id \$_.OwningProcess -Force }"
```

---

## 16. Session History Summary (Chat Chronological)

**Day 1 (Apr 22, 2026)**
- Project scoping — mobile/computer shops focus, 10-shop MVP, Kerala
- Tech stack: Flutter + Node + Prisma + Postgres
- Docker Desktop install (troubleshooting admin ownership + WSL enablement)
- First scaffold: monorepo, Prisma schema with all 13 features, first migration
- Seed + API (`/auth/login`, `/me`) + Flutter login + dashboard
- Premium dark theme redesign, animated login, dashboard with chart + quick actions
- Flutter FilledButton theme bug causing blank screens → fixed
- Tutorial with 4 animated slides
- Super Admin UI (Dashboard / Shops / Onboard / Platform Admins / Settings)
- Mobile & Computer shop type support

**Day 2 (Apr 23, 2026)**
- Staff + attendance + salary payments
- Leaves + Service/Repair + Stock Attendance redesign
- Settings for all users
- Partner Network (shop-to-shop)
- Suppliers + Purchases + ledger
- Live clock + offline banner
- New Bill (full POS flow)
- Invoices list + detail
- Customers (multiple design iterations — final: compact horizontal cards in responsive grid)
- Stock management (products + IMEI units)
- Expenses + Income + Reports
- Roles & Permissions with grouped toggle UI
- Branches management screen (CRUD + set-main + per-branch stats)
- Exchange feature end-to-end (atomic API + list + New Exchange dialog with live summary)
- Documentation saved (this file)

---

## 17. Next Recommended Steps

1. **Print / PDF receipts** — biggest missing piece for shops going live
2. **Barcode camera scanning** — `mobile_scanner` already added, wire into Stock + New Bill
3. **Offline sync layer** — Drift + outbox queue (architecture already designed)
4. **Production deploy** — DigitalOcean droplet + Let's Encrypt + DNS
5. **Play Store release** — Android build signing, first beta upload
6. **Beta with 2 pilot shops** — collect feedback before charging

---

*End of context document.*
