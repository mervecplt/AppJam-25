import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/chat_message.dart';
import 'local_database_service.dart';
import 'native_mesh_service.dart';

/// P2P Chat Service
/// - Mesh üzerinden mesaj gönderme/alma
/// - Mesaj durumu takibi
/// - Görüldü/Gönderildi bildirimleri
class ChatService {
  static final ChatService _instance = ChatService._internal();
  factory ChatService() => _instance;
  ChatService._internal();

  final LocalDatabaseService _db = LocalDatabaseService();
  final NativeMeshService _mesh = NativeMeshService();

  String? _myUserId;
  String? _myUserName;

  final Map<String, ConnectedDevice> _connectedDevices = {};
  final Map<String, List<ChatMessage>> _conversations = {};

  // Callbacks
  Function(ChatMessage)? onMessageReceived;
  Function(String, MessageStatus)? onStatusUpdated;
  Function(ConnectedDevice)? onDeviceConnected;
  Function(String)? onDeviceDisconnected;

  Map<String, ConnectedDevice> get connectedDevices => _connectedDevices;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _myUserId = prefs.getString('device_id') ?? 'unknown';
    _myUserName = prefs.getString('user_name') ?? 'Kullanıcı';

    debugPrint('💬 ChatService initialized: $_myUserName ($_myUserId)');
  }

  /// Mesh'ten gelen mesajı işle
  void handleIncomingMessage(String fromEndpoint, Map<String, dynamic> data) {
    final type = data['type'] as String?;

    if (type == 'CHAT') {
      _handleChatMessage(fromEndpoint, data);
    } else if (type == 'CHAT_ACK') {
      _handleAck(data);
    } else if (type == 'CHAT_SEEN') {
      _handleSeen(data);
    } else if (type == 'DEVICE_INFO') {
      _handleDeviceInfo(fromEndpoint, data);
    }
  }

  void _handleChatMessage(
    String fromEndpoint,
    Map<String, dynamic> data,
  ) async {
    final message = ChatMessage.fromJson(data, isMe: false);

    // Veritabanına kaydet
    await _db.insertMessage(message);

    // Conversation'ı güncelle
    await _db.updateConversation(
      message.senderId,
      message.senderName,
      message.content,
      message.timestamp,
    );
    await _db.incrementUnread(message.senderId);

    // Memory'deki listeye ekle
    _conversations[message.senderId] ??= [];
    _conversations[message.senderId]!.add(message);

    // Callback
    onMessageReceived?.call(message);

    // Delivered ACK gönder
    _sendAck(message.id, fromEndpoint, MessageStatus.delivered);

    debugPrint(
      '📩 Message received from ${message.senderName}: ${message.content}',
    );
  }

  void _handleAck(Map<String, dynamic> data) async {
    final messageId = data['messageId'] as String?;
    final statusIndex = data['status'] as int?;

    if (messageId == null || statusIndex == null) return;

    final status = MessageStatus.values[statusIndex];

    // Veritabanını güncelle
    await _db.updateMessageStatus(messageId, status);

    // Callback
    onStatusUpdated?.call(messageId, status);

    debugPrint('✅ Message $messageId status: $status');
  }

  void _handleSeen(Map<String, dynamic> data) async {
    final messageId = data['messageId'] as String?;
    if (messageId == null) return;

    await _db.updateMessageStatus(messageId, MessageStatus.seen);
    onStatusUpdated?.call(messageId, MessageStatus.seen);
  }

  void _handleDeviceInfo(String endpointId, Map<String, dynamic> data) {
    final device = ConnectedDevice(
      endpointId: endpointId,
      deviceName: data['deviceName'] as String? ?? 'Cihaz',
      userId: data['userId'] as String? ?? endpointId,
      connectedAt: DateTime.now().millisecondsSinceEpoch,
    );

    _connectedDevices[endpointId] = device;
    onDeviceConnected?.call(device);

    debugPrint('🔗 Device connected: ${device.deviceName}');
  }

  /// Mesaj gönder
  Future<ChatMessage> sendMessage(
    String receiverId,
    String receiverName,
    String content,
  ) async {
    final message = ChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}_$_myUserId',
      senderId: _myUserId ?? 'unknown',
      senderName: _myUserName ?? 'Ben',
      receiverId: receiverId,
      receiverName: receiverName,
      content: content,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: MessageStatus.sending,
      isMe: true,
    );

    // Veritabanına kaydet
    await _db.insertMessage(message);

    // Conversation güncelle
    await _db.updateConversation(
      receiverId,
      receiverName,
      content,
      message.timestamp,
    );

    // Memory'e ekle
    _conversations[receiverId] ??= [];
    _conversations[receiverId]!.add(message);

    // Mesh üzerinden gönder
    try {
      final success = await _mesh.sendDirectMessage(
        receiverId,
        jsonEncode(message.toJson()),
      );

      if (success) {
        message.status = MessageStatus.sent;
        await _db.updateMessageStatus(message.id, MessageStatus.sent);
        onStatusUpdated?.call(message.id, MessageStatus.sent);
      } else {
        message.status = MessageStatus.failed;
        await _db.updateMessageStatus(message.id, MessageStatus.failed);
        onStatusUpdated?.call(message.id, MessageStatus.failed);
      }
    } catch (e) {
      message.status = MessageStatus.failed;
      await _db.updateMessageStatus(message.id, MessageStatus.failed);
      debugPrint('❌ Send failed: $e');
    }

    return message;
  }

  void _sendAck(String messageId, String toEndpoint, MessageStatus status) {
    final ack = {
      'type': 'CHAT_ACK',
      'messageId': messageId,
      'status': status.index,
    };
    _mesh.sendDirectMessage(toEndpoint, jsonEncode(ack));
  }

  /// Görüldü gönder
  Future<void> markAsSeen(String messageId, String senderEndpoint) async {
    await _db.updateMessageStatus(messageId, MessageStatus.seen);

    final seen = {'type': 'CHAT_SEEN', 'messageId': messageId};
    _mesh.sendDirectMessage(senderEndpoint, jsonEncode(seen));
  }

  /// Cihaz bilgisi gönder (bağlantı kurulduğunda)
  Future<void> announceDevice(String toEndpoint) async {
    final info = {
      'type': 'DEVICE_INFO',
      'deviceName': _myUserName,
      'userId': _myUserId,
    };
    await _mesh.sendDirectMessage(toEndpoint, jsonEncode(info));
  }

  /// Conversation'daki mesajları getir
  Future<List<ChatMessage>> getMessages(String peerId) async {
    if (_conversations.containsKey(peerId)) {
      return _conversations[peerId]!;
    }

    final messages = await _db.getMessages(peerId);
    _conversations[peerId] = messages;
    return messages;
  }

  /// Okunmamış mesaj sayısını sıfırla
  Future<void> clearUnread(String peerId) async {
    await _db.clearUnread(peerId);
  }

  /// Cihaz bağlantısı koptuğunda
  void onDeviceDisconnectedHandler(String endpointId) {
    _connectedDevices.remove(endpointId);
    onDeviceDisconnected?.call(endpointId);
  }
}
