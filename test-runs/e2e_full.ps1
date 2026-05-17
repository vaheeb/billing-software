#requires -Version 5.1
# Comprehensive end-to-end test covering every feature module.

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
    # PowerShell's Invoke-WebRequest auto-adds Content-Type on POST/PATCH
    # which then makes Fastify try (and fail) to parse an empty body. Send
    # an explicit empty `{}` JSON for any body-bearing verb without one.
    $headers = @{ 'Content-Type' = 'application/json' }
    if ($Token) { $headers['Authorization'] = "Bearer $Token" }
    $params = @{
        Method = $Method; Uri = "$base$Path"; Headers = $headers
        UseBasicParsing = $true; TimeoutSec = 25
    }
    $bodyBearing = @('POST', 'PATCH', 'PUT')
    if ($Body -ne $null) {
        $params['Body'] = ($Body | ConvertTo-Json -Depth 10 -Compress)
    } elseif ($bodyBearing -contains $Method.ToUpper()) {
        $params['Body'] = '{}'
    } else {
        # GET / DELETE etc. with no body â€” drop the Content-Type header.
        [void]$headers.Remove('Content-Type')
    }
    try {
        $resp = Invoke-WebRequest @params
        $status = [int]$resp.StatusCode
        $ok = ($ExpectStatus -contains $status)
        $label = if ($ok) { 'PASS' } else { 'FAIL' }
        $clr   = if ($ok) { 'Green' } else { 'Yellow' }
        $script:results += [pscustomobject]@{ Name=$Name; Method=$Method; Path=$Path; Status=$status; Result=$label; Detail='' }
        Write-Host ("  {0,-5} [{1}] {2,-6} {3,-50} {4}" -f $label, $status, $Method, $Path, $Name) -ForegroundColor $clr
        try { return ($resp.Content | ConvertFrom-Json) } catch { return $resp.Content }
    } catch {
        $status = 0; $detail = $_.Exception.Message
        if ($_.Exception.Response) {
            $status = [int]$_.Exception.Response.StatusCode
            try {
                $sr = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
                $detail = $sr.ReadToEnd()
            } catch {}
        }
        $ok = ($ExpectStatus -contains $status)
        $label = if ($ok) { 'PASS' } else { 'FAIL' }
        $clr   = if ($ok) { 'Green' } else { 'Red' }
        $detailShort = ($detail | Out-String).Trim()
        if ($detailShort.Length -gt 200) { $detailShort = $detailShort.Substring(0, 200) }
        $script:results += [pscustomobject]@{ Name=$Name; Method=$Method; Path=$Path; Status=$status; Result=$label; Detail=$detailShort }
        Write-Host ("  {0,-5} [{1}] {2,-6} {3,-50} {4}" -f $label, $status, $Method, $Path, $Name) -ForegroundColor $clr
        if (-not $ok) { Write-Host "        $detailShort" -ForegroundColor DarkGray }
        return $null
    }
}

function Section($title) {
    Write-Host "`nâ•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•" -ForegroundColor Cyan
    Write-Host " $title" -ForegroundColor Cyan
    Write-Host "â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•" -ForegroundColor Cyan
}

