# Vybix Mobile Shop POS — Project Notes

> Personal reference doc for the project. Covers plan, decisions, what's built, and what's next.
> Last updated: 2026-04-22

---

## 1. What We're Building

A billing & management platform **specifically for mobile / computer shops** in Kerala.
Most billing apps are generic — this one knows about IMEIs, phone exchanges, second-hand stock,
and the real workflows of a mobile shop.

### MVP target
- 10 shops (2 free pilot shops first, rest paid after payment flow is added)
- Kerala only (GST intra-state: CGST + SGST)

### Features (all 13 from the original list)
1. Stock management (serialized phones + non-serialized accessories)
2. Exchange tracking (3 scenarios — see §5)
3. Staff attendance (check-in with geo-coords)
4. Customer tracking
5. Bill storage
6. Sales dashboard
7. Expense & income management
8. Staff attendance (same as #3)
9. Staff login
10. Permissions allocated by admin only
11. Barcode scanning + barcode creation
12. Multi-branch tracking
13. Full phone details (IMEI1, IMEI2, serial, model, color, storage, RAM, condition)

---

## 2. Platforms

| Platform | Tech | Purpose | Status |
|---|---|---|---|
| **Windows desktop app** | Flutter | Billing counter (offline-first, USB/wired printer) | Next to build |
| **Android app** | Flutter (same codebase) | Staff on-the-go, stock lookup, BT printer | After Windows |
| **Web admin** | Next.js | Super Admin + Shop Owner dashboards (online only) | Later |
| **Backend API** | Node.js + Fastify + Prisma | Single API serves all clients | ✅ Scaffolded |
| **Database** | PostgreSQL 16 | Running in Docker locally | ✅ Running |

**Dropped for MVP:** macOS, iOS (Apple dev account $99/yr + Mac required; no customer demand in Kerala).

---

## 3. User Hierarchy

```
Super Admin (me, the platform owner)
  └─ Platform Admin (my staff — onboards new shops)
      └─ Shop Owner (created when a shop signs up)
          └─ Shop Staff (Cashier / Manager / Custom — created by owner)
```

- Single app, single login screen — role determines what UI loads.
- Shop onboarding: customer enquires → we call → Platform Admin creates Shop Owner creds → owner logs in and sets up branches/staff/products.
- Permissions are a flexible `permissions[]` array on the Role table (e.g. `"invoice.create"`, `"product.edit"`).

---

## 4. Offline Sync Strategy

### Core idea
Every device has its **own local SQLite DB**. App always reads/writes locally first (instant).
A background sync worker talks to the server when internet is available.

```
[Windows App] ──┐
                ├──→ [Local SQLite] ⇄ [Sync Engine] ⇄ [Server API] ⇄ [Postgres]
[Android App] ──┘
```

### How writes work
1. User creates an invoice → saved to local SQLite immediately (with a **ULID**, globally unique).
2. Marked `sync_status = pending`, added to outbox queue.
3. Every ~10 sec when online, pending rows pushed to server.
4. Server acks → row marked `synced`.
5. Offline → queue just grows, auto-flushes when online.

### How reads work
- On app start + every 30 sec online, pull changes since `last_sync_at` (delta sync, cheap).

### Conflict handling
- **Invoices / expenses:** append-only, no conflict possible.
- **Serialized phones (IMEI):** server is authoritative. If two offline devices sold the same unit, the second sync is rejected with "stock conflict — void invoice X".
- **Non-serialized items:** quantity reconciled on sync.
- **Customer / product edits:** last-write-wins by timestamp.

### Honest limit
Two devices offline cannot know about each other. Mitigation: keep **ONE primary billing device per branch**; others are lookup-only when offline. This is standard for POS systems.

---

## 5. Exchange Flow (unified model)

One model handles all three customer scenarios via a **signed `priceDifference`**:

| Scenario | Customer gives | Gets | priceDifference |
|---|---|---|---|
| Straight swap (similar value) | Old phone | New phone | 0 |
| Customer pays extra | Old phone + cash | New phone | positive |
| Customer gets refund (trades down) | Old phone | Cheaper phone + cash back | negative |

- Old phone enters inventory as a `PhoneItem` with `condition: USED`, `status: EXCHANGED_IN`.
- Linked to the invoice + exchange record for full audit trail.

---

## 6. Folder Structure

```
D:\Vybix\Mobile Shops Billing\
├── docker-compose.yml          ← Postgres container
├── .gitignore
├── server/                     ← Backend API (Node + Fastify + Prisma)
│   ├── package.json
│   ├── .env                    ← local config (DATABASE_URL, JWT_SECRET)
│   ├── .env.example            ← template, safe to commit
│   ├── tsconfig.json
│   └── prisma/
│       ├── schema.prisma       ← full data model (all 13 features)
│       └── migrations/         ← applied migrations
├── web/                        ← Next.js admin dashboard (later)
├── mobile/                     ← Flutter app (Windows + Android) (next)
└── docs/
    └── PROJECT_NOTES.md        ← this file
```

---

## 7. Prisma Schema Summary

Tables modeled in `server/prisma/schema.prisma`:

### Platform
- `PlatformUser` — Super Admin + Platform Admins

### Tenant (Shop)
- `Shop` — tenant root; has subscription status
- `Branch` — per-shop branches
- `Role` — customizable roles with `permissions[]` string array
- `User` — shop staff (cashier, manager, etc.)

### Inventory
- `Product` — catalog (phone/computer/accessory/SIM/service)
- `PhoneItem` — **one row per physical serialized unit** (IMEI1, IMEI2, serial, color, storage, RAM, condition)
- `BranchStock` — quantity of non-serialized items per branch
- `StockMovement` — audit log of every stock change

### Sales
- `Invoice` — with GST fields (CGST/SGST/IGST, HSN, round-off)
- `InvoiceLine` — line items
- `Payment` — payment records (supports partial payments)
- `InvoiceCounter` — per-branch, per-FY sequential numbering

### Other
- `Customer` — with GSTIN support
- `Exchange` — unified exchange model (3 scenarios)
- `Expense`, `Income` — bookkeeping
- `Attendance` — staff check-in/out with geo-coords
- `SyncLog` — audit trail of offline sync events

### Key design choices
- **All IDs are ULIDs** (generated client-side) — allows offline creation without collisions.
- **Every tenant row has `shopId`** — enforced multi-tenancy.
- **GST invoice numbering** is per-branch, per-FY: format e.g. `KCH01/25-26/0042`.

---

## 8. What's Done So Far ✅

- [x] Monorepo scaffolded, git initialized
- [x] `.gitignore` configured for Node + Flutter + Prisma + Docker
- [x] Docker Desktop installed & verified (via `docker run hello-world`)
- [x] PostgreSQL 16 running in Docker (`docker-compose.yml`)
  - User: `vybix`, DB: `vybix_pos`, port `5432`
- [x] Backend scaffolded (`server/`)
  - Fastify + Prisma + Zod + JWT + bcrypt dependencies installed
- [x] Full Prisma schema written (all 13 features, platform hierarchy, exchange model)
- [x] Initial migration applied → all tables exist in Postgres
- [x] Flutter SDK verified (3.38.5, Android toolchain ready)

---

## 9. In Progress 🔄

- [ ] Visual Studio 2022 Community installing (Desktop development with C++ workload) — needed to build Flutter Windows apps.

---

## 10. Next Up ⏭️

### Immediate (once VS install finishes)
1. Scaffold Flutter app (`mobile/`) with Windows + Android targets
2. Seed script: Super Admin + demo shop with sample products
3. Minimal Fastify API: health check + `/auth/login` endpoint
4. Flutter: login screen + local DB setup (Drift)

### Phase 1 — Billable Core (weeks 1–4)
- Auth + roles/permissions
- Product + IMEI stock management
- Customer creation
- Invoice creation with GST
- PDF generation + USB thermal print (Windows) / BT print (Android)
- Offline queue + sync

### Phase 2 — Scan + Insights (weeks 5–7)
- Barcode scanning (camera / USB scanner)
- Barcode label printing
- Dashboard (daily/monthly sales, top products)
- Expense / income tracking

### Phase 3 — Scale (weeks 8–10)
- Multi-branch support
- Staff attendance (geo-fenced)
- Exchange tracking UI
- Reports

### Post-MVP
- Razorpay integration for subscriptions
- Web admin (Next.js) for Super Admin / Shop Owner dashboard
- Malayalam UI
- SMS invoice delivery

---

## 11. Hosting Plan (for deployment)

| Item | Cost (monthly) |
|---|---|
| DigitalOcean Droplet 2GB — Bangalore | ₹850 |
| DO Automatic Backups (weekly snapshots) | ₹170 |
| Domain (already owned, external registrar — fine, just point A records) | — |
| Play Store account (one-time) | ₹2,100 |
| **Total recurring** | **~₹1,020 / month** |

- Postgres runs on the **same droplet** (via Docker) for MVP — managed DB later when revenue justifies.
- Backend + Nginx + Let's Encrypt all on one droplet.
- DNS: add `A` record for `api.yourdomain.com` → droplet IP.

---

## 12. Useful Commands

### Start / stop Postgres
```powershell
cd "D:\Vybix\Mobile Shops Billing"
docker compose up -d          # start
docker compose down           # stop
docker compose down -v        # stop + wipe data (careful!)
docker compose ps             # check status
```

### Database tools
```powershell
cd "D:\Vybix\Mobile Shops Billing\server"
npx prisma studio             # visual DB browser at http://localhost:5555
npx prisma migrate dev        # create + apply new migration
npx prisma generate           # regenerate Prisma Client after schema change
```

### Flutter (once set up)
```powershell
cd "D:\Vybix\Mobile Shops Billing\mobile"
flutter run -d windows        # run Windows app
flutter run -d <device>       # run Android app
flutter doctor -v             # check environment
```

---

## 13. Credentials & Secrets

> ⚠️ All local dev values. **Never commit `.env` to git** (already in `.gitignore`).

| Item | Value (local dev) |
|---|---|
| Postgres user | `vybix` |
| Postgres password | `vybix_dev_password` |
| Postgres DB name | `vybix_pos` |
| Postgres port | `5432` |
| API port (planned) | `4000` |
| JWT secret (local) | stored in `server/.env` |

**Production secrets** will be generated and stored in the VPS `.env` — never in this repo.

---

## 14. Open Decisions / TBD

- [ ] Product name / brand — currently "Vybix POS" (placeholder)
- [ ] App icon / logo
- [ ] Invoice template design (letterhead, colors)
- [ ] Exact permission keys (which actions need their own flag)
- [ ] Which BT printer models to officially support on Android
- [ ] Which USB printer models to officially support on Windows
- [ ] Subscription pricing (₹/month per shop?)
- [ ] Domain name for the platform
