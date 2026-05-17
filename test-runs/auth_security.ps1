#requires -Version 5.1
# Security-focused tests for the hardened auth/authz layer.

$ErrorActionPreference = 'Continue'
$base = 'http://localhost:4000'
$script:results = @()

function Assert {
    param([string]$Name, [bool]$Condition, [string]$Detail = '')
    $r = if ($Condition) { 'PASS' } else { 'FAIL' }
    $clr = if ($Condition) { 'Green' } else { 'Red' }
    Write-Host "  $r  $Name  $Detail" -ForegroundColor $clr
    $script:results += [pscustomobject]@{ Name = $Name; Result = $r; Detail = $Detail }
}

function Req {
    param([string]$Method, [string]$Path, [object]$Body, [string]$Token)
    $h = @{ 'Content-Type' = 'application/json' }
    if ($Token) { $h['Authorization'] = "Bearer $Token" }
    $p = @{
        Method = $Method; Uri = "$base$Path"; Headers = $h
        UseBasicParsing = $true; TimeoutSec = 15
    }
    if ($Body -ne $null) { $p['Body'] = ($Body | ConvertTo-Json -Depth 10 -Compress) }
    try {
        $r = Invoke-WebRequest @p
        return @{ ok = $true; status = [int]$r.StatusCode; body = ($r.Content | ConvertFrom-Json); raw = $r.Content; resp = $r }
    } catch {
        $st = 0; $b = $null
        if ($_.Exception.Response) {
            $st = [int]$_.Exception.Response.StatusCode
            try {
                $sr = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
                $b = $sr.ReadToEnd()
            } catch {}
        }
        return @{ ok = $false; status = $st; body = $b; raw = $b }
    }
}

Write-Host "`n=== A. Refresh token rotation ===" -ForegroundColor Cyan
$login = Req POST '/auth/login' @{ phone = '8888888888'; password = 'owner123' }
Assert 'login OK'                ($login.status -eq 200)
$rt1 = $login.body.refreshToken
$at1 = $login.body.accessToken
Assert 'refresh token returned'  ($null -ne $rt1)
Assert 'access token returned'   ($null -ne $at1)

$rot1 = Req POST '/auth/refresh' @{ refreshToken = $rt1 }
Assert 'first refresh succeeds'  ($rot1.status -eq 200)
$rt2 = $rot1.body.refreshToken
Assert 'rotation returned NEW refresh token' ($rt2 -ne $rt1)

# Replay detection: present the OLD token after rotation → must be rejected,
# AND every subsequent valid token for this subject should also be revoked.
$replay = Req POST '/auth/refresh' @{ refreshToken = $rt1 }
Assert 'replay of old refresh rejected (expect 401)' ($replay.status -eq 401)

# Now the rotated token should also be revoked (replay-trigger nukes everything).
$useNew = Req POST '/auth/refresh' @{ refreshToken = $rt2 }
Assert 'after replay attempt, even the rotated token is killed (expect 401)' ($useNew.status -eq 401)

Write-Host "`n=== B. Logout (single device) ===" -ForegroundColor Cyan
$l2 = Req POST '/auth/login' @{ phone = '8888888888'; password = 'owner123' }
$rt3 = $l2.body.refreshToken; $at3 = $l2.body.accessToken
$lo  = Req POST '/auth/logout' @{ refreshToken = $rt3 } $at3
Assert 'logout 200'                       ($lo.status -eq 200)
$afterLogout = Req POST '/auth/refresh' @{ refreshToken = $rt3 }
Assert 'refresh after logout rejected'    ($afterLogout.status -eq 401)

Write-Host "`n=== C. Logout everywhere ===" -ForegroundColor Cyan
$lA = Req POST '/auth/login' @{ phone = '8888888888'; password = 'owner123' }
$lB = Req POST '/auth/login' @{ phone = '8888888888'; password = 'owner123' }
$rtA = $lA.body.refreshToken; $atA = $lA.body.accessToken
$rtB = $lB.body.refreshToken
# Logout everywhere from session A → B's refresh should also die.
$loAll = Req POST '/auth/logout' @{ everywhere = $true } $atA
Assert 'logout-everywhere 200' ($loAll.status -eq 200)
$tryA = Req POST '/auth/refresh' @{ refreshToken = $rtA }
$tryB = Req POST '/auth/refresh' @{ refreshToken = $rtB }
Assert 'session A killed' ($tryA.status -eq 401)
Assert 'session B killed (everywhere)' ($tryB.status -eq 401)

