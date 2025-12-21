<p align="center">
  <img src="assets/images/lifelink_logo.png" alt="LifeLink Logo" width="150"/>
</p>

<h1 align="center">🆘 LifeLink</h1>

<p align="center">
  <strong>Afet Anında Hayat Kurtaran Bağlantı</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.10.4+-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter Version"/>
  <img src="https://img.shields.io/badge/Platform-Android-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Platform"/>
  <img src="https://img.shields.io/badge/License-MIT-yellow?style=for-the-badge" alt="License"/>
  <img src="https://img.shields.io/badge/Banu%20AppJam-2025-FF6B6B?style=for-the-badge" alt="Banu AppJam 2025"/>
</p>

---

## 📱 Proje Hakkında

**LifeLink**, afet anlarında internet ve GSM altyapısının çöktüğü durumlarda bile insanların birbirleriyle iletişim kurmasını, yardım istemesini ve hayat kurtarmasını sağlayan bir mobil uygulamadır.

Uygulama, **Mesh Network (P2P)** teknolojisi kullanarak cihazlar arasında doğrudan bağlantı kurarak, merkezi bir altyapıya ihtiyaç duymadan çalışır. Bu sayede deprem, sel veya diğer afet durumlarında kritik iletişim sağlanabilir.

---

## ✨ Özellikler

### 🔗 Mesh Network (P2P İletişim)
- **İnternetsiz çalışma**: WiFi Direct ve Bluetooth kullanarak cihazlar arası doğrudan bağlantı
- **Otomatik yeniden bağlanma**: Bağlantı koptuğunda otomatik olarak yeniden keşif ve bağlanma
- **Çoklu cihaz desteği**: Birden fazla cihazla aynı anda mesh ağı oluşturma
- **Mesaj yayılımı (Flooding)**: Gönderilen mesajlar ağdaki tüm cihazlara ulaşır

### 🚨 Deprem Uyarı Sistemi
- **Anlık alarm**: Deprem uyarısı geldiğinde otomatik sesli ve görsel uyarı
- **Titreşim ve el feneri**: Dikkat çekmek için titreşim ve flaş ışığı
- **Düdük sesi**: Enkaz altında ses çıkarmak için acil düdük özelliği
- **Otomatik yardım çağrısı**: 15 saniye içinde yanıt verilmezse otomatik konum gönderimi

### 💬 Mesh Chat
- **Offline mesajlaşma**: İnternet olmadan yakındaki cihazlarla iletişim
- **Cihaz listesi**: Bağlı cihazları görüntüleme
- **Güvenli iletişim**: Şifreli mesaj alışverişi

### 📍 Yardım İstekleri
- **Konum paylaşımı**: GPS koordinatlarıyla birlikte yardım çağrısı
- **Harita entegrasyonu**: OpenStreetMap ile offline harita desteği
- **Kurtarılma durumu**: Yardım taleplerinin durumunu takip etme
- **Gateway sistemi**: İnternet erişimi olan cihazlar üzerinden sunucuya veri senkronizasyonu

### 📚 Offline Rehber
- **İlk yardım bilgileri**: Temel ilk yardım teknikleri
- **Deprem anında yapılacaklar**: Hayat kurtaran bilgiler
- **Su ve gıda yönetimi**: Afet sonrası kaynak yönetimi
- **Temel Hayat Desteği (CPR)**: Adım adım CPR rehberi

### 🔔 Arka Plan Servisi
- **Foreground Task**: Uygulama kapatılsa bile mesh ağı aktif kalır
- **Bildirim sistemi**: Önemli uyarılar ve mesajlar için anlık bildirimler
- **Heartbeat servisi**: Cihaz durumunun sürekli güncellenmesi

---

## 🏗️ Teknik Mimari

```
lib/
├── core/
│   ├── constants/          # Uygulama sabitleri
│   ├── models/             # Veri modelleri (MeshMessage vb.)
│   ├── services/           # Servis katmanı
│   │   ├── native_mesh_service.dart    # Native Android mesh bağlantısı
│   │   ├── gateway_service.dart        # İnternet-mesh köprüsü
│   │   ├── chat_service.dart           # Mesajlaşma servisi
│   │   ├── heartbeat_service.dart      # Cihaz durumu takibi
│   │   ├── notification_service.dart   # Bildirim yönetimi
│   │   └── ...
│   ├── theme/              # Uygulama teması
│   └── utils/              # Yardımcı fonksiyonlar
├── features/
│   ├── alert/              # Deprem uyarı ekranları
│   ├── chat/               # Mesh chat özelliği
│   ├── dashboard/          # Ana panel
│   ├── offline_guide/      # Offline rehber ekranları
│   ├── onboarding/         # Kullanıcı kayıt akışı
│   └── settings/           # Ayarlar
└── main.dart
```

