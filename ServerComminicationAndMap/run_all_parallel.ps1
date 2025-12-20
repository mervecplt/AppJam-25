# TÜM CİHAZLARA PARALEL DEPLOY
# Her cihaz için ayrı terminal açar ve flutter run başlatır

Write-Host "PARALEL DEPLOY BASLIYOR..." -ForegroundColor Green
Write-Host ""

# Cihazları bul
$devices = flutter devices --machine | ConvertFrom-Json
$androidDevices = $devices | Where-Object { 
    $_.platform -eq "android" -and 
    -not $_.emulator
}

if ($androidDevices.Count -eq 0) {
    Write-Host "Bagli Android cihaz bulunamadi!" -ForegroundColor Red
    exit 1
}

Write-Host "$($androidDevices.Count) cihaz bulundu:" -ForegroundColor Green
foreach ($device in $androidDevices) {
    Write-Host "   - $($device.name) ($($device.id))" -ForegroundColor Yellow
}
Write-Host ""

# Her cihaz için yeni PowerShell penceresi aç
foreach ($device in $androidDevices) {
    Write-Host "Baslatiliyor: $($device.name)" -ForegroundColor Cyan
    
    $deviceName = $device.name
    $deviceId = $device.id
    $scriptBlock = "Write-Host 'DEVICE: $deviceName' -ForegroundColor Green; flutter run -d $deviceId; Read-Host 'Devam etmek icin Enter basin'"
    
    Start-Process powershell -ArgumentList "-NoExit", "-Command", $scriptBlock
    
    # Terminaller arasında kısa bekleme
    Start-Sleep -Milliseconds 500
}

Write-Host ""
Write-Host "Tum cihazlar icin terminaller acildi!" -ForegroundColor Green
Write-Host ""
Write-Host "IPUCU:" -ForegroundColor White -BackgroundColor Magenta
Write-Host "   Her terminal penceresinde:" -ForegroundColor Cyan
Write-Host "   - 'r' = Hot Reload (hizli)" -ForegroundColor Yellow
Write-Host "   - 'R' = Hot Restart (yavas)" -ForegroundColor Yellow
Write-Host "   - 'q' = Cik" -ForegroundColor Yellow
