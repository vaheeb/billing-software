# Vybix Smart Invoice — Pricing v1.0

> Internal pricing spec. Source of truth for the in-app pricing screen,
> the public landing page, server-side plan gates, and onboarding.
> Refined from the original draft on 2026-04-29 — annual math fixed,
> user/branch caps locked in, WhatsApp overlap resolved.

---

## TL;DR

| Plan | Monthly | Annual | Annual saves | Cap |
|---|---|---|---|---|
| **Growth** ⭐ Most Popular | ₹299 | ₹2,499 | ₹1,089 (30%) | 2 users · 1 branch |
| **Business** 🔥 Best Value | ₹699 | ₹6,099 | ₹2,289 (27%) | 5 users · 3 branches |
| **Enterprise** | ₹1,399 | ₹11,749 | ₹5,039 (30%) | Unlimited |

WhatsApp add-on (separate, on top of any plan):
| Tier | Monthly | Annual |
|---|---|---|
| (Bundled with Business+) — Invoices, payment + service updates | — | — |
| Pro — Alerts, reminders, automation | ₹249 | ₹2,199 |
| Advanced — Campaigns, segmentation, analytics | ₹499 | ₹4,499 |

---

## 1. Plan tiers

### 🔵 Growth — ₹299 / month · ₹2,499 / year *(save ₹1,089 — 30% off)*

> **Best for** small mobile / computer shops getting their billing online for the first time.

**Caps**
- 2 users
- 1 branch

**Includes**
- Cloud sync + nightly backups
- Windows desktop POS + Android app
- Customer management
- Basic reports (sales, invoices, this-month)
- Invoice sharing — PDF · WhatsApp link · Save to disk
- **Barcode system** — save + print product barcodes
- **Printer auto-routing** — pick your default + thermal printer once
- **GST module** — full CGST/SGST/IGST + master GST switch
- 14-day free trial → continue on Growth or upgrade

**Designed to convert the trial** — every screen the customer
touches in the first 14 days is in Growth so the upgrade decision
is purely about scale, not features.

---

### 🟣 Business — ₹699 / month · ₹6,099 / year *(save ₹2,289 — 27% off)*

> **Best for** serious shop owners who need to control staff, suppliers, repairs and analytics.

**Caps**
- 5 users
- 3 branches

**Includes everything in Growth, plus:**

**Team & operations**
- Multi-user + custom roles (40+ permissions)
- Staff activity tracking + per-staff filters
- Attendance + salary payment management
- Suppliers & purchase orders
- Service & repair module (full lifecycle — receive → deliver)
- Used phone intake (3 settlement modes)

**🔥 Smart alerts** *(your fraud-prevention layer)*
- Unusual discount alerts (configurable %)
- Invoice deletion / void tracking with mandatory reason
- Stock mismatch alerts after audits
- Activity log per staff with severity filters

**📊 Advanced analytics**
- Top profit products (margin-based, not just revenue)
- Dead stock alerts (30/60/90 day idle)
- High return products (defect detection)
- Most valuable customers
- Daily profit summary banner — auto-shows on dashboard each morning

**📲 WhatsApp messaging — Basic bundled FREE**
- Invoice send to customers
- Payment received confirmations
- Service status updates (received → in repair → ready → delivered)
- Owner alerts (unusual discount / void / stock mismatch land in your phone)

> **Why Basic WhatsApp is in Business, not an add-on:** the alerts above
> are useless without delivery. Bundling them removes a friction point
> that would otherwise kill the upsell.

---

### 🔴 Enterprise — ₹1,399 / month · ₹11,749 / year *(save ₹5,039 — 30% off)*

> **Best for** multi-branch chains, franchises, and businesses scaling beyond 3 locations.

**Caps**
- Unlimited users
- Unlimited branches

**Includes everything in Business, plus:**

**Multi-branch operations**
- Central dashboard — every branch's numbers in one view
- Branch comparison reports
- Stock transfer between branches
- Owner switches into any branch with one tap; staff stay locked to theirs