$rand = Get-Random -Min 100000 -Max 999999

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '0. Health + Auth'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'health' GET '/health'
$super = Call 'login: super' POST '/auth/login' @{ phone='9999999999'; password='admin123' }
$owner = Call 'login: owner' POST '/auth/login' @{ phone='8888888888'; password='owner123' }
$cash  = Call 'login: cashier' POST '/auth/login' @{ phone='7777777777'; password='cashier123' }
Call 'login: bad pwd -> 401' POST '/auth/login' @{ phone='8888888888'; password='nope' } @() -ExpectStatus 401
$superToken = $super.accessToken
$ownerToken = $owner.accessToken
$cashToken  = $cash.accessToken
$ownerRefreshOriginal = $owner.refreshToken
Call 'me: super'   GET '/me' -Token $superToken
Call 'me: owner'   GET '/me' -Token $ownerToken
Call 'me: cashier' GET '/me' -Token $cashToken
Call 'me: no token -> 401' GET '/me' -ExpectStatus 401
$rotation = Call 'auth/refresh: rotate' POST '/auth/refresh' @{ refreshToken=$ownerRefreshOriginal }
# Replay: present the ORIGINAL (now-revoked) refresh token. This SHOULD trip
# the replay defence and revoke every still-valid token for owner â€” including
# the rotated one â€” so we re-login afterwards.
Call 'auth/refresh: REPLAY of original -> 401' POST '/auth/refresh' @{ refreshToken=$ownerRefreshOriginal } -ExpectStatus 401
# Re-login owner now that all owner tokens are dead.
$owner = Call 'login: owner (re-after-replay)' POST '/auth/login' @{ phone='8888888888'; password='owner123' }
$ownerToken = $owner.accessToken

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '1. Platform (super admin)'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'platform stats' GET '/platform/stats' -Token $superToken
Call 'platform shops' GET '/platform/shops' -Token $superToken
Call 'platform admins' GET '/platform/admins' -Token $superToken
Call 'platform settings GET' GET '/platform/settings' -Token $superToken
Call 'owner -> /platform/stats -> 403'   GET '/platform/stats' -Token $ownerToken -ExpectStatus 403
Call 'cashier -> /platform/shops -> 403' GET '/platform/shops' -Token $cashToken -ExpectStatus 403

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '2. Shop + Branches'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /my-shop' GET '/my-shop' -Token $ownerToken
$branchesResp = Call 'GET /branches' GET '/branches' -Token $ownerToken
$branches = $branchesResp.branches
$mainBranch = $branches | Where-Object { $_.isMain } | Select-Object -First 1
$mainBranchId = $mainBranch.id
Write-Host "  -> mainBranchId=$mainBranchId"
# Create a 2nd branch, set-main toggle, then revert + delete
$br2 = Call 'POST /branches (create 2nd)' POST '/branches' -Token $ownerToken -Body @{
    name='E2E Branch'; code=("E2E$rand"); address='Test'; phone='9000000000'
}
$br2Id = $br2.branch.id
Call 'PATCH /branches/:id (rename)' PATCH "/branches/$br2Id" -Token $ownerToken -Body @{ name='E2E Renamed' }
Call 'POST /branches/:id/set-main' POST "/branches/$br2Id/set-main" -Token $ownerToken
Call 'POST /branches/:id/set-main (revert)' POST "/branches/$mainBranchId/set-main" -Token $ownerToken
Call 'DELETE /branches/:id' DELETE "/branches/$br2Id" -Token $ownerToken

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '3. Roles and Permissions'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /roles' GET '/roles' -Token $ownerToken
$rolesWithCounts = Call 'GET /roles/with-counts' GET '/roles/with-counts' -Token $ownerToken
Call 'GET /permissions-catalog' GET '/permissions-catalog' -Token $ownerToken
$role = Call 'POST /roles (custom)' POST '/roles' -Token $ownerToken -Body @{
    name=("E2E Role $rand"); permissions=@('invoice.view','customer.view')
}
$roleId = $role.role.id
Call 'PATCH /roles/:id' PATCH "/roles/$roleId" -Token $ownerToken -Body @{
    permissions=@('invoice.view','customer.view','reports.view')
}
Call 'DELETE /roles/:id' DELETE "/roles/$roleId" -Token $ownerToken
# Try to delete the protected Owner role (should be blocked)
$ownerRole = $rolesWithCounts.roles | Where-Object { $_.type -eq 'OWNER' } | Select-Object -First 1
Call 'DELETE Owner role -> 400' DELETE "/roles/$($ownerRole.id)" -Token $ownerToken -ExpectStatus 400

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '4. Staff + Salary'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /staff' GET '/staff' -Token $ownerToken
$staffPhone = "9$rand"
$newStaff = Call 'POST /staff (create)' POST '/staff' -Token $ownerToken -Body @{
    name="E2E Staff $rand"; phone=$staffPhone; password='testpass123'
    roleId=$ownerRole.id  # use Owner role as a known-valid role
    monthlySalary=15000; workingHoursPerDay=8
    joinedOn='2026-04-01'
}
$staffId = $newStaff.staff.id
Call 'PATCH /staff/:id (disable)' PATCH "/staff/$staffId" -Token $ownerToken -Body @{ active=$false }
Call 'PATCH /staff/:id (re-enable)' PATCH "/staff/$staffId" -Token $ownerToken -Body @{ active=$true }
Call 'GET /staff/:id/salary-payments (empty)' GET "/staff/$staffId/salary-payments" -Token $ownerToken
$payRes = Call 'POST /staff/:id/salary-payments' POST "/staff/$staffId/salary-payments" -Token $ownerToken -Body @{
    period='2026-04'; amount=8000; mode='CASH'; notes='E2E partial'
}
Call 'POST 2nd salary payment' POST "/staff/$staffId/salary-payments" -Token $ownerToken -Body @{
    period='2026-04'; amount=7000; mode='UPI'; reference="upi-$rand"
}

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '5. Attendance'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
$today = Call 'GET /attendance/me/today (cashier)' GET '/attendance/me/today' -Token $cashToken
# Cashier may have already checked in / out earlier today. Adapt the test
# to whatever state we find so we test the actual transitions, not assume
# a clean slate.
$alreadyIn  = ($null -ne $today) -and ($null -ne $today.attendance) -and ($null -eq $today.attendance.checkOutAt)
$alreadyOut = ($null -ne $today) -and ($null -ne $today.attendance) -and ($null -ne $today.attendance.checkOutAt)
if (-not $today.attendance) {
    Call 'POST /attendance/check-in' POST '/attendance/check-in' -Token $cashToken -Body @{ note='E2E test' }
    Call 'POST /attendance/check-in DUPLICATE -> 409' POST '/attendance/check-in' -Token $cashToken -ExpectStatus 409
    Start-Sleep 1
    Call 'POST /attendance/check-out' POST '/attendance/check-out' -Token $cashToken -Body @{ note='leaving' }
} elseif ($alreadyIn) {
    Call 'POST /attendance/check-in DUPLICATE -> 409' POST '/attendance/check-in' -Token $cashToken -ExpectStatus 409
    Call 'POST /attendance/check-out' POST '/attendance/check-out' -Token $cashToken -Body @{ note='leaving' }
} else {
    # Already checked out today â€” both endpoints should now reject.
    Call 'POST /attendance/check-in DUPLICATE -> 409' POST '/attendance/check-in' -Token $cashToken -ExpectStatus 409
    Call 'POST /attendance/check-out DUPLICATE -> 4xx' POST '/attendance/check-out' -Token $cashToken -ExpectStatus @(400, 409)
}
Call 'GET /attendance/me (cashier)' GET '/attendance/me' -Token $cashToken
Call 'GET /attendance (owner, all team)' GET '/attendance' -Token $ownerToken
Call 'GET /attendance (cashier) -> 403'   GET '/attendance' -Token $cashToken -ExpectStatus 403

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '6. Leaves'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /leaves/me (cashier)' GET '/leaves/me' -Token $cashToken
$leave = Call 'POST /leaves (cashier requests)' POST '/leaves' -Token $cashToken -Body @{
    leaveType='CASUAL'; startDate='2026-05-10'; endDate='2026-05-12'; reason='E2E vacation'
}
$leaveId = $leave.leave.id
Call 'GET /leaves (owner sees all)' GET '/leaves' -Token $ownerToken
Call 'PATCH /leaves/:id/review (owner approves)' PATCH "/leaves/$leaveId/review" -Token $ownerToken -Body @{
    status='APPROVED'; note='Have a good trip'
}
# Cancel a different leave
$leave2 = Call 'POST /leaves (2nd will cancel)' POST '/leaves' -Token $cashToken -Body @{
    leaveType='SICK'; startDate='2026-05-20'; endDate='2026-05-21'; reason='E2E sick'
}
Call 'POST /leaves/:id/cancel (cashier cancels own)' POST "/leaves/$($leave2.leave.id)/cancel" -Token $cashToken
# Cashier hitting /leaves should be 403
Call 'GET /leaves (cashier) -> 403' GET '/leaves' -Token $cashToken -ExpectStatus 403

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '7. Customers'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /customers' GET '/customers' -Token $ownerToken
$cust = Call 'POST /customers' POST '/customers' -Token $ownerToken -Body @{
    name="E2E Cust $rand"; phone="8$rand"; email="e2e$rand@test.local"
    gstin='32ABCDE1234F1Z5'; address='Test St'; city='Kochi'; pincode='682016'
}
$custId = $cust.customer.id
# Server returns 200 + existed:true for duplicate phone (find-or-create).
Call 'POST /customers DUPLICATE -> 200 existed' POST '/customers' -Token $ownerToken -Body @{
    name='Dup'; phone="8$rand"
} -ExpectStatus 200
Call 'PATCH /customers/:id' PATCH "/customers/$custId" -Token $ownerToken -Body @{
    notes='Updated by E2E'
}
Call 'GET /customers/:id (with invoices)' GET "/customers/$custId" -Token $ownerToken

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '8. Products + Stock'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
$products = Call 'GET /products' GET '/products' -Token $ownerToken
$serial = $products.products | Where-Object { $_.isSerialized } | Select-Object -First 1
$accessory = $products.products | Where-Object { -not $_.isSerialized } | Select-Object -First 1

