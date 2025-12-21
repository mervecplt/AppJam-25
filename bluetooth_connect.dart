import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:permission_handler/permission_handler.dart';

void main() => runApp(const MainApp());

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

  // Güvenli substring helper
  String safeSubstring(String str, int maxLength) {
    if (str.length <= maxLength) return str;
    return str.substring(0, maxLength);
  }

  @override
  void initState() {
    super.initState();
    nameController.text = myName;
  }

  @override
  void dispose() {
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

  // Mesaj geldiğinde çalışır - MESH network mantığı burada
  void handleIncomingMessage(String fromId, String msgRaw) {
    try {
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

      addLog("📨 YENİ MESAJ: $sender -> $msgType/$code", isImportant: true);

      // ÖNEMLİ: Mesajı tüm bağlı komşulara ilet (gönderen hariç)
      relayMessageToOthers(msgRaw, fromId);
    } catch (e) {
      addLog("❌ Mesaj işleme hatası: $e");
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
    final targets = connected.entries
        .where((e) => e.value == true)
        .map((e) => e.key)
        .toList();
    if (targets.isEmpty) {
      addLog("⚠️ Bağlı cihaz yok - mesaj gönderilemedi");
      return;
    }

    final msgId = createMessageId();
    final msg = jsonEncode({
      "id": msgId,
      "v": 1,
      "type": "DURUM",
      "code": "GÜVENDEYIM",
      "sender": myName, // Kendi ismini gönder
      "ts": DateTime.now().millisecondsSinceEpoch,
      "ttlSec": 1800,
    });

    seenMessages.add(msgId); // Kendi mesajını kaydet

    for (final id in targets) {
      await Nearby().sendBytesPayload(id, utf8.encode(msg));
      setState(() => sentCount++);
    }

    addLog(
      "✉️ 'GÜVENDEYİM' mesajı gönderildi → ${targets.length} cihaz",
      isImportant: true,
    );
  }

  Future<void> sendHelp() async {
    final targets = connected.entries
        .where((e) => e.value == true)
        .map((e) => e.key)
        .toList();
    if (targets.isEmpty) {
      addLog("⚠️ Bağlı cihaz yok - mesaj gönderilemedi");
      return;
    }

    final msgId = createMessageId();
    final msg = jsonEncode({
      "id": msgId,
      "v": 1,
      "type": "DURUM",
      "code": "YARDIM",
      "sender": myName, // Kendi ismini gönder
      "ts": DateTime.now().millisecondsSinceEpoch,
      "ttlSec": 1800,
    });

    seenMessages.add(msgId);

    for (final id in targets) {
      await Nearby().sendBytesPayload(id, utf8.encode(msg));
      setState(() => sentCount++);
    }

    addLog(
      "🆘 'YARDIM GEREKİYOR' mesajı gönderildi → ${targets.length} cihaz",
      isImportant: true,
    );
  }

  Future<void> autoConnect() async {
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

            // MESH NETWORK BİLGİ
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade300, width: 2),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: Colors.orange,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "💡 Her 3 cihazda: 'Yayın Başlat' + 'Cihaz Ara' yap. Sonra 'Hepsine Bağlan' bas. Mesh ağı otomatik oluşur!",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade900,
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
                        onPressed: startAdvertise,
                        icon: const Icon(Icons.broadcast_on_personal, size: 18),
                        label: const Text("Yayın Başlat"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: startDiscover,
                        icon: const Icon(Icons.radar, size: 18),
                        label: const Text("Cihaz Ara"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: autoConnect,
                        icon: const Icon(Icons.link, size: 18),
                        label: const Text("Hepsine Bağlan"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.purple,
                          foregroundColor: Colors.white,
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
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "📤 MESAJ GÖNDER",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: sendSafe,
                          icon: const Icon(Icons.check_circle),
                          label: const Text("Güvendeyim"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade600,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: sendHelp,
                          icon: const Icon(Icons.warning),
                          label: const Text("Yardım!"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.shade600,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // BAĞLI CİHAZLAR
            if (connectedList.isNotEmpty) ...[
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
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color.withValues(alpha: 0.9),
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 10, color: color.withValues(alpha: 0.8)),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
