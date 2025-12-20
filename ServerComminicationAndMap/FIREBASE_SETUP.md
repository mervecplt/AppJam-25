# 🔥 Firebase Firestore Kurulum

## ✅ Yapılan Değişiklikler

### 1. Firestore Paketi Eklendi
```yaml
dependencies:
  firebase_core: ^3.8.1
  cloud_firestore: ^5.6.12  # Realtime DB yerine Firestore!
  firebase_auth: ^5.3.3
```

### 2. API Service Firestore'a Geçti
- ❌ Firebase Realtime Database kaldırıldı
- ✅ **Cloud Firestore** - Modern NoSQL database
- ✅ Daha esnek sorgular (where, orderBy, limit)
- ✅ Offline persistence (otomatik)
- ✅ Compound queries (çoklu filtre)

### 3. Yeni Özellikler
✅ **Realtime snapshots** - Anlık güncellemeler  
✅ **Batch operations** - Toplu silme/güncelleme  
✅ **Complex queries** - sender, code, timestamp filtreleri  
✅ **Auto-indexing** - Hızlı sorgular  
✅ **Better scaling** - Milyonlarca doküman destekler  

---

## 🚀 Firebase Kurulum Adımları

### Adım 1: Firebase Console'da Proje Oluştur
1. https://console.firebase.google.com/ adresine git
2. "Add project" tıkla
3. Proje adı: `mesh-network-emergency` (veya istediğin isim)
4. Google Analytics: İsteğe bağlı
5. "Create project" tıkla

### Adım 2: Android App Ekle
1. Firebase Console'da ⚙️ → Project settings
2. "Add app" → Android (robot icon)
3. **Android package name**: `com.example.banuappjam2025`
   - Kontrol için: `android/app/build.gradle.kts` → `namespace` değerini kullan
4. App nickname: `Mesh Network`
5. "Register app" tıkla
6. **google-services.json** indir
7. Dosyayı `android/app/` klasörüne kopyala (✅ zaten var)

### Adım 3: Cloud Firestore Oluştur
1. Firebase Console → Build → **Cloud Firestore** (Realtime Database DEĞİL!)
2. "Create database" tıkla
3. **Lokasyon seç**: 
   - Önerilen: **asia-south1** (Mumbai) veya **asia-southeast1** (Singapur)
   - En yakın lokasyon performans için önemli!
4. Security mode → **Start in test mode** (geliştirme için)
   ```javascript
   rules_version = '2';
   service cloud.firestore {
     match /databases/{database}/documents {
       match /{document=**} {
         allow read, write: if true;
       }
     }
   }
   ```
5. "Create" tıkla

### Adım 4: Firestore Indexes (Otomatik)
Firestore otomatik olarak index oluşturur, ama custom index gerekirse:

1. Firebase Console → Firestore → Indexes
2. "Add index" tıkla (gerekirse)
3. Collection: `mesh_messages`
4. Fields:
   - `ts` → Descending
   - `code` → Ascending (opsiyonel)

**Not:** İlk sorgu çalıştırıldığında gerekli index'ler otomatik önerilir!

### Adım 5: Security Rules (Production için)

Test tamamlandıktan sonra güvenli rules kullan:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Mesh mesajları collection
    match /mesh_messages/{messageId} {
      // Herkes okuyabilir
      allow read: if true;
      
      // Sadece authenticated kullanıcılar yazabilir
      allow create: if request.auth != null
                    && request.resource.data.keys().hasAll(['id', 'v', 'type', 'code', 'sender', 'ts', 'ttlSec'])
                    && request.resource.data.v == 1
                    && request.resource.data.ts is number
                    && request.resource.data.ttlSec is number;
      
      // Kimse güncelleyemez veya silemez (cleanup hariç)
      allow update, delete: if false;
    }
  }
}
```

### Adım 6: iOS Setup (İsteğe bağlı)
1. Firebase Console → Add iOS app
2. Bundle ID: `com.example.banuappjam2025`
3. GoogleService-Info.plist → `ios/Runner/` klasörüne kopyala

---

## 🧪 Test

### 1. Paketleri Yükle
```powershell
flutter pub get
```

### 2. Uygulamayı Çalıştır
```powershell
flutter run
```

### 3. Firebase Console'da İzle
- Realtime Database → Data sekmesi
- `mesh_messages/` node'una mesaj gelince göreceksin:
  ```
  mesh_messages/
    ├─ uuid-1234/
    │   ├─ id: "uuid-1234"
    │   ├─ type: "DURUM"
    │   ├─ code: "GÜVENDEYIM"
    │   ├─ sender: "Ahmet"
    │   ├─ ts: 1703097234567
    │   └─ ttlSec: 1800
    └─ uuid-5678/
        └─ ...
  ```

---

## 📊 Firestore Database Yapısı

Firebase Console → Firestore → Data:

```
mesh_messages (collection)
  └─ {messageId} (document)
      ├─ id: "uuid-abc123"
      ├─ v: 1
      ├─ type: "DURUM"
      ├─ code: "GÜVENDEYIM"
      ├─ sender: "Ahmet"
      ├─ ts: 1703097234567
      ├─ ttlSec: 1800
      └─ metadata: {}