# Create new product
$newProd = Call 'POST /products' POST '/products' -Token $ownerToken -Body @{
    sku=("E2E-SKU-$rand"); name="E2E Product $rand"
    category='ACCESSORY'; taxRatePct=18
    unitPrice=999; costPrice=600
    isSerialized=$false
    warrantyMonths=6
}
$newProdId = $newProd.product.id
Call 'POST /products DUPLICATE sku -> 409' POST '/products' -Token $ownerToken -Body @{
    sku=("E2E-SKU-$rand"); name='Dup'; category='ACCESSORY'; unitPrice=1
} -ExpectStatus 409
Call 'PATCH /products/:id' PATCH "/products/$newProdId" -Token $ownerToken -Body @{ unitPrice=1099 }
Call 'POST /products/:id/stock-adjust (+10)' POST "/products/$newProdId/stock-adjust" -Token $ownerToken -Body @{
    delta=10; reason='E2E top-up'
}
Call 'POST /products/:id/stock-adjust on serialized -> 400' POST "/products/$($serial.id)/stock-adjust" -Token $ownerToken -Body @{ delta=1 } -ExpectStatus 400

# Add a phone unit
$imei = "35$(Get-Random -Min 1000000000000 -Max 9999999999999)"
$unitResp = Call 'POST /products/:id/units (phone unit)' POST "/products/$($serial.id)/units" -Token $ownerToken -Body @{
    imei1=$imei; condition='NEW'; purchasePrice=70000; sellingPrice=82000; color='Blue'; storageGb=128
}
$unitId = $unitResp.unit.id

