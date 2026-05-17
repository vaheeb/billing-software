#requires -Version 5.1
# End-to-end smoke test against the live API at http://localhost:4000
# Logs every call as PASS/FAIL with status code, prints to stdout.

$ErrorActionPreference = 'Continue'
$base = 'http://localhost:4000'
$script:results = @()

function Call {
    param(
        [string]$Name,
        [string]$Method,
        [string]$Path,
        [object]$Body,
        [string]$Token,
        [int[]]$ExpectStatus = @(200, 201)
    )
    $headers = @{ 'Content-Type' = 'application/json' }
    if ($Token) { $headers['Authorization'] = "Bearer $Token" }
    $uri = "$base$Path"
    $params = @{
        Method  = $Method
        Uri     = $uri
        Headers = $headers
        UseBasicParsing = $true
        TimeoutSec = 20
    }
    if ($Body -ne $null) {
        $params['Body'] = ($Body | ConvertTo-Json -Depth 10 -Compress)
    }
    try {
        $resp = Invoke-WebRequest @params
        $status = [int]$resp.StatusCode
        $ok = ($ExpectStatus -contains $status)
        $script:results += [pscustomobject]@{
            Name = $Name; Method = $Method; Path = $Path
            Status = $status; Expected = ($ExpectStatus -join '|')
            Result = if ($ok) { 'PASS' } else { 'FAIL' }
            Detail = ''
        }
        if ($ok) { Write-Host "  PASS  [$status] $Method $Path  ($Name)" -ForegroundColor Green }
        else     { Write-Host "  FAIL  [$status not in $($ExpectStatus -join ',')] $Method $Path  ($Name)" -ForegroundColor Yellow }
        try { return ($resp.Content | ConvertFrom-Json) } catch { return $resp.Content }
    } catch {
        $status = 0
        $detail = $_.Exception.Message
        if ($_.Exception.Response) {
            $status = [int]$_.Exception.Response.StatusCode
            try {
                $sr = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
                $detail = $sr.ReadToEnd()
            } catch {}
        }
        $ok = ($ExpectStatus -contains $status)
        $detailShort = ($detail | Out-String).Trim()
        if ($detailShort.Length -gt 240) { $detailShort = $detailShort.Substring(0, 240) }
        $script:results += [pscustomobject]@{
            Name = $Name; Method = $Method; Path = $Path
            Status = $status; Expected = ($ExpectStatus -join '|')
            Result = if ($ok) { 'PASS' } else { 'FAIL' }
            Detail = $detailShort
        }
        if ($ok) { Write-Host "  PASS  [$status] $Method $Path  ($Name)" -ForegroundColor Green }
        else     { Write-Host "  FAIL  [$status not in $($ExpectStatus -join ',')] $Method $Path  ($Name)`n        $detailShort" -ForegroundColor Red }
        return $null
    }
}

Write-Host "`n=== 0. Health ===" -ForegroundColor Cyan
Call -Name 'health'                 -Method GET  -Path '/health'

Write-Host "`n=== 1. AUTH: login as 3 roles ===" -ForegroundColor Cyan
$super = Call -Name 'login: super-admin' -Method POST -Path '/auth/login' -Body @{ phone='9999999999'; password='admin123' }
$owner = Call -Name 'login: owner'       -Method POST -Path '/auth/login' -Body @{ phone='8888888888'; password='owner123' }
$cash  = Call -Name 'login: cashier'     -Method POST -Path '/auth/login' -Body @{ phone='7777777777'; password='cashier123' }
Call -Name 'login: wrong pwd (expect 401)' -Method POST -Path '/auth/login' -Body @{ phone='8888888888'; password='nope' } -ExpectStatus 401

$superToken = $super.accessToken
$ownerToken = $owner.accessToken
$cashToken  = $cash.accessToken

Write-Host "`n=== 2. ME / refresh ===" -ForegroundColor Cyan
Call -Name 'me: super'   -Method GET -Path '/me' -Token $superToken
Call -Name 'me: owner'   -Method GET -Path '/me' -Token $ownerToken
Call -Name 'me: cashier' -Method GET -Path '/me' -Token $cashToken
Call -Name 'me: no token (expect 401)' -Method GET -Path '/me' -ExpectStatus 401
Call -Name 'auth refresh (owner)' -Method POST -Path '/auth/refresh' -Body @{ refreshToken=$owner.refreshToken }