```

**Document ID = Message ID** (kolay erişim için)

---

## 🎯 Firestore vs Realtime Database

### ✅ Firestore Avantajları:

| Özellik | Firestore | Realtime DB |
|---------|-----------|-------------|
| Sorgular | ✅ Complex (where + orderBy) | ⚠️ Sınırlı |
| Ölçeklenebilirlik | ✅ Otomatik | ⚠️ Manuel |
| Offline cache | ✅ Daha iyi | ✅ Var |
| Fiyatlandırma | ✅ Okuma/yazma bazlı | ⚠️ Bandwidth bazlı |
| Indexes | ✅ Otomatik | ❌ Yok |
| Batch operations | ✅ Var (500 limit) | ❌ Yok |
| Security rules | ✅ Daha güçlü | ⚠️ Basit |

### 🚀 Firestore Kullanım Örnekleri:

```dart
// 1. Sadece YARDIM mesajlarını al
ApiService.fetchMessagesByCode('YARDIM');

// 2. Belirli kullanıcının mesajları
ApiService.fetchMessagesBySender('Ahmet');

// 3. Son 100 mesaj (timestamp'e göre)
ApiService.fetchNewMessages(limit: 100);

// 4. Realtime dinleme
ApiService.listenToNewMessages().listen((msg) {
  print('Yeni mesaj: ${msg.code}');
});

// 5. Toplu silme (batch)
ApiService.cleanExpiredMessages(); // 500 mesaj/batch
```

---

## 🎯 Özellikler

### Otomatik Senkronizasyon
- Her **15 saniyede** Firebase'den yeni mesajlar çekilir
- Yeni mesaj geldiğinde mesh network'e relay edilir

### Offline Queue
- Internet yoksa mesajlar **local queue**'ya alınır
- Bağlantı gelince otomatik gönderilir

### TTL Cleanup
- `cleanExpiredMessages()` eski mesajları temizler
- TTL süresi dolmuş mesajlar Firebase'den silinir

### Realtime Listener (Opsiyonel)
```dart
// Gateway service'te kullan:
ApiService.listenToNewMessages().listen((message) {
  print('🔥 Realtime: ${message.code}');
  // Anında mesh'e relay et
});
```

---

## 🔒 Güvenlik

### Production Rules Örneği
```json
{
  "rules": {
    "mesh_messages": {
      ".read": true,
      ".write": "auth != null",
      ".indexOn": ["ts"],
      "$messageId": {
        ".validate": "newData.hasChildren(['id', 'v', 'type', 'code', 'sender', 'ts', 'ttlSec']) && 
                      newData.child('v').val() === 1 && 
                      newData.child('ts').isNumber() && 
                      newData.child('ttlSec').isNumber()"
      }
    }
  }
}
```

### Authentication (İsteğe bağlı)
```dart
// Anonim auth ile yazma izni:
import 'package:firebase_auth/firebase_auth.dart';

await FirebaseAuth.instance.signInAnonymously();
```

---

## 🐛 Hata Giderme

### "google-services.json not found"
```powershell
# Dosyayı doğru yere kopyala:
Copy-Item google-services.json android\app\
```

### "Default FirebaseApp not initialized"
```dart
// main.dart'ta Firebase.initializeApp() çağrıldığından emin ol
await Firebase.initializeApp();
```

### "Permission denied"
- Firebase Console → Realtime Database → Rules
- Test mode'da `.read: true, .write: true` olmalı

### Mesajlar görünmüyor
1. Internet bağlantısını kontrol et
2. Firebase Console'da Data sekmesine bak
3. Debug log'lara bak: `flutter logs`

---

## 📈 Performans

- **Mesaj limiti**: 100,000 mesaj/gün (Spark plan - ücretsiz)
- **Bağlantı**: 100 eşzamanlı (Spark plan)
- **Depolama**: 1 GB (Spark plan)

### Optimize Etmek İçin
- TTL'i 30 dakika yap (`ttlSec: 1800`)
- Periyodik cleanup çalıştır
- Eski mesajları Cloud Functions ile otomatik sil

---

## ✅ Kurulum Tamamlandı!

Artık mesh network'ün Firebase üzerinden senkronize oluyor! 🎉
