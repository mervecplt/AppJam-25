# QUICK DEPLOY - Basitce tum bagli cihazlara yukle
Write-Host "QUICK DEPLOY STARTING..." -ForegroundColor Green
Write-Host ""

# ADB cihazlari bul
$adbOutput = C:\Users\malidev\Downloads\scrcpy-win64-v3.3.3\adb.exe devices
$lines = $adbOutput -split "`n"

$deviceIds = @()
foreach ($line in $lines) {
    if ($line -match "^(\w+)\s+device$") {
        $deviceIds += $Matches[1]
    }
}

if ($deviceIds.Count -eq 0) {
    Write-Host "HATA: Bagli cihaz yok!" -ForegroundColor Red
    Write-Host "USB kablolari kontrol et ve 'adb devices' calistir" -ForegroundColor Yellow
    exit 1
}

Write-Host "$($deviceIds.Count) cihaz bulundu:" -ForegroundColor Green
foreach ($id in $deviceIds) {
    Write-Host "  - $id" -ForegroundColor Cyan
}
Write-Host ""

# Her cihaz icin ayri terminal ac ve flutter run baslat
foreach ($id in $deviceIds) {
    Write-Host "Terminal aciliyor: $id" -ForegroundColor Yellow

    Start-Process powershell -ArgumentList @(
        "-NoExit",
        "-Command",
        "Write-Host 'DEVICE: $id' -ForegroundColor Green; Write-Host ''; flutter run -d $id"
    )

    Start-Sleep -Milliseconds 800
}

Write-Host ""
Write-Host "BASARILI! $($deviceIds.Count) terminal acildi" -ForegroundColor Green
Write-Host ""
Write-Host "HER TERMINALDE:" -ForegroundColor Magenta
Write-Host "  r  = Hot Reload (hizli guncelleme)" -ForegroundColor Cyan
Write-Host "  R  = Hot Restart (tam yeniden baslatma)" -ForegroundColor Cyan
Write-Host "  q  = Kapat" -ForegroundColor Cyan
Write-Host ""
Write-Host "Kod degistir -> Herhangi bir terminalde 'r' bas -> Tum cihazlar guncellenir!" -ForegroundColor Yellow# QUICK DEPLOY - Basitce tum bagli cihazlara yukle