Write-Host "`n=== 3. PLATFORM (super admin) ===" -ForegroundColor Cyan
Call -Name 'platform stats'        -Method GET -Path '/platform/stats'    -Token $superToken
Call -Name 'platform shops list'   -Method GET -Path '/platform/shops'    -Token $superToken
Call -Name 'platform admins list'  -Method GET -Path '/platform/admins'   -Token $superToken
Call -Name 'platform settings GET' -Method GET -Path '/platform/settings' -Token $superToken

Write-Host "`n=== 3b. Cross-role permission boundaries ===" -ForegroundColor Cyan
Call -Name 'owner -> /platform/stats (expect 403)' -Method GET -Path '/platform/stats' -Token $ownerToken -ExpectStatus 403
Call -Name 'cashier -> /platform/shops (expect 403)' -Method GET -Path '/platform/shops' -Token $cashToken -ExpectStatus 403

Write-Host "`n=== 4. SHOP profile (owner) ===" -ForegroundColor Cyan
Call -Name 'my-shop'        -Method GET -Path '/my-shop' -Token $ownerToken

Write-Host "`n=== 5. BRANCHES ===" -ForegroundColor Cyan
$branchesResp = Call -Name 'branches list' -Method GET -Path '/branches' -Token $ownerToken
$branchList = if ($branchesResp.PSObject.Properties.Name -contains 'branches') { $branchesResp.branches } else { $branchesResp }
$mainBranch = $branchList | Where-Object { $_.isMain } | Select-Object -First 1
if (-not $mainBranch) { $mainBranch = $branchList | Select-Object -First 1 }
$mainBranchId = $mainBranch.id
Write-Host "  -> mainBranchId = $mainBranchId  ($(($mainBranch).name))"

Write-Host "`n=== 6. ROLES & PERMISSIONS ===" -ForegroundColor Cyan
Call -Name 'roles list'             -Method GET -Path '/roles'                -Token $ownerToken
Call -Name 'roles with-counts'      -Method GET -Path '/roles/with-counts'    -Token $ownerToken
Call -Name 'permissions catalog'    -Method GET -Path '/permissions-catalog'  -Token $ownerToken

Write-Host "`n=== 7. STAFF / TEAM ===" -ForegroundColor Cyan
Call -Name 'staff list' -Method GET -Path '/staff' -Token $ownerToken
Call -Name 'attendance: me/today (cashier)' -Method GET -Path '/attendance/me/today' -Token $cashToken
Call -Name 'leaves: me (cashier)' -Method GET -Path '/leaves/me' -Token $cashToken
Call -Name 'leaves: all (owner)' -Method GET -Path '/leaves' -Token $ownerToken

Write-Host "`n=== 8. CUSTOMERS ===" -ForegroundColor Cyan
Call -Name 'customers list' -Method GET -Path '/customers' -Token $ownerToken
$stamp = Get-Date -Format 'HHmmssfff'
$rand = Get-Random -Minimum 100000 -Maximum 999999
$newCustResp = Call -Name 'customers create' -Method POST -Path '/customers' -Token $ownerToken -Body @{
    name = "Test Customer $stamp"
    phone = "9$rand"
    email = "t$rand@test.local"
}
$custId = $newCustResp.customer.id
Write-Host "  -> custId = $custId"
if ($custId) {
    Call -Name 'customers detail' -Method GET -Path "/customers/$custId" -Token $ownerToken
}

Write-Host "`n=== 9. PRODUCTS / STOCK ===" -ForegroundColor Cyan
$productsResp = Call -Name 'products list' -Method GET -Path '/products' -Token $ownerToken
$productList = if ($productsResp.PSObject.Properties.Name -contains 'products') { $productsResp.products } else { $productsResp }
$serialProduct = $productList | Where-Object { $_.isSerialized } | Select-Object -First 1
$accessoryProduct = $productList | Where-Object { -not $_.isSerialized } | Select-Object -First 1
Write-Host "  -> serialProduct = $($serialProduct.name)   accessoryProduct = $($accessoryProduct.name)"

