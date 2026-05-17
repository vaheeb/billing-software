# WhatsApp Business Integration — v1

> **Status:** v1 foundation is shipped — multi-tenant config, Meta Cloud
> API client, sender service, webhook receiver, Settings UI on both shop
> and Super Admin sides, and one transactional flow (invoice send) wired
> end-to-end. v2 (every other event), v3 (templates UI / two-way chat /
> marketing campaigns) are tracked separately.

## Architecture at a glance

```
┌──────────────────────────────────────────────────────────────┐
│  Customer's WhatsApp                                         │
└──────────────────────────────────────────────────────────────┘
                       ▲
                       │ Meta Cloud API
                       │
       ┌───────────────┴───────────────┐
       │                               │
┌──────┴──────────┐           ┌────────┴────────┐
│  Shared WABA    │           │  Dedicated WABA │
│ (Vybix-owned)   │           │ (per-shop opt)  │
└────────┬────────┘           └────────┬────────┘
         │                             │
         └──────────────┬──────────────┘
                        │
              ┌─────────┴──────────┐
              │ sender.ts          │
              │ • picks creds      │
              │ • logs message     │
              │ • calls Meta       │
              └─────────┬──────────┘
                        │ called from:
              ┌─────────┴──────────────────────────────┐
              │ • POST /invoices (✓ wired in v1)       │
              │ • POST /payments       (v2)            │
              │ • POST /sales-returns  (v2)            │
              │ • PATCH /services/:id  (v2)            │
              │ • cron daily-digest    (v2)            │
              │ • activity-log alerts  (v2)            │
              └────────────────────────────────────────┘
```

## What's wired in v1

| Component | File |
|---|---|
| Schema (`WhatsAppPlatformConfig`, `WhatsAppShopConfig`, `WhatsAppMessage`, `WhatsAppTemplate`) | `server/prisma/schema.prisma` + migration `20260428210000_whatsapp` |
| Meta Cloud API client (`sendTemplate`, `sendText`, `verifyWebhook`, `parseStatusUpdates`) | `server/src/lib/whatsapp/cloudApi.ts` |
| Multi-tenant sender (`sendShopMessage`, `sendOwnerText`, `sendShopMessageBackground`) | `server/src/lib/whatsapp/sender.ts` |
| Routes — webhook + shop config + platform config + recent messages + send-test + templates | `server/src/routes/whatsapp.ts` |
| Invoice → WhatsApp wiring | `server/src/routes/invoices.ts` (around line 430) |
| Mobile API + Riverpod | `mobile/lib/features/whatsapp/whatsapp_api.dart` |
| Shop Settings → WhatsApp tab | `mobile/lib/features/whatsapp/whatsapp_settings_section.dart` |
| Super Admin → WhatsApp section | `mobile/lib/features/super_admin/sections/admin_whatsapp.dart` |

## Database tables

- `WhatsAppPlatformConfig` — singleton row holding the central WABA
  credentials. Only Super Admins can edit it.
- `WhatsAppShopConfig` — one row per shop. `mode` is `SHARED` (default,
  uses platform creds) or `DEDICATED` (uses the shop's own
  `phoneNumberId` / `accessToken`). Per-event opt-ins live here too.
- `WhatsAppMessage` — every outbound attempt. Status flows
  `QUEUED → SENT → DELIVERED → READ`. Failed sends → `FAILED` with
  `errorCode` + `errorMessage`. Indexed for fast per-shop history.
- `WhatsAppTemplate` — local registry of approved Meta templates.
  Migration seeds five system templates: `invoice_ready`,
  `payment_received`, `service_status`, `owner_alert`,
  `payment_reminder`.

## API surface

| Method | Path | Who | What |
|---|---|---|---|
| GET | `/whatsapp/webhook` | Public (verified) | Meta verify handshake |
| POST | `/whatsapp/webhook` | Public | Meta delivery / read / failed callbacks |
| GET | `/platform/whatsapp/config` | Super Admin | Read central credentials (token masked) |
| PATCH | `/platform/whatsapp/config` | Super Admin | Update credentials + master toggle |
| PATCH | `/platform/whatsapp/shops/:shopId` | Super Admin | Set DEDICATED mode + creds for one shop |
| GET | `/whatsapp/config` | Shop user | Own config + per-event toggles |
| PATCH | `/whatsapp/config` | `settings.manage` | Flip toggles, set owner phone override |
| GET | `/whatsapp/messages?status=…&limit=…` | Shop user | Last N messages |
| POST | `/whatsapp/test` | `settings.manage` | Send `owner_alert` template to a phone |
| GET | `/whatsapp/templates` | Shop user | List enabled templates |

