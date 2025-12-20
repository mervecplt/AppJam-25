# 🌐 Gateway Özelliği - Kullanım Kılavuzu

## 📋 Genel Bakış

Mesh network'ünüze **Firebase Firestore** ile internet gateway özelliği eklendi! Artık:

✅ Internet bağlantısı olan cihazlar otomatik olarak **gateway** olur  
✅ Mesh mesajları hem P2P hem de **Firestore**'a gönderilir  
✅ Firestore'dan gelen mesajlar mesh network'üne **otomatik relay** edilir  
✅ Offline durumda mesajlar **kuyruğa alınır** ve internet geldiğinde gönderilir  
✅ **Realtime snapshots** - Mesajlar Firestore üzerinden anında senkronize olur  
✅ **Complex queries** - Kullanıcıya, mesaj tipine göre filtreleme  

---

## 🔥 Firestore Setup

**ÖNEMLİ:** Firestore yapılandırması için `FIREBASE_SETUP.md` dosyasını oku!

Hızlı adımlar:
1. Firebase Console'da proje oluştur
2. **Cloud Firestore** ekle (Realtime Database DEĞİL!)
3. Test mode'da başlat
4. Lokasyon: **asia-southeast1** (Singapur)
5. `google-services.json` zaten mevcut (✅)
6. `flutter pub get` tamamlandı (✅)

---

## 🏗️ Yeni Mimari

### 📦 Modüller

```
lib/
├── main.dart                      # Ana uygulama + UI
├── models/
│   └── mesh_message.dart         # Mesaj veri modeli
└── services/
    ├── connectivity_service.dart  # Internet kontrolü
    ├── gateway_service.dart       # Mesh ↔ API köprüsü
    └── api_service.dart          # HTTP sunucu iletişimi
```

---

## 🔧 Kurulum

### 1️⃣ API Endpoint Ayarla

`lib/services/api_service.dart` dosyasını aç ve `baseUrl` değişkenini düzenle:

```dart
static const String baseUrl = 'https://your-api-endpoint.com/api';
```

### 2️⃣ Paketleri Yükle

```powershell
flutter pub get
```

### 3️⃣ Uygulamayı Çalıştır

```powershell
flutter run
```

---

## 📡 Firestore Database Yapısı

Firebase Console → Firestore → Data:

```
mesh_messages/
  ├─ uuid-abc123/
  │   ├─ id: "uuid-abc123"
  │   ├─ v: 1
  │   ├─ type: "DURUM"
  │   ├─ code: "GÜVENDEYIM"
  │   ├─ sender: "Ahmet"
  │   ├─ ts: 1703097234567
  │   ├─ ttlSec: 1800
  │   └─ metadata: {}
  └─ uuid-def456/
      └─ ...
```

### 🔍 Gelişmiş Sorgular

Firestore sayesinde artık mesajları filtreleyebilirsin:

```dart
// Sadece YARDIM mesajları
fetchMessagesByCode('YARDIM')

// Belirli kullanıcının mesajları
fetchMessagesBySender('Ahmet')

// Son 100 mesaj
fetchNewMessages(limit: 100)
```

---

## 🎯 Özellikler

### 🌐 Gateway Aktif Göstergesi
UI'da yeşil banner görünür:
```
🌐 Gateway Aktif - İnternet bağlantısı var
```

### 📦 Offline Kuyruk
Internet yoksa:
```
📦 Offline Mode - 3 mesaj kuyrukta
```

### 📊 Mesaj Akışı

```
┌─────────────┐
│  Telefon A  │ ──┐
│ (Internet)  │   │
│  GATEWAY    │   │
└─────────────┘   │
       │          │
       ↓          ↓
  ┌──────────┐  ┌─────────┐
  │   Cloud  │  │Telefon B│
  │Firestore │  │ (Mesh)  │
  │ (NoSQL)  │  └─────────┘
  └──────────┘       │
       │             ↓
       │        ┌─────────┐
       └───────>│Telefon C│
                │ (Mesh)  │
                └─────────┘
```

**Akış:**
1. Telefon A "YARDIM" mesajı gönderir
2. ✅ Mesh: B ve C'ye iletilir (P2P)
3. ✅ Firestore: Cloud'a yazılır (sub-100ms)
4. Diğer gateway'ler Firestore'u realtime dinler
5. Yeni mesaj geldiğinde kendi mesh'lerine relay eder
6. ✅ Offline cache: Internet kesilse bile mesajlar korunur

---

## 🔄 Otomatik Senkronizasyon

Her **15 saniyede bir**:
- ✅ Bekleyen mesajlar sunucuya gönderilir
- ✅ Sunucudan yeni mesajlar çekilir
- ✅ Yeni mesajlar mesh network'üne relay edilir

---

## 🚨 Mesaj Tipleri

### DURUM Mesajları
- **GÜVENDEYIM** → Yeşil buton
- **YARDIM** → Kırmızı buton

### Mesaj JSON Formatı
```dart
class MeshMessage {
  final String id;           // Unique ID
  final int version;         // Protocol version
  final String type;         // "DURUM", "KONUM", vb.
  final String code;         // "GÜVENDEYIM", "YARDIM"
  final String sender;       // Gönderen ismi
  final int timestamp;       // Unix timestamp (ms)
  final int ttlSeconds;      // Time to live
  final Map<String, dynamic> metadata; // Ekstra veri
}
```

---

## 🐛 Test Senaryoları

### ✅ Test 1: Gateway Detection
1. Telefonu WiFi'ye bağla
2. Uygulamayı aç
3. **Beklenen:** Yeşil "🌐 Gateway Aktif" banner görünür

### ✅ Test 2: Offline Queue
1. Telefonu uçak moduna al
2. "YARDIM" butonuna bas
3. **Beklenen:** Turuncu "📦 Offline Mode - 1 mesaj kuyrukta"
4. WiFi'yi aç
5. **Beklenen:** Log'da "🌐 API: YARDIM sent" görünür

### ✅ Test 3: Server → Mesh Relay
1. Sunucuya manuel mesaj ekle
2. **Beklenen:** 15 saniye içinde log'da "📥 API: [mesaj] from [sender]"
3. **Beklenen:** Mesh'teki diğer cihazlar mesajı alır

---

## ⚙️ Yapılandırma

### GatewayService Ayarları
```dart
// Senkronizasyon aralığını değiştir
gateway.startSync(
  interval: Duration(seconds: 30), // Varsayılan: 15
  onMessageFromServer: (msg) { ... }
);
```

### ConnectivityService Ayarları
```dart
// lib/services/connectivity_service.dart
Timer.periodic(const Duration(seconds: 10), ...); // Internet check aralığı
```

---

## 📝 TODO / İyileştirmeler

- [ ] Server endpoint'i environment variable'dan oku
- [ ] WebSocket ile real-time sync (HTTP polling yerine)
- [ ] Mesaj önceliklendirme (YARDIM > GÜVENDEYIM)
- [ ] Offline kuyruk boyut limiti (bellek koruma)
- [ ] GPS konum desteği (`type: "KONUM"`)
- [ ] Mesaj şifreleme (end-to-end encryption)
- [ ] QR kod ile cihaz pairing

---

## 🎉 Başarıyla Tamamlandı!

Artık mesh network'ün hem **peer-to-peer** hem de **internet üzerinden** çalışıyor!

**Sorular için:** Developer README'yi oku veya kod yorumlarına bak.