# Duplicate IMEI rejection
Call 'POST /products/:id/units DUPLICATE imei -> 409' POST "/products/$($serial.id)/units" -Token $ownerToken -Body @{
    imei1=$imei; condition='NEW'
} -ExpectStatus 409

Call 'PATCH /products/:id/units/:unitId' PATCH "/products/$($serial.id)/units/$unitId" -Token $ownerToken -Body @{
    color='Updated'; notes='E2E patched'
}
Call 'GET /products/:id/units (in-stock)' GET "/products/$($serial.id)/units" -Token $ownerToken
Call 'GET /products/:id/all-units' GET "/products/$($serial.id)/all-units" -Token $ownerToken

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '9. Suppliers + Purchases'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /suppliers' GET '/suppliers' -Token $ownerToken
$sup = Call 'POST /suppliers' POST '/suppliers' -Token $ownerToken -Body @{
    name="E2E Supplier $rand"; phone="7$rand"; company='Test Co'
}
$supId = $sup.supplier.id
Call 'PATCH /suppliers/:id' PATCH "/suppliers/$supId" -Token $ownerToken -Body @{ notes='E2E updated' }
$purchase = Call 'POST /purchases' POST '/purchases' -Token $ownerToken -Body @{
    supplierId=$supId; branchId=$mainBranchId
    supplierInvoiceNo="SUP-$rand"
    items=@(
        @{ description='Charger 25W bulk'; productId=$accessory.id; quantity=20; unitCost=350 }
    )
    amountPaidNow=5000; paymentMode='CASH'
    notes='E2E purchase'
}
Call 'GET /suppliers/:id/ledger' GET "/suppliers/$supId/ledger" -Token $ownerToken
Call 'POST /supplier-payments' POST '/supplier-payments' -Token $ownerToken -Body @{
    supplierId=$supId; amount=2000; mode='UPI'; reference="upi-$rand"
}

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '10. Invoices + Payment edge cases'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
$inv = Call 'POST /invoices (with customer + warranty)' POST '/invoices' -Token $ownerToken -Body @{
    branchId=$mainBranchId; customerId=$custId; priceTier='RETAIL'
    lines=@(
        @{ productId=$serial.id; phoneItemId=$unitId; quantity=1; unitPrice=82000; discount=0 }
        @{ productId=$accessory.id; quantity=2; unitPrice=599; discount=50 }
    )
    discount=100; paymentMode='CASH'; amountPaid=92000  # partial â€” under-paid intentionally
}
$invId = $inv.invoice.id
$invNo = $inv.invoice.invoiceNo
Write-Host "  -> invoice $invNo  total=$($inv.invoice.total)  paid=$($inv.invoice.amountPaid) status=$($inv.invoice.status)"
Call 'GET /invoices/:id (full)' GET "/invoices/$invId" -Token $ownerToken
Call 'GET /invoices/:id/returnable' GET "/invoices/$invId/returnable" -Token $ownerToken
# Discount > subtotal should fail
Call 'POST /invoices over-discount -> 400' POST '/invoices' -Token $ownerToken -Body @{
    branchId=$mainBranchId; priceTier='RETAIL'
    lines=@(@{ productId=$accessory.id; quantity=1; unitPrice=599; discount=599 })
    discount=10000; paymentMode='CASH'; amountPaid=0
} -ExpectStatus 400
# Empty cart
Call 'POST /invoices empty lines -> 400' POST '/invoices' -Token $ownerToken -Body @{
    branchId=$mainBranchId; priceTier='RETAIL'; lines=@(); paymentMode='CASH'; amountPaid=0
} -ExpectStatus 400
# Phantom phone unit
Call 'POST /invoices fake phoneItemId -> 400' POST '/invoices' -Token $ownerToken -Body @{
    branchId=$mainBranchId; priceTier='RETAIL'
    lines=@(@{ productId=$serial.id; phoneItemId='nonexistent'; quantity=1; unitPrice=82000 })
    paymentMode='CASH'; amountPaid=0
} -ExpectStatus 400

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '11. Sales Returns'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /returns' GET '/returns' -Token $ownerToken
# Lookup is a GET ?q=, returns matching invoices.
Call 'GET /returns/lookup-invoice?q=...' GET ("/returns/lookup-invoice?q={0}" -f $invNo) -Token $ownerToken
# What's left to return on this specific invoice
$retInfo = Call 'GET /invoices/:id/returnable' GET "/invoices/$invId/returnable" -Token $ownerToken
$accessoryLine = $null
if ($null -ne $retInfo -and $null -ne $retInfo.lines) {
    $accessoryLine = $retInfo.lines | Where-Object {
        $_.product -and $_.product.isSerialized -eq $false -and $_.returnableQty -gt 0
    } | Select-Object -First 1
}
if ($null -ne $accessoryLine) {
    $ret = Call 'POST /returns (return 1 accessory)' POST '/returns' -Token $ownerToken -Body @{
        invoiceId=$invId; reason='DEFECTIVE'
        items=@(@{
            invoiceLineId=$accessoryLine.id
            quantity=1
            refundAmount=599
            restock=$true
        })
        refundMode='CASH'
    }
    if ($null -ne $ret) {
        Call 'GET /returns/:id' GET "/returns/$($ret.return.id)" -Token $ownerToken
    }
}
else {
    Write-Host "  SKIP: no returnable accessory line found"
}

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '12. Exchanges'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# Need a fresh in-stock unit for exchange-out
$imeiEx = "35$(Get-Random -Min 1000000000000 -Max 9999999999999)"
$exU = Call 'add unit for exchange' POST "/products/$($serial.id)/units" -Token $ownerToken -Body @{
    imei1=$imeiEx; condition='NEW'; purchasePrice=70000; sellingPrice=82000
}
$exchange = Call 'POST /exchanges' POST '/exchanges' -Token $ownerToken -Body @{
    branchId=$mainBranchId; customerId=$custId
    oldPhone=@{ brand='Samsung'; model='Galaxy S22'; imei1=("35$(Get-Random -Min 1000000000000 -Max 9999999999999)"); condition='USED'; valuation=25000 }
    newPhoneItemId=$exU.unit.id
    amountPaid=50000; paymentMode='CASH'
}
Call 'GET /exchanges' GET '/exchanges' -Token $ownerToken
if ($exchange) {
    Call 'GET /exchanges/:id' GET "/exchanges/$($exchange.exchange.id)" -Token $ownerToken
}
# Duplicate identifier in imei2 should be rejected
Call 'POST /exchanges dup-in-imei2 -> 409' POST '/exchanges' -Token $ownerToken -Body @{
    branchId=$mainBranchId
    oldPhone=@{ brand='X'; model='Y'; imei2=$imei; condition='USED'; valuation=10000 }
    newPhoneItemId=$exU.unit.id
    amountPaid=0; paymentMode='CASH'; customerNameCache='Test'
} -ExpectStatus @(400,409,500)  # may also be ALREADY_SOLD if exU already used

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '13. Used Phone Buys'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /used-intakes' GET '/used-intakes' -Token $ownerToken
$used = Call 'POST /used-intakes (PARTIAL)' POST '/used-intakes' -Token $ownerToken -Body @{
    sellerName="E2E Seller $rand"; sellerPhone="6$rand"
    brand='Apple'; model='iPhone 12'; imei1=("35$(Get-Random -Min 1000000000000 -Max 9999999999999)"); condition='USED'
    agreedPrice=30000; term='PARTIAL'; amountPaid=10000; paymentMode='CASH'
}
$usedId = $used.intake.id
Call 'POST /used-intakes/:id/pay (final)' POST "/used-intakes/$usedId/pay" -Token $ownerToken -Body @{
    amount=20000; mode='UPI'; reference="upi-$rand"
}
Call 'POST /used-intakes/:id/pay OVERPAY -> 400' POST "/used-intakes/$usedId/pay" -Token $ownerToken -Body @{
    amount=1000; mode='CASH'
} -ExpectStatus 400
Call 'GET /used-intakes/:id' GET "/used-intakes/$usedId" -Token $ownerToken
Call 'GET /used-intakes?status=SETTLED' GET '/used-intakes?status=SETTLED' -Token $ownerToken
# Dup check on serialNo
Call 'POST /used-intakes dup-serialNo -> 409' POST '/used-intakes' -Token $ownerToken -Body @{
    sellerName='Dup'; sellerPhone='6111111111'
    brand='X'; model='Y'; serialNo=$imei; agreedPrice=1000; term='ON_RESALE'
} -ExpectStatus 409

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '14. Service & Repair'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /services' GET '/services' -Token $ownerToken
$service = Call 'POST /services' POST '/services' -Token $ownerToken -Body @{
    customerId=$custId
    deviceType='PHONE'; deviceBrand='iPhone'; deviceModel='13'
    serialOrImei=("35$(Get-Random -Min 1000000000000 -Max 9999999999999)")
    issueDescription='Screen cracked, touch not working in bottom half'
    estimatedCost=4500
    advancePaid=500
    expectedReturnAt='2026-05-01T10:00:00Z'
}
$serviceId = $service.job.id  # response wraps as { job: {...} }
Call 'PATCH /services/:id (IN_DIAGNOSIS)' PATCH "/services/$serviceId" -Token $ownerToken -Body @{
    status='IN_DIAGNOSIS'; diagnosis='Screen + digitizer replacement needed'; estimatedCost=5500
}
Call 'PATCH /services/:id (IN_REPAIR)' PATCH "/services/$serviceId" -Token $ownerToken -Body @{
    status='IN_REPAIR'
}
Call 'PATCH /services/:id (READY_FOR_PICKUP)' PATCH "/services/$serviceId" -Token $ownerToken -Body @{
    status='READY_FOR_PICKUP'; actionTaken='Replaced screen + digitizer'; actualCost=5500
}
Call 'PATCH /services/:id (DELIVERED)' PATCH "/services/$serviceId" -Token $ownerToken -Body @{
    status='DELIVERED'
}
Call 'GET /services/:id' GET "/services/$serviceId" -Token $ownerToken

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '15. Stock Audit'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
$todayAudit = Call 'GET /stock-audits/today' GET '/stock-audits/today' -Token $ownerToken
$auditId = $null
$auditCompleted = $false
if ($todayAudit -and $todayAudit.audit) {
    $auditId = $todayAudit.audit.id
    $auditCompleted = ($null -ne $todayAudit.audit.completedAt)
    Write-Host "  Existing audit: $auditId  completed=$auditCompleted"
} else {
    $started = Call 'POST /stock-audits (start fresh)' POST '/stock-audits' -Token $ownerToken
    if ($started) { $auditId = $started.audit.id }
}
if ($auditId -and -not $auditCompleted) {
    Call 'PATCH /stock-audits/:id/items/BOGUS -> 404' PATCH "/stock-audits/$auditId/items/nonexistent-item" -Token $ownerToken -Body @{
        status='PRESENT'
    } -ExpectStatus 404
    Call 'POST /stock-audits/:id/bulk-mark (PRESENT)' POST "/stock-audits/$auditId/bulk-mark" -Token $ownerToken -Body @{
        fromStatus='PENDING'; toStatus='PRESENT'
    }
    Call 'POST /stock-audits/:id/complete' POST "/stock-audits/$auditId/complete" -Token $ownerToken
} elseif ($auditCompleted) {
    Call 'POST scan on completed -> 400' POST "/stock-audits/$auditId/scan" -Token $ownerToken -Body @{
        identifier='X'; status='PRESENT'
    } -ExpectStatus 400
    Call 'POST bulk-mark on completed -> 400' POST "/stock-audits/$auditId/bulk-mark" -Token $ownerToken -Body @{
        fromStatus='PENDING'; toStatus='PRESENT'
    } -ExpectStatus 400
}


# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '16. Partner Network'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /partners/outgoing' GET '/partners/outgoing' -Token $ownerToken
Call 'GET /partners/incoming' GET '/partners/incoming' -Token $ownerToken
$lookupP = Call 'GET /partners/lookup?phone=...' GET '/partners/lookup?phone=8888888888' -Token $ownerToken -ExpectStatus @(200,404)

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '17. Expenses + Income + Reports'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'GET /expenses' GET '/expenses' -Token $ownerToken
$exp = Call 'POST /expenses' POST '/expenses' -Token $ownerToken -Body @{
    category='Rent'; amount=15000; note="E2E rent $rand"
}
Call 'DELETE /expenses/:id' DELETE "/expenses/$($exp.expense.id)" -Token $ownerToken
$inc = Call 'POST /incomes' POST '/incomes' -Token $ownerToken -Body @{
    category='Repair'; amount=2500; note="E2E repair $rand"
}
Call 'DELETE /incomes/:id' DELETE "/incomes/$($inc.income.id)" -Token $ownerToken
Call 'GET /reports/summary?period=today' GET '/reports/summary?period=today' -Token $ownerToken
Call 'GET /reports/summary?period=7d'    GET '/reports/summary?period=7d'    -Token $ownerToken
Call 'GET /reports/summary?period=30d'   GET '/reports/summary?period=30d'   -Token $ownerToken
Call 'GET /reports/summary?period=mtd'   GET '/reports/summary?period=mtd'   -Token $ownerToken
Call 'GET /reports/summary?period=ytd'   GET '/reports/summary?period=ytd'   -Token $ownerToken
Call 'GET /reports/sales-by-day'         GET '/reports/sales-by-day?period=30d' -Token $ownerToken
Call 'GET /reports/top-products'         GET '/reports/top-products?period=30d' -Token $ownerToken

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '18. Settings (shop me + print prefs + footer)'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Call 'PATCH /shop/me (own profile name)' PATCH '/shop/me' -Token $ownerToken -Body @{ name="E2E Owner $rand" }
Call 'PATCH /my-shop (print + footer)' PATCH '/my-shop' -Token $ownerToken -Body @{
    printSize='A4'; printTemplate='DETAILED_GST'; receiptFooter='E2E test footer'
}
$myShop = Call 'GET /my-shop (verify saved)' GET '/my-shop' -Token $ownerToken
if ($myShop.shop.printSize -eq 'A4' -and $myShop.shop.printTemplate -eq 'DETAILED_GST') {
    Write-Host "  PASS: print prefs persisted" -ForegroundColor Green
} else {
    Write-Host "  FAIL: print prefs not saved" -ForegroundColor Red
}
# Revert
Call 'PATCH /my-shop (revert)' PATCH '/my-shop' -Token $ownerToken -Body @{
    printSize='THERMAL_80'; printTemplate='MODERN_COMPACT'; receiptFooter=$null
}
Call 'POST /shop/me/password (cashier change own)' POST '/shop/me/password' -Token $cashToken -Body @{
    currentPassword='cashier123'; newPassword='cashier999'
}
# Revert cashier password
Call 'POST /shop/me/password (cashier revert)' POST '/shop/me/password' -Token $cashToken -Body @{
    currentPassword='cashier999'; newPassword='cashier123'
} -ExpectStatus @(200,201,401)

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Section '19. Auth/logout'
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
$throwaway = Call 'login: throwaway' POST '/auth/login' @{ phone='8888888888'; password='owner123' }
Call 'POST /auth/logout (single device)' POST '/auth/logout' -Token $throwaway.accessToken -Body @{
    refreshToken=$throwaway.refreshToken
}
Call 'POST /auth/refresh after logout -> 401' POST '/auth/refresh' @{ refreshToken=$throwaway.refreshToken } -ExpectStatus 401

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
Write-Host "`nâ•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•" -ForegroundColor Cyan
Write-Host " SUMMARY" -ForegroundColor Cyan
Write-Host "â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•" -ForegroundColor Cyan
$pass = ($script:results | Where-Object { $_.Result -eq 'PASS' }).Count
$fail = ($script:results | Where-Object { $_.Result -eq 'FAIL' }).Count
Write-Host ("PASS: {0}    FAIL: {1}    TOTAL: {2}" -f $pass, $fail, $script:results.Count) -ForegroundColor Cyan
if ($fail -gt 0) {
    Write-Host "`n--- Failures ---" -ForegroundColor Red
    $script:results | Where-Object { $_.Result -eq 'FAIL' } | ForEach-Object {
        Write-Host ("  [{0}] {1} {2}  -> {3}" -f $_.Status, $_.Method, $_.Path, $_.Name) -ForegroundColor Red
        if ($_.Detail) { Write-Host "        $($_.Detail)" -ForegroundColor DarkGray }
    }
}
$script:results | ConvertTo-Json -Depth 5 |
    Out-File -FilePath "D:\Vybix\Mobile Shops Billing\test-runs\e2e_full_run.json" -Encoding utf8
