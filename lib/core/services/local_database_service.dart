import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;
import 'package:flutter/material.dart';
import '../models/chat_message.dart';

/// Yerel SQLite veritabanı servisi
/// - Chat mesajları
/// - Son bilinen konumlar (offline sync için)
class LocalDatabaseService {
  static final LocalDatabaseService _instance =
      LocalDatabaseService._internal();
  factory LocalDatabaseService() => _instance;
  LocalDatabaseService._internal();

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final dbFile = path.join(dbPath, 'afetyardim.db');

    return await openDatabase(dbFile, version: 1, onCreate: _onCreate);
  }

  Future<void> _onCreate(Database db, int version) async {
    // Chat mesajları tablosu
    await db.execute('''
      CREATE TABLE chat_messages(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        message_id TEXT UNIQUE,
        sender_id TEXT,
        sender_name TEXT,
        receiver_id TEXT,
        receiver_name TEXT,
        content TEXT,
        timestamp INTEGER,
        status INTEGER,
        is_me INTEGER
      )
    ''');

    // Son bilinen konumlar (internet kesilmeden önceki)
    await db.execute('''
      CREATE TABLE cached_locations(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT UNIQUE,
        user_name TEXT,
        latitude REAL,
        longitude REAL,
        timestamp INTEGER,
        is_synced INTEGER DEFAULT 0
      )
    ''');

    // Conversation listesi (performans için)
    await db.execute('''
      CREATE TABLE conversations(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        peer_id TEXT UNIQUE,
        peer_name TEXT,
        last_message TEXT,
        last_timestamp INTEGER,
        unread_count INTEGER DEFAULT 0
      )
    ''');

  }

  // ========== CHAT MESSAGES ==========

  Future<int> insertMessage(ChatMessage message) async {
    final db = await database;
    return await db.insert(
      'chat_messages',
      message.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateMessageStatus(
    String messageId,
    MessageStatus status,
  ) async {
    final db = await database;
    await db.update(
      'chat_messages',
      {'status': status.index},
      where: 'message_id = ?',
      whereArgs: [messageId],
    );
  }

  Future<List<ChatMessage>> getMessages(String peerId) async {
    final db = await database;
    final maps = await db.query(
      'chat_messages',
      where: 'sender_id = ? OR receiver_id = ?',
      whereArgs: [peerId, peerId],
      orderBy: 'timestamp ASC',
    );
    return maps.map((m) => ChatMessage.fromDbMap(m)).toList();
  }

  Future<List<ChatMessage>> getAllMessages() async {
    final db = await database;
    final maps = await db.query('chat_messages', orderBy: 'timestamp DESC');
    return maps.map((m) => ChatMessage.fromDbMap(m)).toList();
  }

  // ========== CONVERSATIONS ==========

  Future<void> updateConversation(
    String peerId,
    String peerName,
    String lastMessage,
    int timestamp,
  ) async {
    final db = await database;
    
    // Önce mevcut conversation var mı kontrol et
    final existing = await db.query(
      'conversations',
      where: 'peer_id = ?',
      whereArgs: [peerId],
    );
    
    if (existing.isEmpty) {
      // Yeni conversation oluştur
      await db.insert('conversations', {
        'peer_id': peerId,
        'peer_name': peerName,
        'last_message': lastMessage,
        'last_timestamp': timestamp,
        'unread_count': 0,
      });
    } else {
      // Sadece son mesaj ve timestamp güncelle (unread_count korunsun)
      await db.update(
        'conversations',
        {
          'peer_name': peerName,
          'last_message': lastMessage,
          'last_timestamp': timestamp,
        },
        where: 'peer_id = ?',
        whereArgs: [peerId],
      );
    }
  }

  Future<void> incrementUnread(String peerId) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE conversations SET unread_count = unread_count + 1 WHERE peer_id = ?',
      [peerId],
    );
  }

  Future<void> clearUnread(String peerId) async {
    final db = await database;
    await db.update(
      'conversations',
      {'unread_count': 0},
      where: 'peer_id = ?',
      whereArgs: [peerId],
    );
  }

  Future<List<Map<String, dynamic>>> getConversations() async {
    final db = await database;
    return await db.query('conversations', orderBy: 'last_timestamp DESC');
  }

  // ========== CACHED LOCATIONS ==========

  Future<void> cacheLocation(
    String userId,
    String userName,
    double lat,
    double lng,
  ) async {
    final db = await database;
    await db.insert('cached_locations', {
      'user_id': userId,
      'user_name': userName,
      'latitude': lat,
      'longitude': lng,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'is_synced': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> getUnsyncedLocations() async {
    final db = await database;
    return await db.query('cached_locations', where: 'is_synced = 0');
  }

  Future<void> markLocationSynced(String userId) async {
    final db = await database;
    await db.update(
      'cached_locations',
      {'is_synced': 1},
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }

  // ========== CLEANUP ==========

  Future<void> deleteOldMessages(int olderThanMs) async {
    final db = await database;
    await db.delete(
      'chat_messages',
      where: 'timestamp < ?',
      whereArgs: [olderThanMs],
    );
  }

  Future<void> clearAll() async {
    final db = await database;
    await db.delete('chat_messages');
    await db.delete('conversations');
    await db.delete('cached_locations');
  }
}