**📲 WhatsApp Pro bundled**
- Auto payment reminders (cron job, daily)
- Daily profit digest to owner's WhatsApp
- All Pro alerts + reminders + automation

**🔐 Advanced control**
- Full audit logs (every event, exportable)
- 38+ permission keys for fine-grained roles
- Owner protection layer (configurable thresholds)
- Priority support — same-day response, named contact

---

## 2. WhatsApp add-on (separate billing)

Sits **on top** of any plan. Charge per shop, per month. Clear menu:

### 🟡 Basic — included **FREE** with Business + Enterprise

For shops on the **Growth** plan who want WhatsApp:
- ₹99 / month · ₹999 / year (save ₹189 — 16%)
- Invoice send, payment confirmations, service updates

### 🟠 Pro — ₹249 / month · ₹2,199 / year *(save ₹789 — 26%)*

Bundled FREE with Enterprise. Available as upgrade on Business / Growth.
- Everything in Basic +
- Owner alerts via WhatsApp (unusual discount, void, stock mismatch)
- Daily profit digest
- Auto payment reminders for credit invoices

### 🔴 Advanced — ₹499 / month · ₹4,499 / year *(save ₹1,489 — 25%)*

Available on top of any plan.
- Everything in Pro +
- Marketing campaign sender
- Customer segmentation (all / recent buyers / lapsed)
- Custom template builder
- Per-shop usage analytics

> **Per-message cost note:** Meta charges Vybix per WhatsApp conversation
> (~₹0.30–₹0.80 in India depending on category). The above prices include
> a fair-use envelope (~500 / 1,500 / 5,000 conversations per month for
> Basic / Pro / Advanced). Excess conversations: ₹0.50 each, billed
> monthly. Owners see their usage in Settings → WhatsApp.

---

## 3. Pricing-page UI tweaks (already agreed)

These appear on the in-app pricing screen + the public landing page.

| Tweak | Where | Copy |
|---|---|---|
| ⭐ "Most Popular" badge | Growth tier card header | indigo gradient |
| 🔥 "Best Value" badge | Business tier card header | green gradient |
| Annual savings caption | Below each yearly price | *"3 months free on yearly plan"* (works after the fix above) |
| Urgency line | Top of pricing page | *"Early-user pricing — locks in your monthly rate forever, even if we raise prices later."* |
| Trust line | Bottom of pricing page | **Hold for 30 days post-launch.** Then: *"Trusted by 200+ mobile & computer shops in Kerala."* — ONLY when the count is real. |

> **The hook line — top of the pricing page in 32px:**
>
> *"Stop staff fraud. Spot dead stock. Automate WhatsApp. ₹299/month."*
>
> Three concrete promises + the price. Lead with this; the tier
> grid comes second.

---

## 4. Trial + downgrade behavior

**Trial (already implemented):**
- 14 days from shop onboarding
- Full Growth feature set during trial
- Day 11 — red banner + popup on app launch
- Day 15 — full-screen "Trial ended" block, sign-out + Upgrade CTA only

**Downgrade rules** (if a customer cancels Business → Growth):
- Hard cap kicks in: **3rd / 4th / 5th user are read-only** until the customer either deletes them or upgrades back.
- Branches 2 & 3 become read-only (existing data preserved, no new bills can land in them).
- Smart alerts + advanced analytics screens show "Upgrade to Business" overlays.
- WhatsApp Basic bundled features stop working — invoice sends fall back to "Save PDF + Share" (already supported).

**Currency:** ₹ INR only at v1. Multi-currency is a v2 conversation if we ever sell outside India.

---

## 5. Plan-gating cheat sheet (for engineering)

When Phase 1 is built, server-side gates check `Shop.plan` and the
following matrix:

