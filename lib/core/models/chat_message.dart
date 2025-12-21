/// Chat mesajı modeli - P2P chat için
enum MessageStatus {
  sending,
  sent,
  delivered,
  seen,
  failed,
}

class ChatMessage {
  final String id;
  final String senderId;
  final String senderName;
  final String receiverId;
  final String receiverName;
  final String content;
  final int timestamp;
  MessageStatus status;
  final bool isMe;

  ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.receiverId,
    required this.receiverName,
    required this.content,
    required this.timestamp,
    this.status = MessageStatus.sending,
    this.isMe = true,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'senderId': senderId,
    'senderName': senderName,
    'receiverId': receiverId,
    'receiverName': receiverName,
    'content': content,
    'timestamp': timestamp,
    'status': status.index,
    'type': 'CHAT',
  };

  factory ChatMessage.fromJson(Map<String, dynamic> json, {bool isMe = false}) {
    final timestampValue = json['timestamp'];
    final statusValue = json['status'];
    
    return ChatMessage(
      id: json['id'] as String,
      senderId: json['senderId'] as String? ?? '',
      senderName: json['senderName'] as String? ?? 'Bilinmeyen',
      receiverId: json['receiverId'] as String? ?? '',
      receiverName: json['receiverName'] as String? ?? '',
      content: json['content'] as String? ?? '',
      timestamp: timestampValue is num 
          ? timestampValue.toInt() 
          : DateTime.now().millisecondsSinceEpoch,
      status: MessageStatus.values[statusValue is num ? statusValue.toInt() : 1],
      isMe: isMe,
    );
  }

  Map<String, dynamic> toDbMap() => {
    'message_id': id,
    'sender_id': senderId,
    'sender_name': senderName,
    'receiver_id': receiverId,
    'receiver_name': receiverName,
    'content': content,
    'timestamp': timestamp,
    'status': status.index,
    'is_me': isMe ? 1 : 0,
  };

  factory ChatMessage.fromDbMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['message_id'] as String,
      senderId: map['sender_id'] as String,
      senderName: map['sender_name'] as String,
      receiverId: map['receiver_id'] as String,
      receiverName: map['receiver_name'] as String,
      content: map['content'] as String,
      timestamp: map['timestamp'] as int,
      status: MessageStatus.values[map['status'] as int],
      isMe: (map['is_me'] as int) == 1,
    );
  }

  String get statusIcon {
    switch (status) {
      case MessageStatus.sending:
        return '...';
      case MessageStatus.sent:
        return 'v';
      case MessageStatus.delivered:
        return 'vv';
      case MessageStatus.seen:
        return 'seen';
      case MessageStatus.failed:
        return '!';
    }
  }

  String get timeAgo {
    final now = DateTime.now().millisecondsSinceEpoch;
    final diff = (now - timestamp) / 1000 / 60; // minutes
    if (diff < 1) return 'Az önce';
    if (diff < 60) return '${diff.floor()} dk';
    return '${(diff / 60).floor()} sa';
  }

  String get formattedTime {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

/// Bağlı cihaz modeli
class ConnectedDevice {
  final String endpointId;
  final String deviceName;
  final String userId;
  final int connectedAt;
  ChatMessage? lastMessage;
  int unreadCount;

  ConnectedDevice({
    required this.endpointId,
    required this.deviceName,
    required this.userId,
    required this.connectedAt,
    this.lastMessage,
    this.unreadCount = 0,
  });
}
