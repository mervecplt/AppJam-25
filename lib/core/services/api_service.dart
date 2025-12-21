import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/mesh_message.dart';

class ApiService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final CollectionReference _messagesCollection = _firestore.collection(
    'mesh_messages',
  );

  static Future<bool> sendMessage(MeshMessage message) async {
    try {
      await _messagesCollection.doc(message.id).set(message.toJson());
      return true;
    } catch (e) {
      return false;
    }
  }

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
          // Parse error - skip message
        }
      }

      return messages;
    } catch (e) {
      return [];
    }
  }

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
      return [];
    }
  }

  static Future<bool> deleteMessage(String messageId) async {
    try {
      await _messagesCollection.doc(messageId).delete();
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Mevcut bir mesajın konumunu güncelle (Heartbeat için)
  static Future<bool> updateMessageLocation(
    String messageId,
    double latitude,
    double longitude,
  ) async {
    try {
      await _messagesCollection.doc(messageId).update({
        'lat': latitude,
        'lng': longitude,
        'ts': DateTime.now().millisecondsSinceEpoch,
      });
      return true;
    } catch (e) {
      return false;
    }
  }

  static Future<MeshMessage?> checkRescueStatus(String requestId) async {
    try {
      // Look for a KURTARILDI message referencing this requestId
      final snapshot = await _messagesCollection
          .where('code', isEqualTo: 'KURTARILDI')
          .where('refId', isEqualTo: requestId)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        return MeshMessage.fromJson(snapshot.docs.first.data() as Map<String, dynamic>);
      }
      return null;
    } catch (e) {
      return null;
    }
  }
}
