# 🚀 Otomatik Deploy Scriptleri

Bu klasörde tüm Android cihazlara otomatik deploy için 4 farklı script var.

## 📱 Scriptler

### 1️⃣ `run_all_parallel.ps1` - ⚡ EN HIZLI (ÖNERİLEN)
Her cihaz için ayrı terminal penceresi açar. Hot reload ile anında güncelleme.

```powershell
.\run_all_parallel.ps1
```

**Avantajları:**
- ✅ Her cihazda hot reload (`r` tuşu)
- ✅ Kod değişikliği → `r` → tüm cihazlar güncellenir
- ✅ En hızlı geliştirme deneyimi
- ✅ Her cihazda ayrı log görebilirsin

**Kullanım:**
1. Script çalıştır
2. Kod değiştir
3. Herhangi bir terminal penceresinde `r` bas
4. Tüm cihazlarda güncellenir!

---

### 2️⃣ `deploy_fast.ps1` - 🔨 APK Build + Install
Bir kere APK build eder, tüm cihazlara yükler.

```powershell
.\deploy_fast.ps1
```

**Ne zaman kullan:**
- ✅ Release build test etmek için
- ✅ Performans testi için
- ✅ Hot reload çalışmıyorsa

---

### 3️⃣ `deploy_all.ps1` - 🔄 Her Cihaza Flutter Run
Her cihaz için sırayla flutter run çalıştırır.

```powershell
.\deploy_all.ps1
```

**Not:** Yavaş olabilir, `run_all_parallel.ps1` kullan!

---

### 4️⃣ `dev_mode.ps1` - 🔥 Tek Cihaz Hot Reload
Sadece 1 cihazda hot reload modu.

```powershell
.\dev_mode.ps1
```

---

## 🎯 ÖNERİLEN İŞ AKIŞI

### Geliştirme Sırasında (En Hızlı):
```powershell
.\run_all_parallel.ps1
```
- 2-3 terminal penceresi açılır
- Kod değiştir
- Herhangi bir pencerede `r` bas
- **1-2 saniyede** tüm cihazlar güncellenir! 🚀

### Final Test İçin:
```powershell
.\deploy_fast.ps1
```
- Release APK build eder
- Tüm cihazlara yükler
- Performans testleri için ideal

---

## 🛠️ Gereksinimler

1. **Flutter SDK** yüklü olmalı
2. **Android SDK & ADB** kurulu olmalı
3. Cihazlar USB ile bağlı olmalı (veya wireless ADB)
4. Cihazlarda **USB Debugging** açık olmalı

---

## 📋 Cihaz Kontrolü

Bağlı cihazları görmek için:
```powershell
flutter devices
```

veya

```powershell
adb devices
```

---

## 💡 İpuçları

### Hot Reload Çalışmıyorsa:
1. Terminal penceresinde `R` (Hot Restart) dene
2. Değişmiyorsa `q` ile çık, scripti yeniden başlat

### Hata Alırsan:
1. `adb devices` ile cihazları kontrol et
2. Cihazda "USB debugging" açık mı kontrol et
3. USB kablosunu çıkar-tak

### Wireless ADB (Kablosuz):
```powershell
adb tcpip 5555
adb connect <telefon-ip>:5555
```

---

## 🎮 Tuş Kısayolları (Hot Reload Modunda)

- `r` - **Hot Reload** (hızlı güncelleme)
- `R` - **Hot Restart** (uygulamayı baştan başlat)
- `q` - **Quit** (çıkış)
- `h` - **Help** (yardım)

---

## ⚡ En İyi Performans İçin

1. `run_all_parallel.ps1` kullan
2. Her terminal penceresini yan yana yerleştir
3. Kod değiştir
4. Herhangi birinde `r` bas
5. Tüm cihazlarda değişiklik 1-2 saniyede gelir! ⚡

**MUTLU KODLAMALAR!** 🎉
