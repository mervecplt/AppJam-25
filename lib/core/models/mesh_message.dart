// Mesh network üzerinden gönderilen mesaj modeli
class MeshMessage {
  final String id;
  final String type;
  final String code;
  final String sender;
  final String? userId; // Device ID for reliable identification
  final String? target;
  final String? refId;
  final double? latitude;
  final double? longitude;
  final int timestamp;
  final int ttlSeconds;
  final Map<String, dynamic>? metadata;

  MeshMessage({
    required this.id,
    required this.type,
    required this.code,
    required this.sender,
    this.userId,
    this.target,
    this.refId,
    this.latitude,
    this.longitude,
    required this.timestamp,
    this.ttlSeconds = 1800,
    this.metadata,
  });

  bool get hasLocation => latitude != null && longitude != null;

  // JSON'dan oluştur
  factory MeshMessage.fromJson(Map<String, dynamic> json) {
    return MeshMessage(
      id: json['id'] as String,
      type: json['type'] as String? ?? 'UNKNOWN',
      code: json['code'] as String? ?? '',
      sender: json['sender'] as String? ?? 'Bilinmeyen',
      userId: json['userId'] as String?,
      target: json['target'] as String?,
      refId: json['refId'] as String?,
      latitude: (json['lat'] as num?)?.toDouble(),
      longitude: (json['lng'] as num?)?.toDouble(),
      timestamp: json['ts'] as int? ?? DateTime.now().millisecondsSinceEpoch,
      ttlSeconds: json['ttlSec'] as int? ?? 1800,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  // JSON'a çevir
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'v': 1,
      'type': type,
      'code': code,
      'sender': sender,
      if (userId != null) 'userId': userId,
      if (target != null) 'target': target,
      if (refId != null) 'refId': refId,
      if (latitude != null) 'lat': latitude,
      if (longitude != null) 'lng': longitude,
      'ts': timestamp,
      'ttlSec': ttlSeconds,
      if (metadata != null) 'metadata': metadata,
    };
  }

  // Mesaj yaşı (saniye)
  int get ageInSeconds {
    final now = DateTime.now().millisecondsSinceEpoch;
    return ((now - timestamp) / 1000).floor();
  }

  // Mesaj expire oldu mu?
  bool get isExpired => ageInSeconds > ttlSeconds;

  @override
  String toString() => 'MeshMessage($sender: $type/$code)';
}
