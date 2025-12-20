# HIZLI DEPLOY - APK build + tüm cihazlara yükle
Write-Host "⚡ HIZLI DEPLOY BAŞLIYOR..." -ForegroundColor Green
Write-Host ""

# 1. APK Build
Write-Host "🔨 APK build ediliyor..." -ForegroundColor Cyan
flutter build apk --release

if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ APK build başarısız!" -ForegroundColor Red
    exit 1
}

$apkPath = "build\app\outputs\flutter-apk\app-release.apk"
Write-Host "✅ APK hazır: $apkPath" -ForegroundColor Green
Write-Host ""

# 2. Cihazları bul
Write-Host "📱 Android cihazlar aranıyor..." -ForegroundColor Cyan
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

Write-Host "✅ $($deviceIds.Count) cihaz bulundu!" -ForegroundColor Green
Write-Host ""

# 3. Her cihaza yükle
$successCount = 0
$failCount = 0

foreach ($deviceId in $deviceIds) {
    Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Yellow
    Write-Host "📲 Yükleniyor: $deviceId" -ForegroundColor White
    
    # Eski versiyonu kaldır
    adb -s $deviceId uninstall com.example.banuappjam2025 2>$null
    
    # Yeni APK'yı yükle
    adb -s $deviceId install -r $apkPath
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✅ Başarılı!" -ForegroundColor Green
        
        # Uygulamayı başlat
        adb -s $deviceId shell am start -n com.example.banuappjam2025/.MainActivity
        $successCount++
    } else {
        Write-Host "❌ Başarısız!" -ForegroundColor Red
        $failCount++
    }
    Write-Host ""
}

# Özet
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Magenta
Write-Host "📊 SONUÇ" -ForegroundColor White -BackgroundColor Magenta
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Magenta
Write-Host "✅ Başarılı: $successCount cihaz" -ForegroundColor Green
Write-Host "❌ Başarısız: $failCount cihaz" -ForegroundColor Red
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Magenta