| Feature | Growth | Business | Enterprise |
|---|---|---|---|
| New Bill / Invoices | ✓ | ✓ | ✓ |
| Customers | ✓ | ✓ | ✓ |
| Stock + Barcode | ✓ | ✓ | ✓ |
| Printer auto-routing | ✓ | ✓ | ✓ |
| GST module | ✓ | ✓ | ✓ |
| Reports — basic | ✓ | ✓ | ✓ |
| Add 2nd branch | 🔒 | ✓ (up to 3) | ✓ (unlimited) |
| Add 3rd user | 🔒 | ✓ (up to 5) | ✓ (unlimited) |
| Service & Repair | 🔒 | ✓ | ✓ |
| Suppliers & Purchases | 🔒 | ✓ | ✓ |
| Used phone intake | 🔒 | ✓ | ✓ |
| Attendance + Salary | 🔒 | ✓ | ✓ |
| Smart alerts (4) | 🔒 | ✓ | ✓ |
| Advanced analytics (5) | 🔒 | ✓ | ✓ |
| WhatsApp Basic | (add-on ₹99) | ✓ free | ✓ free |
| WhatsApp Pro | (add-on ₹249) | (add-on ₹249) | ✓ free |
| WhatsApp Advanced | (add-on ₹499) | (add-on ₹499) | (add-on ₹499) |
| Stock transfer between branches | 🔒 | 🔒 | ✓ |
| Central dashboard | 🔒 | 🔒 | ✓ |
| Branch comparison | 🔒 | 🔒 | ✓ |
| Roles editor (custom permissions) | 🔒 | ✓ | ✓ |
| Audit log full export | 🔒 | 🔒 | ✓ |
| Priority support | 🔒 | 🔒 | ✓ |

🔒 = locked tile in the UI with an upgrade CTA tooltip; server returns
`HTTP 402 PAYMENT_REQUIRED` if hit by API.

---

## 6. Open questions — decided

- [x] **Razorpay self-serve, no manual fallback.** Razorpay account is
  in submission; expected approval in **2–3 working days**.
- [x] **Refund window: 3 days** from purchase date. After that, no
  refunds. Customer-facing copy: *"Full refund within 3 days of
  payment."*
- [x] **Upgrade anytime, pro-rata.** When a customer upgrades mid-cycle:
  - Calculate **unused balance** of the current plan: `currentPlanDailyRate × daysRemaining`.
  - Apply that as a **credit** against the new plan's price.
  - Charge the customer the **difference** (or refund nothing if downgrading — credit applies to the next renewal).
  - Reset the billing cycle to start the day of upgrade.
- [x] **Buy-up packs:** deferred to v2 — keep the three tiers clean
  for now.

### Pro-rata math — worked example

Customer is on **Growth monthly (₹299/month)**, paid 10 days ago.
On day 11 of the cycle they decide to upgrade to **Business monthly (₹699/month)**.

```
Days remaining on Growth   : 30 - 10 = 20 days
Growth daily rate          : ₹299 / 30 = ₹9.97 / day
Unused credit              : 20 × ₹9.97 = ₹199.33
                                            ─────────
New Business charge        : ₹699 − ₹199.33 = ₹499.67
Razorpay charges this once. New billing cycle starts today.
```

**Annual upgrade — same logic:**
Customer on **Growth annual (₹2,499 paid 60 days ago)** upgrades to
**Business annual (₹6,099)**:

```
Days remaining on Growth annual  : 365 - 60 = 305 days
Growth daily rate (annual)       : ₹2,499 / 365 = ₹6.85 / day
Unused credit                    : 305 × ₹6.85 = ₹2,088.49
                                                   ─────────
New Business charge              : ₹6,099 − ₹2,088.49 = ₹4,010.51
```

**Downgrade rule:** If Business → Growth mid-cycle, the unused-credit
**stays on the account** and is auto-applied to the next Growth
renewal. We never refund cash on downgrade — keeps the customer
locked in for at least one more cycle.

---

## 7. What changed from the original draft

