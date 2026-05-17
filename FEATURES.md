# Vybix SmartInvoice — Complete Feature Catalogue

> Multi-tenant POS, billing, inventory, repair, finance and reporting platform for mobile-and-computer retail shops. Built for **Kerala / India** market: GST-aware, FY-aware (April–March), multi-branch, with both Windows-desktop and Android mobile clients sharing one Node.js / PostgreSQL backend.

**Stack:** Flutter (Windows + Android) · Riverpod 3 · Dio · fl_chart · pdf · printing — Node.js 22 · Fastify 4 · Prisma 5 · PostgreSQL 16 · JWT (rotated) · bcrypt — Docker for DB.

---

## 1. Platform & Tenancy

### 1.1 Multi-tenant architecture
- Every business-data row is tagged with `shopId`. Cross-tenant access is impossible by design — every query is scoped at the database layer.
- Per-shop data isolation for: products, customers, invoices, suppliers, expenses, income, exchanges, returns, used-phone intakes, services, staff, roles, attendance, stock audits, partner links.

### 1.2 Subscription lifecycle
- Each shop has one of: `FREE_TRIAL` · `ACTIVE` · `SUSPENDED` · `CANCELLED`.
- `subscriptionUntil` date controls renewal expiry.
- Suspended shops can be re-activated by Platform Admin without data loss.

### 1.3 Shop types
- `MOBILE` · `COMPUTER` · `BOTH` — drives default product categories and dashboards.

### 1.4 Geography defaults
- State defaults to **Kerala**; address fields support city / pincode / GSTIN.

---

## 2. Authentication & Security

### 2.1 Login
- Single login endpoint that recognises **two account kinds**:
  - **Platform users** (Super Admin / Platform Admin) — manage shops globally.
  - **Shop users** (Owner / Manager / Cashier / Staff / Custom) — work inside one shop.
- Phone + password. Constant-time generic error so the system never leaks whether a phone is registered.

