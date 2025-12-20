import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/mesh_message.dart';

// Firebase Firestore servisi
class ApiService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final CollectionReference _messagesCollection = _firestore.collection(
    'mesh_messages',
  );

  // Mesajı Firestore'a gönder
  static Future<bool> sendMessage(MeshMessage message) async {
    try {
      await _messagesCollection.doc(message.id).set(message.toJson());
      return true;
    } catch (e) {
      debugPrint('❌ Firestore Send Error: $e');
      return false;
    }
  }

  // Firestore'dan yeni mesajları al
  static Future<List<MeshMessage>> fetchNewMessages({
    int? since,
    int limit = 100,
  }) async {
    try {
      Query query = _messagesCollection.orderBy('ts', descending: true);

      if (since != null) {
        query = query.where('ts', isGreaterThan: since);
      }

      query = query.limit(limit);

      final snapshot = await query.get();

      if (snapshot.docs.isEmpty) return [];

      final List<MeshMessage> messages = [];

      for (var doc in snapshot.docs) {
        try {
          final data = doc.data() as Map<String, dynamic>;
          final msg = MeshMessage.fromJson(data);
          messages.add(msg);
        } catch (e) {
          debugPrint('⚠️ Parse error: $e');
        }
      }

      return messages;
    } catch (e) {
      debugPrint('❌ Firestore Fetch Error: $e');
      return [];
    }
  }

  // YARDIM mesajlarını al
  static Future<List<MeshMessage>> fetchHelpRequests() async {
    try {
      final snapshot = await _messagesCollection
          .where('code', isEqualTo: 'YARDIM')
          .orderBy('ts', descending: true)
          .limit(100)
          .get();

      return snapshot.docs
          .map(
            (doc) => MeshMessage.fromJson(doc.data() as Map<String, dynamic>),
          )
          .toList();
    } catch (e) {
      debugPrint('❌ Fetch help requests error: $e');
      return [];
    }
  }

  // Mesajı sil (kurtarıldı olarak işaretle)
  static Future<bool> deleteMessage(String messageId) async {
    try {
      await _messagesCollection.doc(messageId).delete();
      return true;
    } catch (e) {
      debugPrint('❌ Delete error: $e');
      return false;
    }
  }
}

void debugPrint(String message) {
  // ignore: avoid_print
  print(message);
}
