$hosts = "C:\Windows\System32\drivers\etc\hosts"
$content = Get-Content $hosts -Raw
if ($content -notmatch "127\.0\.0\.1\s+localhost") {
    Add-Content -Path $hosts -Value "`n127.0.0.1`tlocalhost`n::1`t`tlocalhost"
    Write-Host "Added localhost to hosts"
} else {
    Write-Host "Already present"
}
