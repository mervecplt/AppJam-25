# Tüm Android cihazlara otomatik deploy scripti
Write-Host "🚀 TÜM CİHAZLARA DEPLOY BAŞLIYOR..." -ForegroundColor Green
Write-Host ""

# Cihazları tespit et
Write-Host "📱 Cihazlar kontrol ediliyor..." -ForegroundColor Cyan
$devices = flutter devices --machine | ConvertFrom-Json

# Sadece Android cihazları filtrele (offline olmayanlar)
$androidDevices = $devices | Where-Object { 
    $_.platform -eq "android" -and 
    $_.platformType -eq "android" -and
    -not $_.emulator
}

if ($androidDevices.Count -eq 0) {
    Write-Host "❌ Bağlı Android cihaz bulunamadı!" -ForegroundColor Red
    exit 1
}

Write-Host "✅ $($androidDevices.Count) Android cihaz bulundu:" -ForegroundColor Green
foreach ($device in $androidDevices) {
    Write-Host "   • $($device.name) ($($device.id))" -ForegroundColor Yellow
}
Write-Host ""

# Her cihaz için deploy
$successCount = 0
$failCount = 0

foreach ($device in $androidDevices) {
    Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Cyan
    Write-Host "📲 DEPLOY: $($device.name)" -ForegroundColor White -BackgroundColor Blue
    Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Cyan
    Write-Host ""
    
    # Flutter run komutunu çalıştır
    $output = flutter run -d $device.id --release 2>&1
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✅ $($device.name) - BAŞARILI!" -ForegroundColor Green
        $successCount++
    } else {
        Write-Host "❌ $($device.name) - BAŞARISIZ!" -ForegroundColor Red
        $failCount++
    }
    Write-Host ""
}

# Özet
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Magenta
Write-Host "📊 DEPLOY SONUÇLARI" -ForegroundColor White -BackgroundColor Magenta
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Magenta
Write-Host "✅ Başarılı: $successCount" -ForegroundColor Green
Write-Host "❌ Başarısız: $failCount" -ForegroundColor Red
Write-Host "📱 Toplam  : $($androidDevices.Count)" -ForegroundColor Cyan
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Magenta
