param(
    [string]$RepoName = "MinhThanhTone-iOS",
    [switch]$Public
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

Write-Host "=== Kiem tra GitHub CLI (gh) ===" -ForegroundColor Cyan
$authText = (gh auth status 2>&1 | Out-String)
if ($LASTEXITCODE -ne 0) {
    Write-Host "Ban chua dang nhap GitHub CLI. Chay lenh sau truoc:" -ForegroundColor Yellow
    Write-Host "  gh auth login -h github.com -w"
    exit 1
}

if ($authText -notmatch "workflow") {
    Write-Host "Token GitHub hien tai chua co quyen 'workflow' de day file .github/workflows/build-ipa.yml." -ForegroundColor Yellow
    Write-Host "Dang mo trang xac nhan cap quyen 'workflow' (1 lan duy nhat)..." -ForegroundColor Yellow
    gh auth refresh -h github.com -s workflow
    if ($LASTEXITCODE -ne 0) { exit 1 }
}

$ghUser = (gh api user --jq ".login").Trim()
$fullRepo = "$ghUser/$RepoName"

$hasOrigin = (git remote 2>$null) -contains "origin"
if (-not $hasOrigin) {
    $visibility = if ($Public) { "--public" } else { "--private" }
    Write-Host "Tao repo $fullRepo ($visibility)..." -ForegroundColor Cyan
    gh repo create $fullRepo $visibility --source . --remote origin --push
} else {
    Write-Host "Day code len GitHub ($fullRepo)..." -ForegroundColor Cyan
    git push -u origin main
}

Write-Host "Cho GitHub Actions nhan workflow..." -ForegroundColor Cyan
Start-Sleep -Seconds 4
$runId = (gh run list --workflow "build-ipa.yml" --limit 1 --json databaseId --jq ".[0].databaseId").Trim()
if (-not $runId) {
    Write-Host "Kich hoat thu cong build-ipa.yml..." -ForegroundColor Cyan
    gh workflow run "build-ipa.yml"
    Start-Sleep -Seconds 5
    $runId = (gh run list --workflow "build-ipa.yml" --limit 1 --json databaseId --jq ".[0].databaseId").Trim()
}

if (-not $runId) {
    Write-Host "Khong tim thay ID phien build. Vao tab Actions tren GitHub de xem chi tiet." -ForegroundColor Red
    exit 1
}

Write-Host "Dang bien dich file .ipa tren may Mac dam may (Run ID: $runId)..." -ForegroundColor Green
gh run watch $runId --exit-status

$distDir = Join-Path $PSScriptRoot "dist"
New-Item -ItemType Directory -Path $distDir -Force | Out-Null
Write-Host "Dang tai MinhThanhTone_unsigned.ipa ve thu muc dist\..." -ForegroundColor Cyan
gh run download $runId -n "MinhThanhTone-Unsigned-IPA" -D $distDir

$ipaPath = Join-Path $distDir "MinhThanhTone_unsigned.ipa"
if (Test-Path $ipaPath) {
    Write-Host "THANH CONG! File IPA da san sang tai:" -ForegroundColor Green
    Write-Host "  $ipaPath" -ForegroundColor Yellow
} else {
    Write-Host "Build xong nhung khong thay file trong dist\. Kiem tra lai Run ID $runId." -ForegroundColor Red
}