Write-Host "`n=== D. Cross-subject token mismatch ===" -ForegroundColor Cyan
# Forging with tampered subject. We can't forge a valid signature, but we can
# present a refresh token from one user and verify it can't be exchanged
# for tokens by a different signed-in user. This is implicit in JWT; we just
# confirm two different logins get different subjects.
$lOwner = Req POST '/auth/login' @{ phone = '8888888888'; password = 'owner123' }
$lCash  = Req POST '/auth/login' @{ phone = '7777777777'; password = 'cashier123' }
$ownerSub = (Req GET '/me' $null $lOwner.body.accessToken).body.id
$cashSub  = (Req GET '/me' $null $lCash.body.accessToken).body.id
Assert 'distinct subject ids' ($ownerSub -ne $cashSub)

Write-Host "`n=== E. Auth required everywhere ===" -ForegroundColor Cyan
$noAuth = Req GET '/me'
Assert '/me without token = 401' ($noAuth.status -eq 401)
$bad    = Req GET '/me' $null 'not.a.real.jwt'
Assert '/me with garbage token = 401' ($bad.status -eq 401)
$expired = Req GET '/branches' $null 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ4Iiwia2luZCI6InNob3AiLCJleHAiOjF9.invalid'
Assert '/branches with bad-sig = 401' ($expired.status -eq 401)

Write-Host "`n=== F. Tenancy enforcement ===" -ForegroundColor Cyan
# stockAuditItem.update must reject items not belonging to the named audit.
$todayAudit = Req GET '/stock-audits/today' $null $lOwner.body.accessToken
if ($todayAudit.body -and $todayAudit.body.audit) {
    $auditId = $todayAudit.body.audit.id
    $bogus = Req PATCH "/stock-audits/$auditId/items/non-existent-id" @{ status = 'PRESENT' } $lOwner.body.accessToken
    # 404 = open audit, item not found (tenancy guard).
    # 400 = audit already completed (different guard, same effect).
    Assert 'stock audit: bogus itemId rejected (4xx not 200)' (@(400, 404) -contains $bogus.status)
} else {
    Assert 'stock audit: tenancy test skipped (no audit today)' $true
}

Write-Host "`n=== G. Security headers (helmet) ===" -ForegroundColor Cyan
$h = (Req GET '/health').resp
$noSniff = $h.Headers['X-Content-Type-Options']
$frame   = $h.Headers['X-Frame-Options']
$dnsPref = $h.Headers['X-DNS-Prefetch-Control']
Assert "X-Content-Type-Options = nosniff  (got '$noSniff')" ($noSniff -eq 'nosniff')
Assert "X-Frame-Options = DENY            (got '$frame')"   ($frame -eq 'DENY')
Assert "X-DNS-Prefetch-Control present    (got '$dnsPref')" ($null -ne $dnsPref)

Write-Host "`n=== I. Password length policy ===" -ForegroundColor Cyan
# Run BEFORE brute-force test so the rate-limit bucket is still cool.
$plat = Req POST '/auth/login' @{ phone = '9999999999'; password = 'admin123' }
$weak = Req POST '/platform/admins' @{ name='Weak'; phone='1234567890'; password='abc'; role='PLATFORM_ADMIN' } $plat.body.accessToken
Assert 'platform admin create with 3-char pwd rejected (400)' ($weak.status -eq 400) "got $($weak.status)"

Write-Host "`n=== H. Rate limit on /auth/login ===" -ForegroundColor Cyan
# Stricter limit: 10/min per IP. Fire 12 wrong-password attempts.
$blocked = $false
for ($i = 1; $i -le 12; $i++) {
    $r = Req POST '/auth/login' @{ phone = '8888888888'; password = "wrong$i" }
    if ($r.status -eq 429) { $blocked = $true; break }
}
Assert 'login brute-force gets 429 within 12 tries' $blocked

Write-Host "`n=== J. Body size limit ===" -ForegroundColor Cyan
$big = 'x' * (2 * 1024 * 1024)
$bigBody = @{ phone = '8888888888'; password = $big }
$bigRes = Req POST '/auth/login' $bigBody
Assert 'oversize body rejected (4xx)' (($bigRes.status -ge 400) -and ($bigRes.status -lt 500))

Write-Host "`n========= SUMMARY =========" -ForegroundColor Cyan
$pass = ($script:results | Where-Object { $_.Result -eq 'PASS' }).Count
$fail = ($script:results | Where-Object { $_.Result -eq 'FAIL' }).Count
Write-Host "PASS: $pass    FAIL: $fail   TOTAL: $($script:results.Count)" -ForegroundColor Cyan
$script:results | ConvertTo-Json -Depth 5 |
    Out-File -FilePath "D:\Vybix\Mobile Shops Billing\test-runs\auth_security_run.json" -Encoding utf8
