# Vybix Smart Invoice — Custom Installer

A separate Flutter Windows app that **is** the installer UI for Vybix Smart
Invoice. Branded, animated, permission-aware. One double-click and it
extracts the main POS app to `%LOCALAPPDATA%\Programs\Vybix Smart Invoice`,
creates shortcuts, registers with Windows, and offers to launch.

```
┌──────────────────────────────────────────────────────────────────┐
│  Customer double-clicks  VybixSmartInvoice-Setup-1.0.0.exe       │
│         │                                                        │
│         ▼                                                        │
│  7zSD silent SFX  ──extracts──►  %TEMP%\VybixSetup\              │
│         │                                                        │
│         ▼                                                        │
│  vybix_installer.exe (this Flutter app)                          │
│    Welcome  ➝  Features carousel  ➝  Permissions  ➝              │
│    Installing  ➝  Finish  ➝  Launches Vybix Smart Invoice        │
└──────────────────────────────────────────────────────────────────┘
```

## What gets installed

| Item | Location |
|---|---|
| App binaries | `%LOCALAPPDATA%\Programs\Vybix Smart Invoice` |
| Desktop shortcut | `Desktop\Vybix Smart Invoice.lnk` |
| Start Menu | `Start Menu\Programs\Vybix\Vybix Smart Invoice.lnk` |
| Uninstall entry | `HKCU\…\Uninstall\VybixSmartInvoice` |
| Autostart (optional) | `HKCU\…\Run\in.vybix.SmartInvoice` |
| Firewall rule (optional) | `Vybix Smart Invoice` (in/out, all profiles) |
| AppUserModelID | `HKCU\Software\Classes\AppUserModelId\in.vybix.SmartInvoice` |

All toggles default to **ON** on the Permissions page — the customer can
uncheck individual items.

## Prerequisites (one-time, on your dev machine)

1. **Flutter** ≥ 3.38 with Windows desktop enabled.
2. **7-Zip** full install (not just the CLI). Download:
   <https://www.7-zip.org/>. The build script needs `7z` on PATH **and**
   the `7zSD.sfx` module from the install dir.
3. Optional — code-signing certificate (eliminates SmartScreen warning).
   Apply later via:
   ```
   signtool sign /a /tr http://timestamp.digicert.com /td sha256 /fd sha256 dist\VybixSmartInvoice-Setup-1.0.0.exe
   ```

## Build the installer (single command)

From the repo root:

```powershell
.\installer\scripts\package_installer.ps1 -ApiUrl "https://api.vybix.in"
```

That runs:

1. `flutter build windows --release` on the **main app** (`mobile/`),
   baking in `--dart-define=API_URL=…`.
2. Zips the main app's release output → `installer\assets\payload\app_payload.zip`.
3. `flutter build windows --release` on the **installer**.
4. 7z-archives the installer's release folder.
5. Concatenates `7zSD.sfx` + a silent SFX config + the 7z archive.
6. Drops `installer\dist\VybixSmartInvoice-Setup-<version>.exe`.

Output:

```
installer\dist\VybixSmartInvoice-Setup-1.0.0.exe   (~35–45 MB)
```

That single file is what you ship to customers.

### Switches

```powershell
-ApiUrl "https://api.vybix.in"   # Required — bakes API URL into mobile build
-Version "1.0.1"                 # Defaults to 1.0.0
-SkipMobileBuild                 # Reuse mobile\build\... if already built
```

## What the installer actually does at runtime

The Flutter installer has 5 stages:

| Stage | File | What it does |
|---|---|---|
| Welcome | `lib/pages/welcome_page.dart` | Animated logo, intro copy. |
| Features | `lib/pages/features_page.dart` | Auto-rotating carousel of 6 feature cards. Swipeable. |
| Permissions | `lib/pages/permissions_page.dart` | 6 toggles, all default ON: desktop shortcut, Start Menu, pin to taskbar, toast notifications, autostart, firewall. |
| Installing | `lib/pages/installing_page.dart` | Live progress bar + rotating tips while the install controller runs. |
| Finish | `lib/pages/finish_page.dart` | Success state with **Launch Vybix** button. Failure state shows the error + a support hint. |

Orchestration happens in `lib/state/install_controller.dart` — it sequences:

1. Prepare install folder.
2. Extract bundled `app_payload.zip` to disk (live progress).
3. Create desktop / Start Menu shortcuts (PowerShell COM).
4. Pin to taskbar (best-effort).
5. Write Add/Remove Programs registry entry.
6. Register App User Model ID for toast notifications.
7. Enable autostart.
8. Add firewall allow rule.

Every Windows-side operation is a separate service in `lib/services/`:

- `payload_service.dart` — zip extraction with progress
- `shortcut_service.dart` — `.lnk` creation via `WScript.Shell`
- `registry_service.dart` — typed Win32 registry writes via `win32_registry`
- `firewall_service.dart` — `netsh advfirewall` rule add/remove

## Editing the feature carousel

Open `installer/lib/pages/features_page.dart` and edit the `_features`
list. Each entry needs an `IconData`, a 2-colour gradient `tint`, a title
and a body line.

## Editing the brand strings

Open `installer/lib/services/install_paths.dart` →
`AppMeta` class. Change `productName`, `publisher`, `version`,
`appUserModelId`, `installFolder`. Everything else picks them up.

## Uninstall

The installer registers an Add/Remove Programs entry but a separate
`Uninstall.exe` isn't shipped in v1 — tracked as the next milestone.
For early customers, manual uninstall = delete `%LOCALAPPDATA%\Programs\
Vybix Smart Invoice\` and the autostart registry value.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Couldn't find 7zSD.sfx` | Install 7-Zip full (not portable). Or drop the `7zSD.sfx` file into `installer/scripts/`. |
| SmartScreen blocks the .exe | Expected for unsigned installers. Click "More info" → "Run anyway". Code-sign with an EV cert to remove. |
| "Pin to taskbar" silently skipped | Win 11 22H2+ disables the verb for unpinned apps. Customer can pin manually. Non-fatal. |
| Firewall rule wasn't added | netsh requires admin. The app still works; Windows just shows the standard prompt on first network call. |
