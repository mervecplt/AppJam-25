import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:firebase_core/firebase_core.dart';
import 'models/mesh_message.dart';
import 'services/connectivity_service.dart';
import 'services/gateway_service.dart';
import 'services/location_service.dart';
import 'screens/map_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Firebase'i başlat
  try {
    await Firebase.initializeApp();
    print('🔥 Firebase initialized successfully');
  } catch (e) {
    print('⚠️ Firebase initialization failed: $e');
    print('   Gateway features will be disabled');
  }
  
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: NearbyLab(),
    );
  }
}

class NearbyLab extends StatefulWidget {
  const NearbyLab({super.key});

  @override
  State<NearbyLab> createState() => _NearbyLabState();
}

class _NearbyLabState extends State<NearbyLab> {
  final Strategy strategy = Strategy.P2P_CLUSTER;

  // Bağlı cihazları takip et
  final Map<String, String> endpoints = {}; // cihaz id -> cihaz adı
  final Map<String, bool> connected = {}; // cihaz id -> bağlı mı?
  String? selectedId;

  // Görülen mesajları takip et (tekrar iletmemek için)
  final Set<String> seenMessages = {};

  // Mesaj sayaçları (istatistik için)
  int sentCount = 0;
  int receivedCount = 0;
  int relayedCount = 0; // başkası için iletilen mesajlar

  // Ağdaki toplam cihaz sayısı tahmini
  final Set<String> knownDevices = {};

  final List<String> logs = [];

  // Kullanıcının kendi ismi
  String myName = "Kişi-${DateTime.now().millisecondsSinceEpoch % 100}";
  final TextEditingController nameController = TextEditingController();

  // Bağlantı kilidi - aynı anda sadece 1 bağlantı işlemi
  bool isBusy = false;

  // MOD SEÇİMİ: internet (öncelik), bluetooth, hybrid (ikisi birden)
  String connectionMode = "internet"; // "internet", "bluetooth", "hybrid"

  // YETKİLİ MODU: Kurtarıcı/Ekip üyesi modu
  bool isAuthority = false;
  
  // Yardım talepleri listesi (sadece yetkili modda kullanılır)
  final List<MeshMessage> helpRequests = [];
  
  // Yardım durumu: Kullanıcının kendi yardım talebi durumu
  bool isRequestingHelp = false; // Yardım talep ediyor mu?
  String? helpRequestId; // Yardım talebinin ID'si (iptal için)

  // CHAT
  final List<MeshMessage> chatMessages = [];
  final TextEditingController chatController = TextEditingController();
  final ScrollController chatScrollController = ScrollController();

  // Gateway servisleri
  final GatewayService gateway = GatewayService();
  final ConnectivityService connectivity = ConnectivityService();
  final LocationService locationService = LocationService();
  
  // UI güncelleme timer'ı (gateway durumu için)
  Timer? _uiUpdateTimer;

  // Güvenli substring helper
  String safeSubstring(String str, int maxLength) {
    if (str.length <= maxLength) return str;
    return str.substring(0, maxLength);
  }

  @override
  void initState() {
    super.initState();
    nameController.text = myName;
    
    // UI güncelleme timer'ı (gateway durumu değişince UI'ı yenile)
    _uiUpdateTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
    
    // Varsayılan mod Internet - hemen başlat
    // initState'te async çağrı yapamayız, bu yüzden Future.microtask kullan
    Future.microtask(() {
      if (connectionMode == "internet") {
        _startInternetMode();
      } else if (connectionMode == "hybrid") {
        _startHybridMode();
      }
    });
  }

  @override
  void dispose() {
    _uiUpdateTimer?.cancel();
    gateway.stopSync();
    connectivity.stopMonitoring();
    nameController.dispose();
    super.dispose();
  }

  void addLog(String s, {bool isImportant = false}) {
    final t = TimeOfDay.now();
    final ts =
        "${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${DateTime.now().second.toString().padLeft(2, '0')}";
    final prefix = isImportant ? "⭐" : "•";
    setState(() => logs.insert(0, "$prefix [$ts] $s"));
  }

  void clearLogs() => setState(logs.clear);

  // Mesaj benzersiz ID oluştur
  String createMessageId() {
    return "${DateTime.now().millisecondsSinceEpoch}_${DateTime.now().microsecond}";
  }