# Add fresh phone unit so we can invoice it
$imei = "35$(Get-Random -Min 1000000000000 -Max 9999999999999)"
$newUnitResp = Call -Name 'add phone unit (POST /products/:id/units)' -Method POST -Path "/products/$($serialProduct.id)/units" -Token $ownerToken -Body @{
    imei1 = $imei
    color = 'Midnight'
    storageGb = 128
    condition = 'NEW'
    purchasePrice = 70000
    sellingPrice = 82000
}
$newUnitId = $newUnitResp.unit.id
Write-Host "  -> newUnitId = $newUnitId  imei=$imei"

# Add a 2nd unit so we have one for the exchange test
$imei2 = "35$(Get-Random -Min 1000000000000 -Max 9999999999999)"
$newUnit2Resp = Call -Name 'add 2nd phone unit (for exchange)' -Method POST -Path "/products/$($serialProduct.id)/units" -Token $ownerToken -Body @{
    imei1 = $imei2
    color = 'Blue'
    storageGb = 128
    condition = 'NEW'
    purchasePrice = 70000
    sellingPrice = 82000
}
$exchangeNewUnitId = $newUnit2Resp.unit.id

Call -Name 'units in-stock' -Method GET -Path "/products/$($serialProduct.id)/units" -Token $ownerToken
Call -Name 'all units (any status)' -Method GET -Path "/products/$($serialProduct.id)/all-units" -Token $ownerToken

# Adjust stock on accessory
Call -Name 'stock-adjust accessory (+5)' -Method POST -Path "/products/$($accessoryProduct.id)/stock-adjust" -Token $ownerToken -Body @{
    delta = 5
    reason = 'smoke test top-up'
}

Write-Host "`n=== 10. INVOICES (create) ===" -ForegroundColor Cyan
$invoiceResp = Call -Name 'create invoice (1 phone + 2 accessories)' -Method POST -Path '/invoices' -Token $ownerToken -Body @{
    branchId = $mainBranchId
    customerId = $custId
    priceTier = 'RETAIL'
    lines = @(
        @{ productId = $serialProduct.id; phoneItemId = $newUnitId; quantity = 1; unitPrice = 82000; discount = 0 },
        @{ productId = $accessoryProduct.id; quantity = 2; unitPrice = 599; discount = 0 }
    )
    discount = 0
    paymentMode = 'CASH'
    amountPaid = 100000
}
$invoice = $invoiceResp.invoice
$invoiceId = $invoice.id
$invoiceNo = $invoice.invoiceNo
Write-Host "  -> invoiceId = $invoiceId  no=$invoiceNo"
Call -Name 'invoices list' -Method GET -Path '/invoices' -Token $ownerToken
if ($invoiceId) {
    Call -Name 'invoice detail' -Method GET -Path "/invoices/$invoiceId" -Token $ownerToken
}

Write-Host "`n=== 11. EXCHANGES (create) ===" -ForegroundColor Cyan
$exchangeResp = Call -Name 'create exchange (old phone in + new phone out)' -Method POST -Path '/exchanges' -Token $ownerToken -Body @{
    branchId = $mainBranchId
    customerId = $custId
    oldPhone = @{
        brand = 'Samsung'; model = 'Galaxy S22'
        imei1 = "35$(Get-Random -Min 1000000000000 -Max 9999999999999)"
        color = 'Phantom Black'; storageGb = 128
        condition = 'USED'
        valuation = 25000
        notes = 'Smoke test trade-in'
    }
    newPhoneItemId = $exchangeNewUnitId
    amountPaid = 60000
    paymentMode = 'CASH'
}
$exchangeId = $exchangeResp.exchange.id
$exPriceDiff = $exchangeResp.exchange.priceDifference
Write-Host "  -> exchangeId = $exchangeId   priceDifference = $exPriceDiff"
Call -Name 'exchanges list' -Method GET -Path '/exchanges' -Token $ownerToken
if ($exchangeId) {
    Call -Name 'exchange detail' -Method GET -Path "/exchanges/$exchangeId" -Token $ownerToken
}