### 2.2 Token security
- JWT **access tokens** with configurable expiry (`jwtAccessExpires`).
- Refresh tokens **rotated** on every use; the old one is revoked.
- **Replay defence**: presenting a previously-revoked refresh token causes a global revoke of every outstanding token for that subject (forces re-login on every device).
- "Remember me" toggle on login: persistent (SharedPreferences) vs in-memory-only (a shared shop PC won't auto-login the next day).
- Logout supports per-device or "everywhere" (all sessions).

### 2.3 Brute-force protection
- 10 login attempts / IP / minute rate limit.
- Fastify `helmet` security headers + global rate limiter.

### 2.4 Password storage
- bcrypt 10-round hashes. Plain passwords never persisted.

---

## 3. Roles & Permissions

### 3.1 Role types
- `OWNER` — full control of the shop.
- `MANAGER` — full operational control of one branch (no shop-wide settings).
- `CASHIER` — narrow till-only role.
- `STAFF` — empty by default; owner picks perms.
- `CUSTOM` — owner-defined preset.

### 3.2 Default permission presets (auto-seeded for every new shop)
- **Owner** — all 38+ permission keys.
- **Branch Manager** — all permissions except `branch.manage`, `role.manage`, `settings.manage`, `partners.manage`.
- **Cashier** — dashboard view, invoice create/view, product view, customer add/edit/view, attendance.self, leave.request, service.create/view, stock.audit, partners.view, return.create/view.
- **Staff** — empty (owner picks).

### 3.3 Permission catalogue (full list)
- **Sales & Billing** — `invoice.create`, `invoice.view`, `invoice.void`, `exchange.create`, `exchange.view`, `return.create`, `return.view`, `usedphone.view`, `usedphone.create`, `usedphone.pay`.
- **Customers** — `customer.view`, `customer.create`, `customer.edit`.
- **Inventory** — `product.view`, `product.create`, `product.edit`, `product.delete`, `stock.audit`.
- **Service & Repair** — `service.create`, `service.view`, `service.edit`, `service.delete`.
- **Finance** — `expense.view`, `expense.create`, `income.view`, `income.create`, `supplier.view`, `supplier.manage`.
- **Team** — `staff.manage`, `role.manage`, `attendance.self`, `attendance.view_all`, `leave.request`, `leave.approve`.
- **Insights** — `dashboard.view`, `reports.view`.
- **Partners** — `partners.view`, `partners.manage`.
- **Shop settings** — `branch.manage`, `settings.manage`.

### 3.4 Custom roles
- Owner / Manager can create a brand-new role with a hand-picked permission set.
- Existing roles can be renamed and have their permissions edited (except seeded ones' type-locked behaviour).
- Roles can be deleted only when no users are assigned.
- "Permissions catalogue" endpoint feeds the role-builder UI grouped by category.

---

## 4. Multi-Branch Operations

### 4.1 Branches
- One shop ↔ many branches. Each branch has: name, short code (e.g. KCH01), address, phone, `isMain` flag, active flag.
- Per-shop unique branch codes.
- Cards show per-branch live stats: active staff count, invoices this month, sales this month, all-time invoice count, phones in stock, accessories units in stock.
- "Set as main" — promotes a branch and demotes others atomically.
- Soft-disable (active=false) for inactive locations; cannot disable the main branch.
- Hard-delete only when the branch has zero staff / invoices / stock / purchases / services attached.

### 4.2 Branch creation with login
- "Create a login for this branch" toggle on the branch form provisions a Branch Manager user in the same transaction (name, phone, password, optional email).
- The created user is bound to that branch via `primaryBranchId` and the shop's seeded **Branch Manager** role — they only see / act on data tagged to their branch.

### 4.3 "Enter branch" sessions (owner / manager switch)
- Branch cards are tappable for owners / managers — entering a branch sets a Riverpod `activeBranchProvider` persisted in SharedPreferences.
- The Dio client stamps every API call with the `X-Active-Branch: <branchId>` header.
- Server-side `loadMe()` helper validates the header (must be OWNER/MANAGER role + branch belongs to user's shop + active) and overrides `me.primaryBranchId` for that request — all create operations land in that branch.
- Visible "Branch session active" banner with **Exit branch** button on the Branches screen.
- Staff users cannot escape their assigned branch — the header is silently ignored for non-OWNER/MANAGER.

### 4.4 Per-branch numbering
- Invoice numbers are FY-scoped (April → March) **per branch**: `{BRANCH_CODE}/{FY}/{SEQ}`.
- Sales-return, used-phone-intake and service-job numbers follow the same per-branch + per-FY scheme via dedicated counter tables.

### 4.5 Branch-aware stock
- Phones are tracked by individual unit (IMEI / serial), each unit assigned to one branch.
- Non-serialised goods (accessories, SIMs, repair parts) tracked per-branch via `BranchStock`.
- Every stock movement records source branch.

---

## 5. Onboarding (New Shop)

- Multi-step animated onboarding screen for shops just created on the platform.
- Owner is auto-seeded by Platform Admin's onboard flow with: shop record, main branch, three default roles (Owner / Branch Manager / Staff), and the owner's own user account — all in one atomic transaction.
- App splash screen handles bootstrap: token check → me → onboarding/home routing.

---

## 6. Sales — New Bill (POS)

### 6.1 Two-pane responsive POS layout
- **Wide screens (≥1100px):** left pane = product browser, right pane = cart/customer/totals/payment.
- **Narrow screens:** stacks vertically.

### 6.2 Product browser (left pane)
- Live search by name, brand, IMEI, barcode.
- Category chips with live counts: All / Phones / Computers / Accessories / SIM / Repair / Other — colour-coded per category.
- Per-product card shows: category icon, name, SKU, brand · model, price (retail or wholesale based on tier), warranty chip, in-stock pill, "Out of stock" warning.
- Hover effect on Windows.
- Auto-loads the shop's catalogue on screen open.

### 6.3 Cart (right pane)
- Per-line: product name, IMEI/serial chip (for phones), warranty chip, qty stepper (non-serialised) or fixed-1 (phones), editable price, editable line discount, live line total + tax.
- Tax is per-product GST rate, split CGST/SGST automatically.
- Bill-level discount and round-off (signed).
- Live total updates with every keystroke.
- Empty-cart message guides the user.

### 6.4 Phone unit picker
- For serialised products, tapping the product opens a dialog listing every available unit with IMEI, storage, colour, condition.
- Prevents adding the same unit twice.

### 6.5 Price tiers
- Toggle between **Retail** and **Wholesale** prices.
- Wholesale tier shows the retail price as a comparison.
- Switching tier updates all cart-line prices (without losing line state).

### 6.6 Customer attachment
- Existing customer search dialog (live, debounced, branded picker).
- Walk-in mode: enter name + phone for the bill without saving as a customer.
- Save-as-customer toggle promotes a walk-in to a permanent customer record.
- Anonymous "walk-in customer" mode for fully anonymous sales.

### 6.7 Payment
- Modes: `CASH` · `UPI` · `CARD` · `BANK_TRANSFER` · `CREDIT` · `MIXED` — colour-coded chips.
- Amount paid (defaults to bill total if blank).
- Payment reference (UPI txn ID / card last-4).
- Optional notes that appear on the printed bill.

### 6.8 Save vs Save & Print
- **Save** → success dialog with invoice number + status, "Start new bill" CTA.
- **Save & Print** → opens print preview pre-filled with shop's saved size + template.
- Both reset the cart on success.
- Sticky bottom action bar with live "X items · Y qty · ₹total".

### 6.9 Atomic invoice creation
- Server uses a Prisma transaction that:
  - allocates the next per-branch FY sequence,
  - validates products/units belong to the shop,
  - creates `Invoice` + `InvoiceLine` rows,
  - records the `Payment`,
  - decrements `BranchStock` or marks `PhoneItem.SOLD`,
  - emits `StockMovement` audit rows,
  - all in one transaction so partial state never persists.

---

## 7. Invoices

### 7.1 Invoice list
- Filter / search by invoice number, customer, date range, branch.
- Status chips: `DRAFT` · `PAID` · `PARTIAL` · `CREDIT` · `CANCELLED`.

### 7.2 Invoice detail
- Full breakdown: header, customer, line items with IMEI, payments, GST split, totals.
- Reprint at any time using the shop's saved print template.
- Get-raw endpoint for the print preview.

### 7.3 Invoice printing
- 5 paper sizes: `THERMAL_58` · `THERMAL_80` · `A5` · `A4`.
- 5 templates:
  - **CLASSIC** — register feel, monospace.
  - **MODERN_COMPACT** — sans-serif, gradient header band.
  - **MINIMAL_MONO** — pure monospace, fastest thermal.
  - **PREMIUM_BRANDED** — logo header + footer, A4-friendly.
  - **DETAILED_GST** — full GST table, B2B-ready.
- Shop-wide receipt footer line (e.g. "Thank you. Goods once sold are not returnable.").
- Live print preview screen, switch size/template before printing.
- Uses `printing` package for native Windows / Android printing.

---

## 8. Exchange (Phone Exchange)

- Customer trades in an old phone + cash for a new phone.
- Same-bill flow: pick the new product line(s) + intake the used phone (IMEI, model, condition) + set the trade-in value.
- **Refund-to-customer** scenario (used > new): triggers the `LedgerConfirmDialog` warning — admin chooses whether to log the customer refund as an Expense; if yes the Exchange row links to the auto-created Expense via `refundExpenseId`.
- Trade-in phone enters used-phone inventory automatically; new phone leaves stock.
- All operations atomic in one DB transaction.
- Dedicated list view + filters.

---

## 9. Sales Returns / Refunds

- Pick an existing invoice → choose lines / quantities to return.
- Reason enum: `DEFECTIVE` · `WRONG_ITEM` · `CUSTOMER_CHANGED_MIND` · `OTHER`.
- Returns restore stock (phone unit → IN_STOCK; accessories → BranchStock + 1).
- Refund amount + payment mode tracked.
- **Refund auto-Expense**: dialog asks "log this refund as an Expense?" — when confirmed, links via `SalesReturn.refundExpenseId`.
- Return numbers per branch + per FY.
- List view + detail view + per-invoice return history.

---

## 10. Used-Phone Buy (Second-Hand Intake)

### 10.1 Intake terms
- `OUTRIGHT` — pay seller in full now.
- `CONSIGNMENT` — agreed price, pay only after we resell.
- `DEPOSIT_THEN_BALANCE` — pay deposit now, balance later.

### 10.2 Intake fields
- Seller name + phone, IMEI/serial, brand, model, condition (`NEW`/`LIKE_NEW`/`GOOD`/`FAIR`/`POOR`), agreed price, deposit (if applicable), notes.
- Auto-creates a `PhoneItem` row in `IN_STOCK` with `condition: USED`.
- Status enum: `OPEN` · `PARTIALLY_PAID` · `SETTLED` · `CANCELLED`.

### 10.3 Payments to seller
- Record payment(s) against the intake — mode + reference + notes.
- "Record as Expense?" confirmation dialog — when yes, the payment row links to the auto-created Expense via `UsedPhonePayment.expenseId`.

### 10.4 Listing & filtering
- Open intakes / settled list, filter by branch + date.

---

## 11. Inventory & Stock

### 11.1 Product types
- Categories: `PHONE` · `COMPUTER` · `ACCESSORY` · `SIM` · `REPAIR_SERVICE` · `OTHER`.
- Two stock-tracking modes:
  - **Serialised** — every unit (phone / laptop) tracked by individual IMEI/serial in `PhoneItem`.
  - **Non-serialised** — quantity-based per branch in `BranchStock`.

### 11.2 Product fields
- SKU, name, brand, model, category, barcode, HSN code, retail price, wholesale price, GST tax rate %, warranty months, condition (`NEW`/`USED`).
- Per-product photo (optional).
- Active/inactive toggle.

### 11.3 Stock movements
- Every quantity change emits a `StockMovement` audit row.
- Types: `INTAKE` · `SALE` · `RETURN` · `TRANSFER` · `ADJUSTMENT` · `EXCHANGE_IN` · `EXCHANGE_OUT` · `WRITE_OFF`.
- Each movement records: branch, user, reference (invoice / purchase / etc.), quantity delta, timestamp.

### 11.4 Stock screen UX
- Search + category filter.
- Card view with stock level per branch.
- Add product dialog with inline form.
- Edit / delete via product detail screen.
- Barcode field used by POS scan flow.

### 11.5 Phone inventory specifics
- Per-unit list view: IMEI1, IMEI2, serial, colour, storage GB, RAM GB, condition.
- Status tracking: `IN_STOCK` · `RESERVED` · `SOLD` · `RETURNED` · `LOST` · `DAMAGED`.
- "Get units" endpoint feeds the POS unit picker.

### 11.6 Multi-branch stock viewing
- Stock screen scoped to active branch when an owner enters a branch session.

---

## 12. Stock Audit (Physical Count)

- Daily / on-demand physical count workflow.
- Audit lifecycle: open → mark each unit `PRESENT` / `MISSING` / `DAMAGED` / `EXTRA_FOUND` → close.
- Recordable per-item: marker user, marked-at timestamp, notes.
- Discrepancies generate `StockMovement` adjustments on close.
- Today's audit endpoint auto-resolves the user's branch.
- Audit history view.

---

## 13. Customers

- Customer list with search + create.
- Per-customer record: name, phone, email, GSTIN, city, address, notes.
- Customer detail shows: invoice history, total spent, last purchase, contact details.
- Inline edit.
- Used by POS as the customer picker.

---

## 14. Service & Repair Jobs

### 14.1 Service intake
- Device type: `PHONE` · `COMPUTER` · `OTHER`.
- Customer (existing or walk-in), device brand, model, IMEI/serial, reported issue, accessories handed over, estimated cost, advance paid, expected delivery date.
- Auto-numbered: `SVC/{BRANCH}/{FY}/{SEQ}`.
- Status flow: `RECEIVED` → `DIAGNOSED` → `IN_PROGRESS` → `READY` → `DELIVERED` (or `CANCELLED` / `RETURNED_UNFIXED`).

### 14.2 Service tracking
- Assignable to a specific technician.
- Notes / diagnostic feedback.
- Final cost vs estimate, payment mode, payment reference.
- Delivery confirmation timestamp.

### 14.3 Service list & filters
- Filter by status / technician / customer / date range.

---

## 15. Suppliers & Purchases

### 15.1 Suppliers
- Per-shop supplier records: name, contact name, phone, email, address, city, GSTIN, category, notes, opening balance.
- Active/inactive toggle.

### 15.2 Supplier ledger
- Live per-supplier ledger of: opening balance + every purchase + every payment + running balance.
- Aggregated totals: purchase count, total purchased, total paid, opening balance, current balance.

### 15.3 Purchase entry
- Multi-line purchase: description, qty, unit cost, optional product link, line notes.
- Header: supplier, supplier invoice no, supplier invoice date, tax amount, discount, amount paid now, payment mode, notes.
- Atomic: creates `Purchase` + `PurchaseItem` rows + optional `SupplierPayment` for the advance.
- **"Log this advance as an Expense?"** — confirmation dialog; when yes, the Purchase row links to the auto-Expense via `advanceExpenseId` and the SupplierPayment links via `expenseId`.

### 15.4 Standalone supplier payments
- Outside a purchase, you can record a payment against a supplier (or a specific past purchase).
- Same auto-Expense confirmation flow.

---

## 16. Expenses

- Per-shop expense ledger: category, amount, payment mode, note, branch, recorded-by user, spent-at date.
- Categories suggested: Rent, Salary, Utilities, Purchase, Marketing, Travel, Office, Other.
- List with search + date filter + category filter.
- Aggregated totals.
- Expenses created automatically by the **auto-Expense** flows from supplier payments / used-phone payouts / sales-return refunds / exchange refunds / staff salary payments.

---

## 17. Income

- Per-shop "non-sale" income ledger: category, amount, payment mode, note, branch, recorded-by user, received-at date.
- Examples: rebates, scrap sales, interest, miscellaneous receipts.
- Same auto-Income confirmation flow can be wired in (LedgerKind.income variant of the shared dialog).

---

## 18. Money Entries (Unified Finance)

- Combined view of expenses + incomes with timeline display.
- Summary cards: total in, total out, net.
- Quick-add modals.
- Filter by category, payment mode, date.

---

## 19. Reports & Insights

### 19.1 Summary report
- Periods: `today` · `7d` · `30d` · `mtd` · `ytd`.
- Aggregates:
  - Sales: count, total, average, subtotal, discount, CGST, SGST, IGST, amount paid.
  - Expenses: count, total.
  - Income: count, total.
  - **Outstanding (credit / partial)** receivables.
  - **Supplier balances** payable.
  - Net profit estimate.

### 19.2 Sales-by-day chart
- Daily revenue + invoice count over the chosen period — fl_chart line graph.

### 19.3 Top products
- Top 10 by revenue + units in the chosen period.

### 19.4 Branch comparison
- Side-by-side branch metrics (driven by `/branches` aggregates).

---

## 20. Dashboard (Home)

- Quick at-a-glance KPIs: today's sales, this-month sales, outstanding receivables, low stock alert tiles.
- Recent invoices, recent expenses.
- Shortcut tiles to common actions: New Bill, Add Customer, Record Expense, View Stock.
- Branch chip in the header (shows active branch if owner has entered one).

---

## 21. Staff & Salary

### 21.1 Staff register
- Per-staff record: name, phone, email, role, primary branch, joined-on date, monthly salary, working hours per day.
- Linked to a `User` row (login credentials).
- Active/inactive toggle.

### 21.2 Salary tracking
- Per-month "this month" stats on each staff card: hours worked, salary paid, period (e.g. "2026-04").
- Salary payment history per staff.
- Modes: `CASH` · `UPI` · `BANK_TRANSFER` · `CHEQUE` · `OTHER`.
- **Auto-Expense on salary payment**: confirmation dialog; when yes, `SalaryPayment.expenseId` links the salary payment to the created Expense (category="Salary").

### 21.3 Permissions
- Only users with `staff.manage` can hire / pay / disable.

---

## 22. Attendance

### 22.1 Daily reset
- Day boundary uses **device-local date** (sent to server as `YYYY-MM-DD`), with **IST fallback** server-side — so the day rolls over at India local midnight, not UTC midnight.
- Each (user, date) is a unique row — no double check-ins, no day collisions.

### 22.2 Self check-in / check-out
- Big gradient card with live ticking clock.
- Status pills: Check-in time / Check-out time.
- "Working" live duration counter (HH:MM:SS) once checked in.
- "Today's hours" summary once checked out.
- "Today's shift completed 🎉" final state.
- Optional GPS coordinates (lat/lng) captured on check-in/out.
- Cross-midnight safety: check-out at 12:05 AM still finds the open shift from 11:55 PM.

### 22.3 History
- Last 30 days by default, or any picked date range (`showDateRangePicker`).
- Shows date, day-of-week, check-in time, check-out time, total hours.
- Reset-range button to return to default 30-day view.

### 22.4 Owner / Manager view
- "All staff attendance" card listing every employee's recent check-in/out.
- Same date-range picker.
- Refresh button.
- Filter by user (server supports `?userId=`).

---

## 23. Leave Requests

- Staff submit leave: type (`SICK` · `CASUAL` · `EARNED` · `UNPAID`), from-date, to-date, reason.
- Status: `PENDING` · `APPROVED` · `REJECTED`.
- Manager / Owner review screen with approve / reject.
- Permission split: `leave.request` (staff) vs `leave.approve` (manager).
- History view per staff.

---

## 24. Partners (Cross-shop Stock Visibility)

- Two-shop partner network: shop A can request to view shop B's available stock (and vice-versa).
- `PartnerStatus`: `PENDING` · `APPROVED` · `REVOKED` · `REJECTED`.
- Mutual approval flow: requester proposes, partner approves.
- Revocation by either side.
- Read-only stock view of the partner shop — no price exposure unless mutually granted.
- Useful for finding a phone you don't carry but a friendly nearby shop does.

---

## 25. Shop Settings

### 25.1 Shop profile
- Name, GSTIN, owner contact, address (line / city / state / pincode), shop type.
- Logo upload (PNG/JPG, stored under `/uploads/shop-logos/`, served as `/uploads/...`).

### 25.2 Print setup
- Choose paper size (`THERMAL_58` / `THERMAL_80` / `A5` / `A4`).
- Choose template (`CLASSIC` / `MODERN_COMPACT` / `MINIMAL_MONO` / `PREMIUM_BRANDED` / `DETAILED_GST`).
- Receipt footer line (free text).
- Live preview using a sample invoice.

### 25.3 Subscription view
- Read-only status + valid-until date.

---

## 26. Auto-Ledger (Cash-Flow Confirmations)

A **shared `LedgerConfirmDialog`** intercepts every cash-out (and optionally cash-in) event, asking the admin "Should this be logged in the books?" before posting.

| Source | Auto-Expense link field |
|---|---|
| Exchange refund to customer | `Exchange.refundExpenseId` |
| Sales-return refund | `SalesReturn.refundExpenseId` |
| Used-phone payout to seller | `UsedPhonePayment.expenseId` |
| Salary payment | `SalaryPayment.expenseId` |
| Purchase advance | `Purchase.advanceExpenseId` |
| Standalone supplier payment | `SupplierPayment.expenseId` |

- `LedgerKind.expense` — red/orange gradient header.
- `LedgerKind.income` — green/cyan gradient header (variant available for income flows).
- All linked Expenses / Incomes are deletable independently — DB constraints set the FK to NULL on delete (no orphan corruption).

---

## 27. Print Engine (Receipts & Invoices)

- Pure-Dart `pdf` rendering, runs natively on Windows + Android with no system dependency.
- Live preview screen with size + template switcher.
- Sends to: native print dialog, "Save as PDF", or share/email on mobile.
- Receipt content: shop logo, name, GSTIN, address; invoice number + date; customer block; line items with IMEI/warranty; CGST/SGST/IGST split; totals; payment mode; receipt footer.
- Optimised thermal output: monospaced columns auto-fit 58 / 80 mm width.

---

## 28. Super Admin (Platform Management)

### 28.1 Platform users
- `SUPER_ADMIN` — root; can do everything below.
- `PLATFORM_ADMIN` — onboard / manage shops, view platform stats.

### 28.2 Onboard a new shop
- Single form creates: Shop record, main Branch, Owner role, Branch Manager role, Staff role, Owner user — all in one transaction.
- Auto-generates IDs (ULID) and seeds permission presets.
- Records `onboardedById` on the Shop.

### 28.3 Shops management
- List all shops with search + status filter.
- Per-shop card: logo, name, owner contact, city, subscription status, created date.
- Edit shop info / change status / extend subscription / suspend / cancel.
- Logo upload from platform side.

### 28.4 Platform dashboard
- Total shops · trial · active · suspended · cancelled counts.
- 6 most recent shops.

### 28.5 Platform admin management
- Create / list / update / disable other Platform Admins (Super Admin only).
- Set passwords.

### 28.6 Platform settings
- Tunables stored in `PlatformSettings` model.

---

## 29. Audit & Sync

- `SyncLog` model captures every important create/update for offline-sync hooks (foundation for future offline mode).
- Every business event (invoice, exchange, return, intake, service, salary payment, etc.) records timestamp + recorder user.
- Stock movements form an immutable audit chain over inventory.

---

## 30. Mobile / Desktop Client UX

### 30.1 Cross-platform
- Single codebase: Windows desktop POS (primary) + Android (mobile fallback).
- Per-platform base URL resolution: `localhost` for Windows/web, `10.0.2.2` for Android emulator, custom `--dart-define=API_URL=…` for physical devices on LAN.

### 30.2 Theming
- Vybix dark/light palette with branded colours (`VybixColors.primary` indigo, accent magenta).
- Custom-painted logo (no asset dependency for the splash).
- Gradient surfaces on key cards (Cart header, TOTAL banner, branch summary, attendance day card).
- Category-coloured chips throughout.

### 30.3 State management
- **Riverpod 3** with `Notifier` / `NotifierProvider` / `FutureProvider`.
- Persistent state (auth tokens, active branch) via `SharedPreferences`.
- Reactive Dio interceptors for auth refresh + active-branch header.

### 30.4 Networking
- Dio with auto-retry on 401 (refresh-token rotation).
- Validates only `< 500` so 4xx errors come back as data, not exceptions.
- File uploads via multipart (logos).

### 30.5 Forms & inputs
- Owned-controller pattern for numeric fields (no remount on keystroke).
- Debounced search controllers (typically 240–260 ms).
- Date / date-range pickers with branded theming.
- Proper Indian rupee formatting (`NumberFormat.currency(locale: 'en_IN', symbol: '₹')`).

---

## 31. Data Models (Schema Snapshot)

**Platform layer**
- `PlatformSettings`, `PlatformUser`.

**Shop core**
- `Shop`, `Branch`, `Role`, `User`.

**Inventory**
- `Product`, `PhoneItem`, `BranchStock`, `StockMovement`, `StockAudit`, `StockAuditItem`.

**Sales**
- `Customer`, `Invoice`, `InvoiceLine`, `Payment`, `InvoiceCounter`.
- `SalesReturn`, `SalesReturnItem`.
- `Exchange`.
- `UsedPhoneIntake`, `UsedPhonePayment`.

**Finance**
- `Expense`, `Income`.
- `Supplier`, `Purchase`, `PurchaseItem`, `SupplierPayment`.

**HR**
- `Attendance`, `LeaveRequest`, `SalaryPayment`.

**Service**
- `ServiceJob`, `ServiceCounter`.

**Network**
- `PartnerLink`.

**Infrastructure**
- `RefreshToken`, `SyncLog`.

---

## 32. Server API Surface (Endpoint Map)

### 32.1 Authentication
- `POST /auth/login` · `POST /auth/refresh` · `POST /auth/logout`.
- `GET /me`.

### 32.2 Branches
- `GET /branches` · `POST /branches` (with optional `admin: {…}` to provision a login) · `PATCH /branches/:id` · `POST /branches/:id/set-main` · `DELETE /branches/:id`.

### 32.3 Products & stock
- `GET /products` · `GET /products/:id` · `GET /products/:id/units` · `POST /products` · `PATCH /products/:id` · `POST /products/:id/photo` · `PATCH /products/:id/units/:unitId` · `POST /products/:id/units/intake`.

### 32.4 Customers
- `GET /customers` · `GET /customers/:id` · `POST /customers` · `PATCH /customers/:id`.

### 32.5 Invoices & POS
- `POST /invoices` · `GET /invoices` · `GET /invoices/:id`.

### 32.6 Exchanges
- `POST /exchanges` · `GET /exchanges` · `GET /exchanges/:id`.

### 32.7 Sales returns
- `POST /sales-returns` · `GET /sales-returns` · `GET /sales-returns/:id` · `GET /invoices/:id/returns` · `GET /sales-returns/eligible-for/:invoiceId`.

### 32.8 Used-phone intake
- `POST /used-intakes` · `POST /used-intakes/:id/pay` · `POST /used-intakes/:id/cancel` · `GET /used-intakes` · `GET /used-intakes/:id`.

### 32.9 Suppliers & purchases
- `GET /suppliers` · `POST /suppliers` · `PATCH /suppliers/:id` · `GET /suppliers/:id/ledger` · `POST /purchases` · `POST /supplier-payments`.

### 32.10 Expenses & incomes
- `GET /expenses` · `POST /expenses` · `DELETE /expenses/:id`.
- `GET /incomes` · `POST /incomes` · `DELETE /incomes/:id`.

### 32.11 Staff & salary
- `GET /staff` · `POST /staff` · `PATCH /staff/:id` · `GET /staff/:id/salary-payments` · `POST /staff/:id/salary-payments` · `GET /roles`.

### 32.12 Roles
- `GET /roles` · `POST /roles` · `PATCH /roles/:id` · `DELETE /roles/:id` · `GET /permissions-catalog`.

### 32.13 Attendance
- `POST /attendance/check-in` · `POST /attendance/check-out` · `GET /attendance/me/today` · `GET /attendance/me` · `GET /attendance` (owner).

### 32.14 Leaves
- `POST /leaves` (staff request) · `GET /leaves/me` · `POST /leaves/:id/decision` (approve/reject) · `GET /leaves` (owner) · `PATCH /leaves/:id`.

### 32.15 Services
- `POST /services` · `GET /services` · `GET /services/:id` · `PATCH /services/:id`.

### 32.16 Stock audits
- `GET /stock-audits/today` · `POST /stock-audits` · `PATCH /stock-audits/:id` · `POST /stock-audits/:id/items/:itemId/mark` · `POST /stock-audits/:id/close` · `POST /stock-audits/:id/reopen` · `GET /stock-audits`.

### 32.17 Partners
- `GET /partners` · `POST /partners/request` · `GET /partners/incoming` · `GET /partners/outgoing` · `PATCH /partners/:id/approve` · `PATCH /partners/:id/reject` · `PATCH /partners/:id/revoke` · `GET /partners/:id/stock`.

### 32.18 Shop settings
- `PATCH /shop` · `POST /shop/logo` · `GET /shop/me` · `PATCH /shop/print-setup` · `POST /shop/preview-receipt`.

### 32.19 Reports
- `GET /reports/summary` · `GET /reports/sales-by-day` · `GET /reports/top-products`.

### 32.20 Platform (Super Admin)
- `GET /platform/stats` · `GET /platform/shops` · `POST /platform/shops` · `POST /platform/shops/:id/logo` · `GET /platform/shops/:id` · `POST /platform/shops/:id/status` · `PATCH /platform/shops/:id` · `GET /platform/admins` · `PUT /platform/admins/:id` · `PATCH /platform/admins/:id` · `POST /platform/admins` · `PATCH /platform/admins/:id/password`.

---

## 33. Quality & DevOps

- **TypeScript strict** on the server (zero `any` in route handlers, full Prisma typing).
- **Flutter analyze clean** (no errors / no warnings) on every shipped state.
- E2E test suite: 129 / 129 passing on critical flows (POS → invoice → payment → return → exchange → intake → reports).
- Atomic Prisma transactions wrap every multi-row business event.
- Helmet + rate-limit + CORS hardening on the API.
- Migrations versioned in `server/prisma/migrations/` — never drop-and-recreate in prod.
- Docker-compose for local Postgres 16.

---

## 34. Localisation & Domain Specifics

- **Indian financial year**: April 1 → March 31. Every per-FY counter (invoices, returns, intakes, services) honours this.
- **GST**: per-product tax rate; CGST + SGST split for intra-state, IGST field reserved for inter-state.
- **HSN codes** on every product for GST compliance.
- **GSTIN** on shop, customer, supplier records.
- **₹ formatting** with Indian digit grouping (`en_IN` locale) everywhere.
- **IST timezone** (UTC+5:30) day boundary for attendance.

---

## 35. UX Polish Highlights

- Branded splash screen with custom-painted logo (no asset).
- Smooth dialog transitions; barrierDismissible disabled on critical forms.
- Snackbars with floating behaviour + colour-coded by intent.
- Hover effects on Windows.
- Tabbed dialogs (e.g. customer picker: "Search existing" / "Walk-in").
- Live debounced search everywhere (240–260 ms).
- Confirmation dialogs for destructive actions (delete branch, delete role, void invoice).
- Empty-state illustrations on every list (cart, products, customers, attendance, etc.).
- "Touch to enter this branch" affordance on branch cards.
- Active-branch banner persists across screens once a branch session is entered.