  Future<void> requestPerms() async {
    await [
      Permission.nearbyWifiDevices,
      Permission.bluetoothScan,
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
  }

  Future<void> startAdvertise() async {
    // Internet-only modda Bluetooth'a izin verme
    if (connectionMode == "internet") {
      addLog("⚠️ Internet modunda Bluetooth kullanılamaz", isImportant: true);
      return;
    }
    
    await requestPerms();

    final ok = await Nearby().startAdvertising(
      myName, // Kullanıcının ismini kullan
      strategy,
      onConnectionInitiated: (id, info) async {
        addLog("🔗 Gelen bağlantı: ${info.endpointName}", isImportant: true);
        setState(() => knownDevices.add(info.endpointName));

        await Nearby().acceptConnection(
          id,
          onPayLoadRecieved: (endid, payload) {
            final b = payload.bytes;
            if (b == null) return;
            handleIncomingMessage(endid, utf8.decode(b));
          },
          onPayloadTransferUpdate: (_, __) {},
        );
      },
      onConnectionResult: (id, status) {
        if (status == Status.CONNECTED) {
          addLog(
            "✅ Bağlantı kuruldu: ${endpoints[id] ?? safeSubstring(id, 8)}",
            isImportant: true,
          );
          setState(() {
            connected[id] = true;
            // İstatistikleri SIFIRLAMA - toplam sayıyı görelim
          });
        } else {
          addLog("❌ Bağlantı başarısız: $status");
          setState(() => connected[id] = false);
        }
      },
      onDisconnected: (id) {
        addLog("⚠️ Bağlantı koptu: ${endpoints[id] ?? safeSubstring(id, 8)}");
        setState(() => connected[id] = false);
      },
    );

    addLog(
      ok
          ? "📡 Yayın başlatıldı (diğer cihazlar seni görebilir)"
          : "❌ Yayın başlatılamadı",
      isImportant: true,
    );
  }

  Future<void> startDiscover() async {
    // Internet-only modda Bluetooth'a izin verme
    if (connectionMode == "internet") {
      addLog("⚠️ Internet modunda Bluetooth kullanılamaz", isImportant: true);
      return;
    }
    
    await requestPerms();

    try {
      final ok = await Nearby().startDiscovery(
        "Deprem",
        strategy,
        onEndpointFound: (id, name, serviceId) async {
          addLog("👀 Cihaz bulundu: $name", isImportant: true);
          setState(() {
            endpoints[id] = name;
            knownDevices.add(name);
            selectedId ??= id;
          });

          // NOT: Otomatik bağlanma KALDIRILDı!
          // Mesh network'te her gördüğüne bağlanmak gerekmez.
          // Kullanıcı "Hepsine Bağlan" butonuna basarsa bağlanır.
          // Bu şekilde radyo kilit hatası (PlatformException) önlenir.
        },
        onEndpointLost: (id) {
          // ÖNEMLI: Eğer bu cihaza zaten bağlıysak, tarama listesinden kaybolması önemli değil.
          // Bağlı cihazları silme! Sadece onDisconnected gerçek kopmaları bildirir.
          if (connected[id] == true) {
            addLog(
              "ℹ️ Tarama listesinden düştü (ama hala bağlı): ${endpoints[id] ?? 'Bilinmeyen'}",
            );
            return; // Fonksiyonu kes, silme işlemi yapma
          }

          // Eğer bağlı değilsek, gerçekten menzilden çıkmıştır
          addLog("📵 Cihaz menzilden çıktı: ${endpoints[id] ?? 'Bilinmeyen'}");
          setState(() {
            endpoints.remove(id);
            if (selectedId == id) {
              selectedId = endpoints.keys.isNotEmpty
                  ? endpoints.keys.first
                  : null;
            }
          });
        },
      );

      addLog(
        ok
            ? "🔍 Tarama başlatıldı (yakındaki cihazlar aranıyor)"
            : "❌ Tarama başlatılamadı",
        isImportant: true,
      );
    } catch (e) {
      addLog("❌ Tarama hatası: $e");
    }
  }

  Future<void> sendChatMessage(String text) async {
    if (text.trim().isEmpty) return;

    final msg = MeshMessage(
      id: createMessageId(),
      type: 'CHAT',
      code: 'TEXT',
      sender: myName,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      metadata: {'text': text},
    );

    // Listeye ekle
    setState(() {
      chatMessages.add(msg);
      chatController.clear();
    });
    
    // Scroll to bottom
    Future.delayed(const Duration(milliseconds: 100), () {
      if (chatScrollController.hasClients) {
        chatScrollController.animateTo(
          chatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });

    final jsonStr = jsonEncode(msg.toJson());

    // Bluetooth ile gönder
    if (connectionMode == "bluetooth" || connectionMode == "hybrid") {
      await relayMessageToOthers(jsonStr, "me");
    }
    
    // Internet ile gönder (Gateway)
    if ((connectionMode == "internet" || connectionMode == "hybrid") && gateway.isGatewayActive) {
      gateway.sendToServer(msg);
    }
  }

  // Mesaj geldiğinde çalışır - MESH network mantığı burada
  void handleIncomingMessage(String fromId, String msgRaw) {
    try {
      // FormatException önleme: Boş veya geçersiz mesaj kontrolü
      if (msgRaw.trim().isEmpty) {
        addLog("⚠️ Boş mesaj alındı");
        return;
      }

      final msg = jsonDecode(msgRaw) as Map<String, dynamic>;
      final msgId = msg['id'] as String?;

      if (msgId == null) {
        addLog("⚠️ Geçersiz mesaj (ID yok)");
        return;
      }

      // Bu mesajı daha önce gördük mü?
      if (seenMessages.contains(msgId)) {
        addLog("🔄 Tekrar mesaj (atlıyorum): ${safeSubstring(msgId, 8)}...");
        return;
      }

      // Yeni mesaj - kaydet
      seenMessages.add(msgId);
      setState(() => receivedCount++);

      final msgType = msg['type'] ?? 'UNKNOWN';
      final code = msg['code'] ?? '';
      final sender = msg['sender'] ?? 'Bilinmeyen';
      final target = msg['target'] as String?;

      addLog("📨 YENİ MESAJ: $sender -> $msgType/$code", isImportant: true);

      // KURTARILDI mesajı gelirse ve bana gönderildiyse (Bluetooth üzerinden)
      if (code == "KURTARILDI" && target == myName) {
        addLog("🚑 KURTARILDIN! $sender seni kurtardı", isImportant: true);
        setState(() {
          isRequestingHelp = false;
          helpRequestId = null;
        });
      }

      // Yetkili modda YARDIM mesajlarını listeye ekle
      if (isAuthority && code == "YARDIM") {
        final meshMsg = MeshMessage.fromJson(msg);
        // Zaten listede var mı kontrol et
        if (!helpRequests.any((r) => r.id == meshMsg.id)) {
          setState(() => helpRequests.add(meshMsg));
          addLog("🚨 YETKİLİ: Yeni yardım talebi - $sender", isImportant: true);
        }
      }

      // CHAT mesajlarını listeye ekle
      if (msgType == 'CHAT') {
        final meshMsg = MeshMessage.fromJson(msg);
        setState(() {
          chatMessages.add(meshMsg);
        });
        // Scroll to bottom
        Future.delayed(const Duration(milliseconds: 100), () {
          if (chatScrollController.hasClients) {
            chatScrollController.animateTo(
              chatScrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            );
          }
        });
      }

      // SADECE Internet modundaysa API'ye gönder
      if ((connectionMode == "internet" || connectionMode == "hybrid") && 
          gateway.isGatewayActive) {
        final meshMsg = MeshMessage.fromJson(msg);
        gateway.sendToServer(meshMsg);
      }

      // SADECE Bluetooth/Hybrid modundaysa mesh'e relay et
      if (connectionMode == "bluetooth" || connectionMode == "hybrid") {
        relayMessageToOthers(msgRaw, fromId);
      }
    } catch (e) {
      addLog("❌ Mesaj işleme hatası: $e");
      addLog("   Ham mesaj: ${msgRaw.substring(0, msgRaw.length > 50 ? 50 : msgRaw.length)}...");
    }
  }

  // Mesajı diğer cihazlara ilet (MESH network)
  Future<void> relayMessageToOthers(String msg, String exceptId) async {
    final targets = connected.entries
        .where((e) => e.value == true && e.key != exceptId)
        .map((e) => e.key)
        .toList();

    if (targets.isEmpty) {
      addLog("ℹ️ Mesaj iletilecek başka cihaz yok");
      return;
    }

    for (final id in targets) {
      try {
        await Nearby().sendBytesPayload(id, utf8.encode(msg));
        setState(() => relayedCount++);
      } catch (e) {
        addLog("⚠️ İletim hatası ($id): $e");
      }
    }

    addLog("🔀 Mesaj ${targets.length} cihaza iletildi", isImportant: true);
  }

  Future<void> connectSelected() async {
    final id = selectedId;
    if (id == null) {
      addLog("⚠️ Önce bir cihaz seç");
      return;
    }
    await connectToDevice(id);
  }

  Future<void> connectToDevice(String id) async {
    // Eğer zaten bir işlem yapılıyorsa veya zaten bağlıysa iptal et
    if (isBusy || connected[id] == true) {
      addLog("⏳ Meşgul veya zaten bağlı: ${safeSubstring(id, 8)}");
      return;
    }

    setState(() => isBusy = true); // Kilidi aç

    try {
      addLog("🔌 Bağlanıyor: ${endpoints[id] ?? safeSubstring(id, 8)}...");

      await Nearby().requestConnection(
        myName, // Kullanıcının ismini kullan
        id,
        onConnectionInitiated: (id, info) async {
          addLog("🔗 Bağlantı onaylanıyor: ${info.endpointName}");
          setState(() => knownDevices.add(info.endpointName));

          await Nearby().acceptConnection(
            id,
            onPayLoadRecieved: (endid, payload) {
              final b = payload.bytes;
              if (b == null) return;
              handleIncomingMessage(endid, utf8.decode(b));
            },
            onPayloadTransferUpdate: (_, __) {},
          );
        },
        onConnectionResult: (id, status) {
          setState(() => isBusy = false); // İşlem bitti, kilidi kaldır

          if (status == Status.CONNECTED) {
            addLog(
              "✅ Bağlandı: ${endpoints[id] ?? safeSubstring(id, 8)}",
              isImportant: true,
            );
            setState(() => connected[id] = true);
          } else {
            addLog("❌ Bağlantı başarısız: $status");
            setState(() => connected[id] = false);
          }
        },
        onDisconnected: (id) {
          addLog("⚠️ Bağlantı koptu: ${endpoints[id] ?? safeSubstring(id, 8)}");
          setState(() => connected[id] = false);
        },
      );
    } catch (e) {
      setState(() => isBusy = false); // Hata olursa kilidi kaldır
      addLog("❌ Bağlantı hatası: $e");
    }
  }

  Future<void> disconnectSelected() async {
    final id = selectedId;
    if (id == null) {
      addLog("⚠️ Önce bir cihaz seç");
      return;
    }
    try {
      await Nearby().disconnectFromEndpoint(id);
      addLog("🔌 Bağlantı kesiliyor: ${endpoints[id] ?? safeSubstring(id, 8)}");
      setState(() => connected[id] = false);
    } catch (e) {
      addLog("❌ Bağlantı kesme hatası: $e");
    }
  }

  Future<void> stopAll() async {
    try {
      await Nearby().stopDiscovery();
      await Nearby().stopAdvertising();
      await Nearby().stopAllEndpoints();
      addLog("🛑 Tüm bağlantılar durduruldu", isImportant: true);
      setState(() {
        endpoints.clear();
        connected.clear();
        selectedId = null;
        seenMessages.clear();
        sentCount = 0;
        receivedCount = 0;
        relayedCount = 0;
      });
    } catch (e) {
      addLog("❌ Durdurma hatası: $e");
    }
  }

  Future<void> sendSafe() async {
    // Mod kontrolü - sadece aktif modlarda gönder
    if (connectionMode == "internet") {
      await sendSafeInternet();
    } else if (connectionMode == "bluetooth") {
      await sendSafeBluetooth();
    } else {
      // Hybrid: Her ikisine de gönder
      await sendSafeBluetooth();
      await sendSafeInternet();
    }
  }

  Future<void> sendSafeBluetooth() async {
    final targets = connected.entries
        .where((e) => e.value == true)
        .map((e) => e.key)
        .toList();
    if (targets.isEmpty) {
      addLog("⚠️ Bağlı cihaz yok - Bluetooth mesaj gönderilemedi");
      return;
    }

    final msgId = createMessageId();
    final msg = jsonEncode({
      "id": msgId,
      "v": 1,
      "type": "DURUM",
      "code": "GÜVENDEYIM",
      "sender": myName,
      "ts": DateTime.now().millisecondsSinceEpoch,
      "ttlSec": 1800,
    });

    seenMessages.add(msgId);

    for (final id in targets) {
      await Nearby().sendBytesPayload(id, utf8.encode(msg));
      setState(() => sentCount++);
    }

    addLog(
      "📡 [Bluetooth] 'GÜVENDEYİM' → ${targets.length} cihaz",
      isImportant: true,
    );
  }

  Future<void> sendSafeInternet() async {
    if (!gateway.isGatewayActive) {
      addLog("⚠️ İnternet bağlantısı yok - Firestore'a gönderilemedi");
      return;
    }

    final msgId = createMessageId();
    final msgData = {
      "id": msgId,
      "v": 1,
      "type": "DURUM",
      "code": "GÜVENDEYIM",
      "sender": myName,
      "ts": DateTime.now().millisecondsSinceEpoch,
      "ttlSec": 1800,
    };

    seenMessages.add(msgId);

    final meshMsg = MeshMessage.fromJson(msgData);
    
    addLog("🔄 [Internet] Firestore'a gönderiliyor...", isImportant: true);
    
    final success = await gateway.sendToServer(meshMsg);
    
    setState(() => sentCount++);

    addLog(
      success 
        ? "🌐 [Internet] 'GÜVENDEYİM' → Firestore ✓"
        : "❌ [Internet] Firestore'a gönderilemedi (kuyruğa alındı)",
      isImportant: true,
    );
  }

  // INTERNET MODUNU BAŞLAT
  Future<void> _startInternetMode() async {
    addLog("🌐 Internet modu başlatılıyor...", isImportant: true);
    
    // Önce connectivity'yi başlat ve internet kontrolü yap
    await connectivity.startMonitoring();
    
    addLog("🌐 İnternet durumu: ${connectivity.hasInternet ? 'BAĞLI' : 'YOK'}", 
      isImportant: true);
    
    // Gateway sync başlat
    gateway.startSync(
      onMessageFromServer: (msg) {
        print('🎯 INTERNET CALLBACK: ${msg.code} from ${msg.sender}');
        
        addLog("📥 [Firestore] ${msg.code} from ${msg.sender}", 
          isImportant: true);
        
        // KURTARILDI mesajı gelirse ve bana gönderildiyse
        if (msg.code == "KURTARILDI" && msg.target == myName) {
          addLog("🚑 KURTARILDIN! ${msg.sender} seni kurtardı", isImportant: true);
          setState(() {
            isRequestingHelp = false;
            helpRequestId = null;
          });
        }
        
        // Yetkili modda YARDIM mesajlarını listeye ekle
        if (isAuthority && msg.code == "YARDIM") {
          if (!helpRequests.any((r) => r.id == msg.id)) {
            setState(() => helpRequests.add(msg));
            addLog("🚨 YETKİLİ: Firestore'dan yardım talebi - ${msg.sender}", 
              isImportant: true);
          }
        }
        
        // Mesajı işleme al
        if (!seenMessages.contains(msg.id)) {
          seenMessages.add(msg.id);
          setState(() => receivedCount++);
        }
      },
    );
  }
  
  // HYBRID MODUNU BAŞLAT
  Future<void> _startHybridMode() async {
    addLog("🔀 Hybrid modu başlatılıyor...", isImportant: true);
    
    // Önce connectivity'yi başlat ve internet kontrolü yap
    await connectivity.startMonitoring();
    
    addLog("🔀 İnternet durumu: ${connectivity.hasInternet ? 'BAĞLI' : 'YOK'}", 
      isImportant: true);
    
    // Gateway sync başlat
    gateway.startSync(
      onMessageFromServer: (msg) {
        print('🎯 HYBRID CALLBACK: ${msg.code} from ${msg.sender}');
        
        addLog("📥 [Firestore] ${msg.code} from ${msg.sender}", 
          isImportant: true);
        
        // KURTARILDI mesajı gelirse ve bana gönderildiyse
        if (msg.code == "KURTARILDI" && msg.target == myName) {
          addLog("🚑 KURTARILDIN! ${msg.sender} seni kurtardı", isImportant: true);
          setState(() {
            isRequestingHelp = false;
            helpRequestId = null;
          });
        }
        
        // Yetkili modda YARDIM mesajlarını listeye ekle
        if (isAuthority && msg.code == "YARDIM") {
          if (!helpRequests.any((r) => r.id == msg.id)) {
            setState(() => helpRequests.add(msg));
            addLog("🚨 YETKİLİ: Firestore'dan yardım talebi - ${msg.sender}", 
              isImportant: true);
          }
        }
        
        // Mesajı işleme al
        if (!seenMessages.contains(msg.id)) {
          seenMessages.add(msg.id);
          setState(() => receivedCount++);
          
          // Hybrid modda: Firestore mesajını Bluetooth mesh'e relay et
          final msgJson = jsonEncode(msg.toJson());
          relayMessageToOthers(msgJson, "FIRESTORE");
        }
      },
    );
  }

  // KURTARILDI mesajı gönder (yetkili → kurban)
  Future<void> _sendRescuedMessage(String targetUser, String originalHelpId) async {
    final msgId = createMessageId();
    final msgData = {
      "id": msgId,
      "v": 1,
      "type": "DURUM",
      "code": "KURTARILDI",
      "sender": myName,
      "target": targetUser, // Kime gönderildiği
      "refId": originalHelpId, // Hangi yardım talebine cevap
      "ts": DateTime.now().millisecondsSinceEpoch,
      "ttlSec": 1800,
    };

    seenMessages.add(msgId);
    
    // Mod kontrolü - sadece aktif modlarda gönder
    if (connectionMode == "internet" || connectionMode == "hybrid") {
      final meshMsg = MeshMessage.fromJson(msgData);
      final success = await gateway.sendToServer(meshMsg);
      
      addLog(
        success 
          ? "🚑 [Internet] KURTARILDI → $targetUser"
          : "❌ [Internet] Kurtarıldı mesajı gönderilemedi",
        isImportant: true,
      );
    }
    
    if (connectionMode == "bluetooth" || connectionMode == "hybrid") {
      final targets = connected.entries
          .where((e) => e.value == true)
          .map((e) => e.key)
          .toList();
      
      if (targets.isNotEmpty) {
        final msg = jsonEncode(msgData);
        for (final id in targets) {
          await Nearby().sendBytesPayload(id, utf8.encode(msg));
        }
        addLog("🚑 [Bluetooth] KURTARILDI → $targetUser", isImportant: true);
      }
    }
  }

  Future<void> sendHelp() async {
    // Eğer zaten yardım talep ediyorsa, tekrar gönderme
    if (isRequestingHelp) {
      addLog("⚠️ Zaten yardım talebi gönderildi", isImportant: true);
      return;
    }

    // Yardım moduna geç
    setState(() => isRequestingHelp = true);
    
    // Mesaj ID'sini sakla (iptal için)
    helpRequestId = createMessageId();
    
    addLog("🚨 YARDIM MODUNA GEÇİLDİ - Sürekli yayın başlıyor", isImportant: true);
    
    // Mod kontrolü - sadece aktif modlarda gönder
    if (connectionMode == "internet") {
      await sendHelpInternet();
    } else if (connectionMode == "bluetooth") {
      await sendHelpBluetooth();
    } else {
      // Hybrid: Her ikisine de gönder
      await sendHelpBluetooth();
      await sendHelpInternet();
    }
  }
  
  Future<void> cancelHelp() async {
    if (!isRequestingHelp) return;
    
    setState(() {
      isRequestingHelp = false;
      helpRequestId = null;
    });
    
    addLog("✅ Yardım talebi iptal edildi", isImportant: true);
  }

  Future<void> sendHelpBluetooth() async {
    final targets = connected.entries
        .where((e) => e.value == true)
        .map((e) => e.key)
        .toList();
    if (targets.isEmpty) {
      addLog("⚠️ Bağlı cihaz yok - Bluetooth mesaj gönderilemedi");
      return;
    }

    // GPS konumunu al
    await locationService.initialize();
    final position = await locationService.getQuickLocation();
    
    final msgId = createMessageId();
    final msgData = {
      "id": msgId,
      "v": 1,
      "type": "DURUM",
      "code": "YARDIM",
      "sender": myName,
      "ts": DateTime.now().millisecondsSinceEpoch,
      "ttlSec": 1800,
    };
    
    // GPS varsa ekle
    if (position != null) {
      msgData["lat"] = position.latitude;
      msgData["lng"] = position.longitude;
    }
    
    final msg = jsonEncode(msgData);

    seenMessages.add(msgId);

    for (final id in targets) {
      await Nearby().sendBytesPayload(id, utf8.encode(msg));
      setState(() => sentCount++);
    }

    addLog(
      "📡 [Bluetooth] 'YARDIM' → ${targets.length} cihaz${position != null ? ' (GPS: ✓)' : ''}",
      isImportant: true,
    );
  }

  Future<void> sendHelpInternet() async {
    if (!gateway.isGatewayActive) {
      addLog("⚠️ İnternet bağlantısı yok - Firestore'a gönderilemedi");
      return;
    }

    // GPS konumunu al
    await locationService.initialize();
    final position = await locationService.getQuickLocation();

    // helpRequestId kullan (eğer varsa), yoksa yeni oluştur  
    final msgId = helpRequestId ?? createMessageId();
    final msgData = {
      "id": msgId,
      "v": 1,
      "type": "DURUM",
      "code": "YARDIM",
      "sender": myName,
      "ts": DateTime.now().millisecondsSinceEpoch,
      "ttlSec": 1800,
    };

    // GPS varsa ekle
    if (position != null) {
      msgData["lat"] = position.latitude;
      msgData["lng"] = position.longitude;
    }

    seenMessages.add(msgId);

    final meshMsg = MeshMessage.fromJson(msgData);
    final success = await gateway.sendToServer(meshMsg);
    
    setState(() => sentCount++);

    final gpsInfo = position != null ? ' (GPS: +)' : '';
    addLog(
      success 
        ? "[Internet] YARDIM -> Firestore$gpsInfo"
        : "[Internet] Firestore'a gonderilemedi (kuyruga alindi)",
      isImportant: true,
    );
  }

  Future<void> autoConnect() async {
    // Internet-only modda Bluetooth'a izin verme
    if (connectionMode == "internet") {
      addLog("⚠️ Internet modunda Bluetooth kullanılamaz", isImportant: true);
      return;
    }
    
    addLog("🤖 Otomatik bağlantı başlatıldı...", isImportant: true);

    final targets = endpoints.keys
        .where((id) => connected[id] != true)
        .toList();

    if (targets.isEmpty) {
      addLog("ℹ️ Bağlanılacak yeni cihaz yok.");
      return;
    }

    addLog("📋 ${targets.length} cihaza sırayla bağlanılacak...");

    for (final id in targets) {
      // Eğer o sırada meşgulse bekle
      while (isBusy) {
        await Future.delayed(const Duration(milliseconds: 500));
      }

      // Sıradaki cihaza bağlan
      await connectToDevice(id);

      // Radyonun dinlenmesi için bekle (Bluetooth/WiFi radyosu nefes alsın)
      await Future.delayed(const Duration(seconds: 2));
    }

    addLog("🤖 Otomatik bağlantı döngüsü tamamlandı!", isImportant: true);
  }

  @override
  Widget build(BuildContext context) {
    final endpointItems = endpoints.entries.toList();

    final connectedList = connected.entries
        .where((e) => e.value == true)
        .map((e) => "${endpoints[e.key] ?? safeSubstring(e.key, 8)}")
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("🌐 Deprem Mesh Network - DEBUG"),
        backgroundColor: Colors.orange.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: "Haritayı Aç",
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => MapScreen(
                    helpRequests: helpRequests,
                    allMessages: helpRequests, // Şimdilik aynı listeyi kullan
                  ),
                ),
              );
            },
            icon: const Icon(Icons.map),
          ),
          IconButton(
            tooltip: "Logları temizle",
            onPressed: clearLogs,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // KULLANICI İSMİ
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.purple.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.purple.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.person, color: Colors.purple, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    "Benim İsmim:",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        hintText: "İsmini gir",
                        border: OutlineInputBorder(),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                      onChanged: (value) {
                        setState(
                          () => myName = value.isEmpty ? "Anonim" : value,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.purple.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      myName,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.purple.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // MOD SEÇİCİ
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.indigo.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.indigo.shade200, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.settings_input_antenna, 
                        color: Colors.indigo, size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        "📶 BAĞLANTI MODU",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text("🌐 Internet (Öncelik)", 
                          style: TextStyle(fontSize: 12)),
                        selected: connectionMode == "internet",
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => connectionMode = "internet");
                            addLog("🔄 Mod: INTERNET (Firestore)", isImportant: true);
                            
                            // Async işlemleri başlat
                            _startInternetMode();
                          }
                        },
                        selectedColor: Colors.green.shade100,
                        backgroundColor: Colors.grey.shade200,
                      ),
                      ChoiceChip(
                        label: const Text("📡 Bluetooth (P2P)", 
                          style: TextStyle(fontSize: 12)),
                        selected: connectionMode == "bluetooth",
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => connectionMode = "bluetooth");
                            addLog("🔄 Mod: BLUETOOTH (Nearby)", isImportant: true);
                            // Gateway sync durdur
                            gateway.stopSync();
                          }
                        },
                        selectedColor: Colors.blue.shade100,
                        backgroundColor: Colors.grey.shade200,
                      ),
                      ChoiceChip(
                        label: const Text("🔀 Hybrid (İkisi)", 
                          style: TextStyle(fontSize: 12)),
                        selected: connectionMode == "hybrid",
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => connectionMode = "hybrid");
                            addLog("🔄 Mod: HYBRID (Firestore + Nearby)", 
                              isImportant: true);
                            
                            // Async işlemleri başlat
                            _startHybridMode();
                          }
                        },
                        selectedColor: Colors.purple.shade100,
                        backgroundColor: Colors.grey.shade200,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    connectionMode == "internet" 
                      ? "💡 Mesajlar sadece Firestore'a gönderilir"
                      : connectionMode == "bluetooth"
                        ? "💡 Mesajlar sadece Bluetooth ile P2P gönderilir"
                        : "💡 Mesajlar hem Firestore hem Bluetooth ile gönderilir",
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.indigo.shade800,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // YETKİLİ MODU SWITCH
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isAuthority ? Colors.red.shade50 : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isAuthority ? Colors.red.shade300 : Colors.grey.shade300,
                  width: 2,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isAuthority ? Icons.local_fire_department : Icons.person,
                    color: isAuthority ? Colors.red.shade700 : Colors.grey.shade700,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isAuthority ? "🚒 YETKİLİ MOD (Kurtarıcı)" : "👤 Normal Kullanıcı",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isAuthority ? Colors.red.shade900 : Colors.grey.shade900,
                          ),
                        ),
                        if (isAuthority)
                          Text(
                            "Yardım taleplerine erişim var",
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.red.shade700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Switch(
                    value: isAuthority,
                    onChanged: (value) {
                      setState(() => isAuthority = value);
                      addLog(
                        isAuthority 
                          ? "🚒 YETKİLİ MOD aktif - Yardım talepleri izleniyor"
                          : "👤 Normal mod - Yardım talepleri gizli",
                        isImportant: true,
                      );
                    },
                    activeColor: Colors.red.shade700,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // CHAT BÖLÜMÜ
            Container(
              height: 300,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.teal.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.teal.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "💬 P2P Sohbet",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.teal),
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView.builder(
                      controller: chatScrollController,
                      itemCount: chatMessages.length,
                      itemBuilder: (context, index) {
                        final msg = chatMessages[index];
                        final isMe = msg.sender == myName;
                        return Align(
                          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isMe ? Colors.teal.shade100 : Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.teal.shade200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  msg.sender,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 10,
                                    color: Colors.teal.shade800,
                                  ),
                                ),
                                Text(msg.metadata?['text'] ?? ''),
                                Text(
                                  DateTime.fromMillisecondsSinceEpoch(msg.timestamp).toString().split(' ')[1].substring(0, 5),
                                  style: const TextStyle(fontSize: 8, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: chatController,
                          decoration: const InputDecoration(
                            hintText: "Mesaj yaz...",
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: sendChatMessage,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.send, color: Colors.teal),
                        onPressed: () => sendChatMessage(chatController.text),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // YETKİLİ PANEL - Sadece yetkili modda görünür
            if (isAuthority) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade300, width: 2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.emergency, color: Colors.red.shade700, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          "🚨 YARDIM TALEPLERİ (${helpRequests.length})",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: Colors.red.shade900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (helpRequests.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            "✅ Şu an aktif yardım talebi yok",
                            style: TextStyle(
                              color: Colors.red.shade700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      )
                    else
                      ...helpRequests.map((request) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.warning_amber_rounded, 
                              color: Colors.red.shade700, size: 32),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    request.sender,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: Colors.red.shade900,
                                    ),
                                  ),
                                  Text(
                                    "${request.ageInSeconds}s önce",
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: () async {
                                // Kurtarıldı mesajını gönder (kurbanın cihazına)
                                await _sendRescuedMessage(request.sender, request.id);
                                
                                setState(() {
                                  helpRequests.removeWhere((r) => r.id == request.id);
                                });
                                addLog("✅ ${request.sender} kurtarıldı işaretlendi", 
                                  isImportant: true);
                              },
                              icon: const Icon(Icons.check, size: 16),
                              label: const Text("Kurtarıldı", 
                                style: TextStyle(fontSize: 11)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green.shade600,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              ),
                            ),
                          ],
                        ),
                      )),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // GATEWAY DURUMU
            if (gateway.isGatewayActive || gateway.pendingCount > 0)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: gateway.isGatewayActive
                      ? Colors.green.shade50
                      : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: gateway.isGatewayActive
                        ? Colors.green.shade300
                        : Colors.orange.shade300,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      gateway.isGatewayActive
                          ? Icons.cloud_done
                          : Icons.cloud_off,
                      color: gateway.isGatewayActive
                          ? Colors.green.shade700
                          : Colors.orange.shade700,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        gateway.isGatewayActive
                            ? "🌐 Gateway Aktif - İnternet bağlantısı var"
                            : "📦 Offline Mode - ${gateway.pendingCount} mesaj kuyrukta",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: gateway.isGatewayActive
                              ? Colors.green.shade900
                              : Colors.orange.shade900,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),

            // İSTATİSTİKLER
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "📊 DURUM",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.blue.shade900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatCard(
                          "Bağlı",
                          "${connectedList.length}",
                          Colors.green,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildStatCard(
                          "Bulunan",
                          "${endpoints.length}",
                          Colors.blue,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildStatCard(
                          "Toplam Ağ",
                          "${knownDevices.length}",
                          Colors.purple,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatCard(
                          "Gönderilen",
                          "$sentCount",
                          Colors.orange,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildStatCard(
                          "Alınan",
                          "$receivedCount",
                          Colors.teal,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildStatCard(
                          "İletilen",
                          "$relayedCount",
                          Colors.red,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // MOD BİLGİLENDİRME
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: connectionMode == "internet" 
                    ? Colors.green.shade50
                    : Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: connectionMode == "internet"
                      ? Colors.green.shade300
                      : Colors.amber.shade300,
                  width: 2,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    connectionMode == "internet" 
                        ? Icons.cloud_outlined
                        : Icons.info_outline,
                    color: connectionMode == "internet"
                        ? Colors.green.shade700
                        : Colors.orange,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      connectionMode == "internet"
                          ? "🌐 Internet Modu: Mesajlar Firestore'a kaydedilir. Diğer cihazlar otomatik alır (eşleştirme gerekmez!)."
                          : connectionMode == "bluetooth"
                              ? "📡 Bluetooth Modu: 'Yayın Başlat' + 'Cihaz Ara' yap. Sonra 'Hepsine Bağlan' bas. Mesh ağı otomatik oluşur!"
                              : "🔀 Hybrid Modu: Hem Firestore hem Bluetooth aktif. Mesajlar her iki yoldan da gider!",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: connectionMode == "internet"
                            ? Colors.green.shade900
                            : Colors.orange.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // KONTROLLER
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "🎮 KONTROLLER",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(
                        onPressed: connectionMode == "internet" ? null : startAdvertise,
                        icon: const Icon(Icons.broadcast_on_personal, size: 18),
                        label: const Text("Yayın Başlat"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: Colors.grey.shade300,
                          disabledForegroundColor: Colors.grey.shade600,
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: connectionMode == "internet" ? null : startDiscover,
                        icon: const Icon(Icons.radar, size: 18),
                        label: const Text("Cihaz Ara"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: Colors.grey.shade300,
                          disabledForegroundColor: Colors.grey.shade600,
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: connectionMode == "internet" ? null : autoConnect,
                        icon: const Icon(Icons.link, size: 18),
                        label: const Text("Hepsine Bağlan"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.purple,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: Colors.grey.shade300,
                          disabledForegroundColor: Colors.grey.shade600,
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: stopAll,
                        icon: const Icon(Icons.stop_circle, size: 18),
                        label: const Text("Durdur"),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // MESAJ GÖNDER
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isRequestingHelp 
                    ? Colors.red.shade50 
                    : Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isRequestingHelp 
                      ? Colors.red.shade300 
                      : Colors.orange.shade200,
                  width: isRequestingHelp ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (isRequestingHelp)
                        Icon(Icons.warning_amber_rounded, 
                          color: Colors.red.shade700, size: 20),
                      if (isRequestingHelp)
                        const SizedBox(width: 8),
                      Text(
                        isRequestingHelp ? "🚨 YARDIM MODU AKTİF" : "📤 MESAJ GÖNDER",
                        style: TextStyle(
                          fontWeight: FontWeight.bold, 
                          fontSize: 14,
                          color: isRequestingHelp ? Colors.red.shade900 : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (isRequestingHelp)
                    Container(
                      padding: const EdgeInsets.all(8),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: Colors.red.shade100,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              "Yardım talebin aktif! Yetkililere ulaşılıyor...",
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.red.shade900,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Icon(Icons.sync, color: Colors.red.shade700, size: 16),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isRequestingHelp ? null : sendSafe,
                          icon: const Icon(Icons.check_circle, size: 20),
                          label: const Text("Güvendeyim"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade600,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            disabledBackgroundColor: Colors.grey.shade300,
                            disabledForegroundColor: Colors.grey.shade600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isRequestingHelp ? cancelHelp : sendHelp,
                          icon: Icon(
                            isRequestingHelp ? Icons.cancel : Icons.warning,
                            size: 20,
                          ),
                          label: Text(isRequestingHelp ? "İptal Et" : "Yardım!"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isRequestingHelp 
                                ? Colors.orange.shade600 
                                : Colors.red.shade600,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // BAĞLI CİHAZLAR - Bluetooth modda
            if (connectionMode != "internet" && connectedList.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "✅ Bağlı Cihazlar (${connectedList.length}):",
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      connectedList.join(" • "),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            
            // İNTERNET MODU - Firestore bağlantı durumu
            if (connectionMode == "internet" && gateway.isGatewayActive) ...[
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.cloud_done, 
                          color: Colors.green.shade700, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          "✅ Firestore Bağlantısı Aktif",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: Colors.green.shade900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Mesajlar 5 saniyede bir otomatik senkronize ediliyor",
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],

            // MANUEL BAĞLANTI
            ExpansionTile(
              title: const Text(
                "🔧 Manuel Bağlantı (İleri Seviye)",
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              initiallyExpanded: false,
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Text("Cihaz: ", style: TextStyle(fontSize: 12)),
                          Expanded(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: selectedId,
                              hint: const Text(
                                "Seç",
                                style: TextStyle(fontSize: 12),
                              ),
                              items: endpointItems
                                  .map(
                                    (e) => DropdownMenuItem(
                                      value: e.key,
                                      child: Text(
                                        "${e.value} (${safeSubstring(e.key, 6)}...)",
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) => setState(() => selectedId = v),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: connectSelected,
                              child: const Text(
                                "Bağlan",
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: disconnectSelected,
                              child: const Text(
                                "Kes",
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const Divider(height: 20),

            // LOGLAR
            const Text(
              "📋 LOGLAR (yeni → eski)",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 300,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade400),
                  borderRadius: BorderRadius.circular(8),
                  color: Colors.grey.shade50,
                ),
                child: logs.isEmpty
                    ? const Center(
                        child: Text(
                          "Henüz log yok.\n'Yayın Başlat' ve 'Cihaz Ara' ile başla!",
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    : ListView.builder(
                        itemCount: logs.length,
                        itemBuilder: (_, i) {
                          final log = logs[i];
                          final isImportant = log.startsWith("⭐");
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              log,
                              style: TextStyle(
                                fontSize: 11,
                                fontFamily: 'monospace',
                                fontWeight: isImportant
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isImportant
                                    ? Colors.blue.shade900
                                    : Colors.black87,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color.withOpacity(0.9),
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 10, color: color.withOpacity(0.8)),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