Write-Host "`n=== 12. SUPPLIERS ===" -ForegroundColor Cyan
Call -Name 'suppliers list' -Method GET -Path '/suppliers' -Token $ownerToken
$supResp = Call -Name 'create supplier' -Method POST -Path '/suppliers' -Token $ownerToken -Body @{
    name = "Test Supplier $stamp"
    phone = "8$rand"
    company = 'Smoke Distributors'
}
$supId = $supResp.supplier.id
if ($supId) {
    Call -Name 'supplier ledger' -Method GET -Path "/suppliers/$supId/ledger" -Token $ownerToken
}

Write-Host "`n=== 13. PARTNERS ===" -ForegroundColor Cyan
Call -Name 'partners outgoing' -Method GET -Path '/partners/outgoing' -Token $ownerToken
Call -Name 'partners incoming' -Method GET -Path '/partners/incoming' -Token $ownerToken

Write-Host "`n=== 14. EXPENSES / INCOME ===" -ForegroundColor Cyan
Call -Name 'expenses list' -Method GET -Path '/expenses' -Token $ownerToken
Call -Name 'incomes list'  -Method GET -Path '/incomes'  -Token $ownerToken
Call -Name 'create expense' -Method POST -Path '/expenses' -Token $ownerToken -Body @{
    category = 'Other'
    amount = 250
    note = "smoke test $stamp"
}
Call -Name 'create income' -Method POST -Path '/incomes' -Token $ownerToken -Body @{
    category = 'Repair'
    amount = 800
    note = "smoke test $stamp"
}

Write-Host "`n=== 15. REPORTS ===" -ForegroundColor Cyan
Call -Name 'report summary today' -Method GET -Path '/reports/summary?period=today' -Token $ownerToken
Call -Name 'report summary 30d'   -Method GET -Path '/reports/summary?period=30d'   -Token $ownerToken
Call -Name 'report sales-by-day'  -Method GET -Path '/reports/sales-by-day?period=30d' -Token $ownerToken
Call -Name 'report top-products'  -Method GET -Path '/reports/top-products?period=30d' -Token $ownerToken

Write-Host "`n=== 16. STOCK AUDIT ===" -ForegroundColor Cyan
Call -Name 'stock-audit today' -Method GET -Path '/stock-audits/today' -Token $ownerToken

Write-Host "`n=== 17. CASHIER permission boundaries ===" -ForegroundColor Cyan
Call -Name 'cashier -> staff list (expect 403)' -Method GET -Path '/staff' -Token $cashToken -ExpectStatus 403
Call -Name 'cashier -> roles (expect 403)'      -Method GET -Path '/roles/with-counts' -Token $cashToken -ExpectStatus 403
Call -Name 'cashier -> products (expect 200)'   -Method GET -Path '/products'  -Token $cashToken
Call -Name 'cashier -> customers (expect 200)'  -Method GET -Path '/customers' -Token $cashToken
Call -Name 'cashier -> create invoice (expect 200/201)' -Method POST -Path '/invoices' -Token $cashToken -Body @{
    branchId = $mainBranchId
    priceTier = 'RETAIL'
    customerNameCache = 'Walk-in Cashier Test'
    lines = @(
        @{ productId = $accessoryProduct.id; quantity = 1; unitPrice = 599; discount = 0 }
    )
    paymentMode = 'CASH'
    amountPaid = 599
}
Call -Name 'cashier -> create supplier (expect 403)' -Method POST -Path '/suppliers' -Token $cashToken -Body @{ name='X'; phone='1234567890' } -ExpectStatus 403

Write-Host "`n`n========= SUMMARY =========" -ForegroundColor Cyan
$pass = ($script:results | Where-Object { $_.Result -eq 'PASS' }).Count
$fail = ($script:results | Where-Object { $_.Result -eq 'FAIL' }).Count
Write-Host "PASS: $pass    FAIL: $fail   TOTAL: $($script:results.Count)" -ForegroundColor Cyan

$script:results | ConvertTo-Json -Depth 5 | Out-File -FilePath "D:\Vybix\Mobile Shops Billing\test-runs\last_run.json" -Encoding utf8