## Setup runbook (production)

1. **Meta business account** — sign up at
   `business.facebook.com`, verify your business.
2. **Add the WhatsApp product** to your business account, register a
   phone number, mint a **permanent system-user access token**.
3. **Apply for 5 templates** in `developers.facebook.com → your
   app → WhatsApp → Message Templates`. The bodies must match what's
   in our `WhatsAppTemplate` table word-for-word, including the `{{1}}`
   placeholders.
   - `invoice_ready` (UTILITY, en) — variables: customer, invoice no, shop, amount.
   - `payment_received` (UTILITY, en).
   - `service_status` (UTILITY, en).
   - `owner_alert` (UTILITY, en).
   - `payment_reminder` (UTILITY, en).
4. Wait for Meta approval (usually 24-48 h).
5. In Vybix → Super Admin → WhatsApp:
   - Paste the **Phone Number ID**, **WABA ID** (optional), and **Access
     token**.
   - Click "Generate random" next to **Webhook verify token**, then save.
   - Copy the webhook URL displayed (`<your-server>/whatsapp/webhook`).
   - Flip the master toggle ON.
6. In Meta's app dashboard → Webhooks → "Configure Webhooks":
   - Callback URL = the URL you copied.
   - Verify token = exactly what you saved.
   - Subscribe to `messages` and `message_status`.
7. Have a test shop hit **Settings → WhatsApp → Send test** with your
   own phone (with country code, no `+`). You should get the test
   alert in seconds and see a green ✓ tick row in **Recent messages**.

## .env additions

None required for v1 — credentials live in `WhatsAppPlatformConfig` so
they can be rotated without redeploying. The webhook is a public
endpoint that gates on the verify token stored in the DB.

If you want to *force* the webhook URL (e.g. when running behind a
proxy), set:

```env
PUBLIC_WEBHOOK_BASE=https://api.vybix.in
```

— optional, only used by the docs / runbook display.

## Per-shop modes

- **SHARED (default)** — every new shop starts here. Sends use the
  platform credentials. No setup required from the shop owner. They
  toggle individual events on/off in Settings → WhatsApp.
- **DEDICATED (paid upgrade)** — Super Admin flips the shop into
  DEDICATED mode and pastes that shop's own `phoneNumberId` /
  `accessToken`. The shop's customers see messages from the shop's
  own number. The shop owner still controls per-event toggles.

## Failure handling

- **Meta returns an error** → message row is marked `FAILED` with
  `errorCode` + `errorMessage`. Recent Messages list highlights it red.
- **Network error** → same — `errorCode` is `NETWORK`.
- **Caller never throws** — `sendShopMessage` returns
  `{ ok: false, reason: '…' }`. `sendShopMessageBackground` swallows
  even that. **A Meta outage cannot block invoice creation.**
- **Webhook never 5xx** — bad payloads are silently ignored.

## v2 follow-ups (next turn)

- Wire `payment_received` template — call `sendShopMessage` from the
  payment-add code path (currently only invoice creation is wired).
- Wire `service_status` — fire from `PATCH /services/:id` whenever the
  status flips to a customer-facing value (RECEIVED / IN_PROGRESS /
  READY / DELIVERED).
- Wire `payment_reminder` — daily cron over invoices with
  `status = CREDIT` and `total > amountPaid` past 7 days.
- Wire owner-alert routing — extend `lib/activityLogger.ts`'s
  `logActivity` so `severity: ALERT` rows also fire `sendOwnerText`
  (gated by `notifyOwnerAlerts` + ownerPhoneOverride).
- Daily digest cron — at 09:00 IST, for every shop with
  `notifyDailyDigest = true`, build the same data the Home banner shows
  and send it as a free-form text.
