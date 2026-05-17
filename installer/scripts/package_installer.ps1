# ─────────────────────────────────────────────────────────────────────────────
# Vybix Smart Invoice — installer build pipeline
# ─────────────────────────────────────────────────────────────────────────────
# Produces ONE single-file:
#   installer\dist\VybixSmartInvoice-Setup-<version>.exe
#
# It wraps the Flutter installer + the built main app in a self-extracting
# archive that runs silently and launches the branded Flutter installer UI.
#
# Usage (from repo root):
#   .\installer\scripts\package_installer.ps1 -ApiUrl "https://api.vybix.in"
#
# Optional:
#   -Version "1.0.0"                  → bake into installer + main app
#   -SkipMobileBuild                  → reuse mobile\build\... if you've
#                                        already built it
# ─────────────────────────────────────────────────────────────────────────────

param(
  [string]$ApiUrl = "https://api.vybix.in",
  [string]$Version = "1.0.0",
  [switch]$SkipMobileBuild
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$mobileDir   = Join-Path $root "mobile"
$installerDir= Join-Path $root "installer"
$payloadDir  = Join-Path $installerDir "assets\payload"
$distDir     = Join-Path $installerDir "dist"
$tempDir     = Join-Path $installerDir "build\package-temp"

function Write-Step($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }
function Need-Cmd($name) {
  if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
    throw "Missing required tool '$name'. Install it and retry."
  }
}

Need-Cmd "flutter"
Need-Cmd "7z"          # 7-Zip CLI — install via `choco install 7zip` or from 7-zip.org

# ── 1. Build the main Vybix POS app (Windows release) ───────────────
if (-not $SkipMobileBuild) {
  Write-Step "Building Vybix POS for Windows (release)"
  Push-Location $mobileDir
  flutter clean | Out-Null
  flutter pub get | Out-Null
  flutter build windows --release `
    --dart-define=API_URL=$ApiUrl `
    --build-name=$Version
  Pop-Location
}

$mobileRelease = Join-Path $mobileDir "build\windows\x64\runner\Release"
if (-not (Test-Path $mobileRelease)) {
  throw "Mobile app build not found at $mobileRelease. Drop -SkipMobileBuild and retry."
}

# ── 2. Zip the main app into the installer's payload asset ─────────
Write-Step "Packing app payload"
if (Test-Path $payloadDir) { Remove-Item $payloadDir -Recurse -Force }
New-Item -ItemType Directory -Path $payloadDir | Out-Null
$payloadZip = Join-Path $payloadDir "app_payload.zip"
# Compression: -mx=5 hits a good balance between size and decode speed.
& 7z a -tzip -mx=5 "$payloadZip" "$mobileRelease\*" | Out-Null
Write-Host "  → $payloadZip ($([Math]::Round((Get-Item $payloadZip).Length / 1MB, 1)) MB)"

# ── 3. Build the Flutter installer (it consumes the payload as asset) ──
Write-Step "Building installer UI for Windows (release)"
Push-Location $installerDir
flutter clean | Out-Null
flutter pub get | Out-Null
flutter build windows --release --build-name=$Version
Pop-Location

$installerRelease = Join-Path $installerDir "build\windows\x64\runner\Release"
if (-not (Test-Path $installerRelease)) {
  throw "Installer Flutter build not found."
}

# ── 4. Stage the installer folder + 7zSFX config in temp ──────────
Write-Step "Staging self-extract bundle"
if (Test-Path $tempDir) { Remove-Item $tempDir -Recurse -Force }
New-Item -ItemType Directory -Path $tempDir | Out-Null
Copy-Item "$installerRelease\*" $tempDir -Recurse

$bundleZip = Join-Path $installerDir "build\bundle.7z"
if (Test-Path $bundleZip) { Remove-Item $bundleZip -Force }
& 7z a -t7z -mx=7 "$bundleZip" "$tempDir\*" | Out-Null

# ── 5. Build the SFX config (silent, auto-runs vybix_installer.exe) ──
$cfgPath = Join-Path $installerDir "build\sfx-config.txt"
@'
;!@Install@!UTF-8!
GUIMode="2"
RunProgram="vybix_installer.exe"
;!@InstallEnd@!
'@ | Out-File -Encoding ascii $cfgPath

# ── 6. Locate 7zSD.sfx (modern GUI SFX module) ──────────────────────
# Try standard 7-Zip install dirs.
$sfxCandidates = @(
  "C:\Program Files\7-Zip\7zSD.sfx",
  "C:\Program Files (x86)\7-Zip\7zSD.sfx",
  "$installerDir\scripts\7zSD.sfx"
)
$sfxModule = $sfxCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $sfxModule) {
  throw "Couldn't find 7zSD.sfx. Install 7-Zip (full install, not just CLI) or drop 7zSD.sfx into installer\scripts\."
}

# ── 7. Concatenate SFX + config + bundle → final installer .exe ───
if (-not (Test-Path $distDir)) { New-Item -ItemType Directory -Path $distDir | Out-Null }
$outExe = Join-Path $distDir "VybixSmartInvoice-Setup-$Version.exe"
if (Test-Path $outExe) { Remove-Item $outExe -Force }

Write-Step "Producing $outExe"
cmd /c "copy /b `"$sfxModule`" + `"$cfgPath`" + `"$bundleZip`" `"$outExe`"" | Out-Null

if (-not (Test-Path $outExe)) {
  throw "Final installer was not produced. Check the previous output."
}

$sizeMB = [Math]::Round((Get-Item $outExe).Length / 1MB, 1)
Write-Host "`n✔ Installer ready: $outExe ($sizeMB MB)" -ForegroundColor Green
Write-Host "  Email it / upload it / hand it to a customer — double-click is all they need.`n"