| Item | Was | Now | Why |
|---|---|---|---|
| Annual saving on Business | 22.5% | **27%** | Was less than Growth's 30% — backwards |
| Annual saving on Enterprise | 16.6% | **30%** | Was punishing the largest commitment |
| Business user cap | "Multi-user" | **5 users** | Concrete number drives upgrade math |
| Business branch cap | not stated | **3 branches** | Forces the 4th-branch shop to Enterprise |
| Enterprise user cap | "Unlimited" | "Unlimited" *(unchanged)* | ✓ |
| WhatsApp Basic | overlapping ₹99 add-on | **bundled FREE with Business+** | Removes "do I need to buy this twice" friction |
| WhatsApp Basic add-on price | ₹99/mo | ₹99/mo *(kept for Growth shops only)* | They want WhatsApp without paying for Business |
| GST module placement | Growth | **Growth (kept)** | Wow factor in trial — converts faster |
| Annual savings caption | *"2 months free"* | *"3 months free"* | Truthful with corrected math (27–30% off) |
| Trust line | *"Used by mobile & computer shops across India"* | **Held for 30 days post-launch** | Empty social proof erodes trust |

---

## 8. Build path

Razorpay approval is 2–3 days out, so we split this into two phases
that can ship independently:

### Phase 1A — Plans + gates + pricing UI *(can ship now, ~half day)*

Doesn't need Razorpay at all. Super Admin manually flips a shop's plan
from the existing Shops list while we wait for Razorpay creds.

1. **Schema** — `Shop.plan` enum (`GROWTH | BUSINESS | ENTERPRISE`),
   `Shop.whatsappAddon` enum (`NONE | BASIC | PRO | ADVANCED`),
   `Shop.billingCycle` enum (`MONTHLY | ANNUAL`),
   `Shop.planRenewsAt`, `Shop.planCredits` (₹ rolled-over balance from
   downgrades). Migration.
2. **Server `lib/planGates.ts`** — single matrix that maps the table in
   §5 to a check function. Wire into the 7 locked endpoints
   (`POST /branches`, `POST /staff` past cap, `/services/*`,
   `/suppliers/*`, `/used-intakes/*`, `/whatsapp/campaigns`,
   `/reports/top-profit-products`, etc.). Locked endpoints return
   `HTTP 402 PAYMENT_REQUIRED { reason: 'PLAN_GATE', requiredPlan: 'BUSINESS' }`.
3. **Mobile Pricing screen** — three tier cards (with badges,
   corrected annual math, "3 months free" caption, hook line), WhatsApp
   add-on table, "Contact support to upgrade" CTA. Lives at
   `Settings → Subscription → View plans`.
4. **Mobile 🔒 chips** — every locked toggle / button shows a small
   "Upgrade to Business" chip with a tap that opens the pricing screen.
5. **Super Admin → Shops detail** gains a "Plan & billing" section:
   set plan, set add-on, set cycle, set renewsAt, view credits. This
   is the manual upgrade lever we use until Razorpay ships.

### Phase 1B — Razorpay self-serve *(once approval lands, ~half day)*

1. `lib/billing/razorpay.ts` — order creation + signature verification.
2. Webhook receiver `POST /billing/razorpay/webhook` — flips plan on
   `payment.captured`.
3. **Mobile Pricing screen → Pay buttons** — opens Razorpay checkout
   inside the desktop client (Razorpay's web checkout works fine in a
   `WebView` on Windows).
4. **Pro-rata math** — implement the worked example in §7 server-side.
   Returns the exact ₹ to charge before opening checkout.
5. **3-day refund window** — `POST /billing/refund` checks the most
   recent payment is < 72 hours old, fires the Razorpay refund API,
   downgrades the plan, marks the refund record.
6. **Receipt emails** — Razorpay sends them automatically; we just
   include `vybix_invoice_id` in the order metadata so the customer's
   email cross-references our system.

### Phase 2 (later)

- Per-shop usage caps for WhatsApp add-on tiers (with overage billing).
- Buy-up packs (`+1 branch ₹100/month`).
- Annual auto-renew reminders 7 days before expiry.

---

**Say "go phase 1a"** and I'll start on the schema + gates + pricing
UI today. Phase 1B fires the day Razorpay creds land.