---

## 🛠️ Kullanılan Teknolojiler

| Kategori | Teknoloji |
|----------|-----------|
| **Framework** | Flutter 3.10.4+ |
| **Dil** | Dart |
| **Veritabanı** | SQLite (sqflite), Firebase Firestore |
| **P2P İletişim** | Android Nearby Connections API |
| **Harita** | Flutter Map + OpenStreetMap |
| **Konum** | Geolocator |
| **Bildirimler** | Flutter Local Notifications |
| **Ses** | Audioplayers |
| **Arka Plan** | Flutter Foreground Task |

---

## 📦 Bağımlılıklar

```yaml
dependencies:
  # Firebase
  firebase_core: ^4.3.0
  cloud_firestore: ^6.1.1
  
  # P2P & Networking
  nearby_connections: ^4.3.0
  connectivity_plus: ^6.1.4
  dio: ^5.4.0
  
  # Location & Maps
  geolocator: ^13.0.2
  flutter_map: ^8.2.2
  latlong2: ^0.9.1
  
  # UI & UX
  google_fonts: ^6.3.3
  animate_do: ^4.2.0
  
  # Device Features
  battery_plus: ^6.2.1
  torch_light: ^1.1.0
  vibration: ^3.1.5
  audioplayers: ^6.5.1
  
  # Background Services
  flutter_foreground_task: ^9.1.0
  flutter_local_notifications: ^19.2.1
  
  # Storage
  shared_preferences: ^2.5.4
  sqflite: ^2.4.2
```

---

## 🚀 Kurulum

### Gereksinimler
- Flutter SDK 3.10.4 veya üzeri
- Android Studio / VS Code
- Android cihaz veya emülatör (API 21+)

### Adımlar

1. **Repoyu klonlayın**
   ```bash
   git clone https://github.com/[username]/lifelink.git
   cd lifelink
   ```

2. **Bağımlılıkları yükleyin**
   ```bash
   flutter pub get
   ```

3. **Firebase yapılandırması** (opsiyonel - Gateway özelliği için)
   - Firebase Console'dan proje oluşturun
   - `google-services.json` dosyasını `android/app/` klasörüne ekleyin

4. **Uygulamayı çalıştırın**
   ```bash
   flutter run
   ```
---

## 🎯 Kullanım Senaryoları

### Senaryo 1: Deprem Anında
1. Kullanıcı deprem uyarısı alır
2. Uygulama otomatik olarak alarm ekranını açar
3. "Güvendeyim" veya "Güvende Değilim" seçeneği sunulur
4. 15 saniye içinde yanıt verilmezse otomatik yardım çağrısı gönderilir

### Senaryo 2: Enkaz Altında İletişim
1. İnternet olmadan mesh ağı üzerinden mesaj gönderimi
2. Konum bilgisi otomatik olarak paylaşılır
3. Düdük özelliği ile sesli yardım çağrısı

### Senaryo 3: Kurtarma Ekibi Koordinasyonu
1. Dashboard'da aktif yardım taleplerini görüntüleme
2. Harita üzerinde konumları takip
3. Kurtarma durumunu güncelleme

---

## 👥 Ekip

| İsim | Rol |
|------|-----|
| **Mehmet Ali Dönmez** | Main |
| **Baver Arslanargun** | Connection & Main Database|
| **Memduh Alpsoy** | Chat özelliği & Local Database |
| **Merve Canpolat** | Tasarım |

---

## 🏆 BANU AppJam 2025

Bu proje, **48 saatlik BANU AppJam 2025** hackathon'unda geliştirilmiştir. 

Amacımız, afet anlarında iletişim altyapısının çöktüğü durumlarda bile insanların birbirleriyle bağlantıda kalmasını sağlayarak hayat kurtarmaktır.

---

## 📄 Lisans

Bu proje MIT Lisansı altında lisanslanmıştır. Detaylar için [LICENSE](LICENSE) dosyasına bakınız.

---
