import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/mesh_message.dart';

// Firebase Firestore servisi - Modern NoSQL database
class ApiService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final CollectionReference _messagesCollection = 
      _firestore.collection('mesh_messages');
  
  // Debug mode kontrolü
  static bool get _isDebugMode {
    bool isDebug = false;
    assert(isDebug = true);
    return isDebug;
  }

  // Mesajı Firestore'a gönder
  static Future<bool> sendMessage(MeshMessage message) async {
    try {
      // Mesajı ID ile kaydet (set yerine add da kullanılabilir)
      await _messagesCollection.doc(message.id).set(message.toJson());
      
      if (_isDebugMode) print('🔥 Firestore: ${message.code} saved');
      return true;
    } catch (e) {
      if (_isDebugMode) print('❌ Firestore Send Error: $e');
      return false;
    }
  }

  // Firestore'dan yeni mesajları al (timestamp'ten sonraki)
  static Future<List<MeshMessage>> fetchNewMessages({
    int? since, // Unix timestamp (ms)
    int limit = 100, // Maksimum mesaj sayısı
  }) async {
    try {
      if (_isDebugMode) {
        print('🔍 Firestore query: since=$since, limit=$limit');
      }
      
      Query query = _messagesCollection.orderBy('ts', descending: true);
      
      if (since != null) {
        // Timestamp'ten büyük olanları al
        query = query.where('ts', isGreaterThan: since);
      }
      
      // Limit ekle
      query = query.limit(limit);
      
      final snapshot = await query.get();
      
      if (_isDebugMode) {
        print('🔥 Firestore snapshot: ${snapshot.docs.length} docs');
      }
      
      if (snapshot.docs.isEmpty) return [];
      
      final List<MeshMessage> messages = [];
      
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data() as Map<String, dynamic>;
          final msg = MeshMessage.fromJson(data);
          messages.add(msg);
          
          if (_isDebugMode) {
            print('   📄 Doc: ${msg.code} from ${msg.sender} @ ${msg.timestamp}');
          }
        } catch (e) {
          if (_isDebugMode) print('⚠️ Parse error for message ${doc.id}: $e');
        }
      }
      
      if (_isDebugMode) print('✅ Firestore: Fetched ${messages.length} messages');
      return messages;
    } catch (e) {
      if (_isDebugMode) print('❌ Firestore Fetch Error: $e');
      return [];
    }
  }

  // Firestore bağlantı kontrolü
  static Future<bool> healthCheck() async {
    try {
      await _firestore.collection('_health_check').limit(1).get();
      return true;
    } catch (e) {
      return false;
    }
  }
  
  // Eski mesajları temizle (TTL kontrolü) - Batch delete için
  static Future<void> cleanExpiredMessages() async {
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      
      // Süresi dolmuş mesajları bul
      final snapshot = await _messagesCollection
          .where('ts', isLessThan: now - (1800 * 1000)) // 30 dakikadan eski
          .limit(500) // Batch limit
          .get();
      
      if (snapshot.docs.isEmpty) return;
      
      // Batch delete (500 max)
      final batch = _firestore.batch();
      int count = 0;
      
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
        count++;
      }
      
      await batch.commit();
      
      if (_isDebugMode && count > 0) {
        print('🧹 Firestore: Cleaned $count expired messages');
      }
    } catch (e) {
      if (_isDebugMode) print('❌ Firestore Clean Error: $e');
    }
  }
  
  // Realtime listener ekle - SnaphotListener ile anlık güncellemeler
  static Stream<MeshMessage?> listenToNewMessages() {
    return _messagesCollection
        .orderBy('ts', descending: true)
        .limit(50)
        .snapshots()
        .expand((snapshot) => snapshot.docChanges)
        .where((change) => change.type == DocumentChangeType.added)
        .map((change) {
      try {
        final data = change.doc.data() as Map<String, dynamic>;
        return MeshMessage.fromJson(data);
      } catch (e) {
        if (_isDebugMode) print('⚠️ Listener parse error: $e');
        return null;
      }
    }).where((msg) => msg != null).cast<MeshMessage>();
  }
  
  // Belirli bir kullanıcının mesajlarını al
  static Future<List<MeshMessage>> fetchMessagesBySender(String sender) async {
    try {
      final snapshot = await _messagesCollection
          .where('sender', isEqualTo: sender)
          .orderBy('ts', descending: true)
          .limit(50)
          .get();
      
      return snapshot.docs
          .map((doc) => MeshMessage.fromJson(doc.data() as Map<String, dynamic>))
          .toList();
    } catch (e) {
      if (_isDebugMode) print('❌ Fetch by sender error: $e');
      return [];
    }
  }
  
  // Mesaj tipine göre filtrele (GÜVENDEYIM, YARDIM, vb.)
  static Future<List<MeshMessage>> fetchMessagesByCode(String code) async {
    try {
      final snapshot = await _messagesCollection
          .where('code', isEqualTo: code)
          .orderBy('ts', descending: true)
          .limit(100)
          .get();
      
      return snapshot.docs
          .map((doc) => MeshMessage.fromJson(doc.data() as Map<String, dynamic>))
          .toList();
    } catch (e) {
      if (_isDebugMode) print('❌ Fetch by code error: $e');
      return [];
    }
  }
  
  // İstatistik: Toplam mesaj sayısı
  static Future<int> getTotalMessageCount() async {
    try {
      final snapshot = await _messagesCollection.count().get();
      return snapshot.count ?? 0;
    } catch (e) {
      return 0;
    }
  }
}
