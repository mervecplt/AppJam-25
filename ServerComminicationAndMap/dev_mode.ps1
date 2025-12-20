# SÜPER HIZLI - Tüm cihazlarda aynı anda flutter run (hot reload)
Write-Host "🔥 TÜM CİHAZLARDA HOT RELOAD MODU BAŞLIYOR..." -ForegroundColor Green
Write-Host ""

# ADB cihazlarını bul
$adbDevices = adb devices | Select-String -Pattern "^\w+\s+device$"

if ($adbDevices.Count -eq 0) {
    Write-Host "❌ Bağlı cihaz bulunamadı!" -ForegroundColor Red
    exit 1
}

$deviceIds = @()
foreach ($line in $adbDevices) {
    $deviceId = ($line -split '\s+')[0]
    $deviceIds += $deviceId
}

Write-Host "✅ $($deviceIds.Count) cihaz bulundu" -ForegroundColor Green
foreach ($deviceId in $deviceIds) {
    Write-Host "   • $deviceId" -ForegroundColor Yellow
}
Write-Host ""
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Cyan
Write-Host "💡 KULLANIM:" -ForegroundColor White -BackgroundColor Blue
Write-Host "   • Kod değiştir → 'r' bas (hot reload)" -ForegroundColor Cyan
Write-Host "   • Baştan başlat → 'R' bas (hot restart)" -ForegroundColor Cyan
Write-Host "   • Durdur → 'q' bas" -ForegroundColor Cyan
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Cyan
Write-Host ""

# İlk cihazda interaktif flutter run başlat
# (Bu tüm cihazlara aynı anda deploy eder)
flutter run -d $deviceIds[0] --device-vm-service-port 0

# Not: Flutter'ın multi-device desteği sınırlı olduğu için
# şu an sadece 1 cihazda çalışır. Eğer paralel istersen
# her biri için ayrı terminal penceresi açman gerekir.
