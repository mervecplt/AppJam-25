import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_constants.dart';
import '../models/chat_message.dart';
import 'local_database_service.dart';
import 'native_mesh_service.dart';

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

  final Map<String, String> _endpointToUserId = {};
  final Map<String, String> _userIdToEndpoint = {};

  Function(ChatMessage)? onMessageReceived;
  Function(String, MessageStatus)? onStatusUpdated;
  Function(ConnectedDevice)? onDeviceConnected;
  Function(String)? onDeviceDisconnected;

  Map<String, ConnectedDevice> get connectedDevices => _connectedDevices;
  
  String? getEndpointForUser(String userId) => _userIdToEndpoint[userId];
  String? getUserIdForEndpoint(String endpointId) => _endpointToUserId[endpointId];

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _myUserId = prefs.getString(AppConstants.keyDeviceId) ?? 'unknown';
    _myUserName = prefs.getString(AppConstants.keyUserName) ?? 'Kullanici';

    _mesh.onChatMessageReceived = handleIncomingMessage;
  }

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

    await _db.insertMessage(message);

    await _db.updateConversation(
      message.senderId,
      message.senderName,
      message.content,
      message.timestamp,
    );
    await _db.incrementUnread(message.senderId);

    _conversations[message.senderId] ??= [];
    _conversations[message.senderId]!.add(message);

    if (onMessageReceived != null) {
      onMessageReceived?.call(message);
    } else {
      _showMessageNotification(message);
    }

    _sendAck(message.id, fromEndpoint, MessageStatus.delivered);
  }
  
  void _showMessageNotification(ChatMessage message) {
    // Notification would be shown here
  }

  void _handleAck(Map<String, dynamic> data) async {
    final messageId = data['messageId'] as String?;
    final statusValue = data['status'];

    if (messageId == null || statusValue == null) return;
    
    final statusIndex = statusValue is num ? statusValue.toInt() : 1;
    final status = MessageStatus.values[statusIndex];

    await _db.updateMessageStatus(messageId, status);

    onStatusUpdated?.call(messageId, status);
  }

  void _handleSeen(Map<String, dynamic> data) async {
    final messageId = data['messageId'] as String?;
    if (messageId == null) return;

    await _db.updateMessageStatus(messageId, MessageStatus.seen);
    onStatusUpdated?.call(messageId, MessageStatus.seen);
  }

  void _handleDeviceInfo(String endpointId, Map<String, dynamic> data) {
    final userId = data['userId'] as String? ?? endpointId;
    final deviceName = data['deviceName'] as String? ?? 'Cihaz';
    
    final device = ConnectedDevice(
      endpointId: endpointId,
      deviceName: deviceName,
      userId: userId,
      connectedAt: DateTime.now().millisecondsSinceEpoch,
    );

    _endpointToUserId[endpointId] = userId;
    _userIdToEndpoint[userId] = endpointId;
    _userIdToEndpoint[endpointId] = endpointId;

    _connectedDevices[endpointId] = device;
    onDeviceConnected?.call(device);
  }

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

    await _db.insertMessage(message);

    await _db.updateConversation(
      receiverId,
      receiverName,
      content,
      message.timestamp,
    );

    _conversations[receiverId] ??= [];
    _conversations[receiverId]!.add(message);

    final endpointId = _userIdToEndpoint[receiverId] ?? receiverId;
    
    try {
      final success = await _mesh.sendDirectMessage(
        endpointId,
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

  Future<void> markAsSeen(String messageId, String senderEndpoint) async {
    await _db.updateMessageStatus(messageId, MessageStatus.seen);

    final seen = {'type': 'CHAT_SEEN', 'messageId': messageId};
    _mesh.sendDirectMessage(senderEndpoint, jsonEncode(seen));
  }

  Future<void> announceDevice(String toEndpoint) async {
    final info = {
      'type': 'DEVICE_INFO',
      'deviceName': _myUserName,
      'userId': _myUserId,
    };
    await _mesh.sendDirectMessage(toEndpoint, jsonEncode(info));
  }

  Future<List<ChatMessage>> getMessages(String peerId) async {
    final userId = _endpointToUserId[peerId] ?? peerId;
    final endpointId = _userIdToEndpoint[peerId] ?? peerId;
    
    final messagesByPeerId = await _db.getMessages(peerId);
    final messagesByUserId = peerId != userId ? await _db.getMessages(userId) : <ChatMessage>[];
    final messagesByEndpoint = peerId != endpointId ? await _db.getMessages(endpointId) : <ChatMessage>[];
    
    final allMessages = <String, ChatMessage>{};
    for (final msg in [...messagesByPeerId, ...messagesByUserId, ...messagesByEndpoint]) {
      allMessages[msg.id] = msg;
    }
    
    final messages = allMessages.values.toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    
    _conversations[peerId] = messages;
    return messages;
  }

  Future<void> clearUnread(String peerId) async {
    await _db.clearUnread(peerId);
  }

  void onDeviceDisconnectedHandler(String endpointId) {
    final userId = _endpointToUserId.remove(endpointId);
    if (userId != null) {
      _userIdToEndpoint.remove(userId);
    }
    
    _connectedDevices.remove(endpointId);
    onDeviceDisconnected?.call(endpointId);
  }
}
