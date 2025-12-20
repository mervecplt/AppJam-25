import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:url_launcher/url_launcher.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  static Database? _database;

  factory DatabaseHelper() {
    return _instance;
  }

  DatabaseHelper._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path = join(await getDatabasesPath(), 'messages.db');
    return await openDatabase(
      path,
      version: 3,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE messages(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        content TEXT,
        latitude REAL,
        longitude REAL,
        timestamp INTEGER,
        is_synced INTEGER,
        role INTEGER,
        status INTEGER,
        ttl INTEGER,
        email1 TEXT,
        email2 TEXT,
        email3 TEXT
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      await db.execute('DROP TABLE IF EXISTS messages');
      await _onCreate(db, newVersion);
    }
  }

  Future<int> insertMessage(Map<String, dynamic> row) async {
    // Role kontrolü: Eğer role 0 ise veritabanına ekleme
    if (row['role'] == 0) {
      // burada email 1-2-3 e {name} güvendedir maili atılacak
        final List<String> emails = [];
        if (row['email1'] != null && row['email1'].toString().isNotEmpty) emails.add(row['email1']);
        if (row['email2'] != null && row['email2'].toString().isNotEmpty) emails.add(row['email2']);
        if (row['email3'] != null && row['email3'].toString().isNotEmpty) emails.add(row['email3']);

        if (emails.isNotEmpty) {
          final String name = row['name'] ?? 'Kullanıcı';
          final Uri emailLaunchUri = Uri(
            scheme: 'mailto',
            path: emails.join(','),
            queryParameters: {
              'subject': '$name Güvende',
              'body': '$name güvendedir.',
            },
          );

          try {
            if (await canLaunchUrl(emailLaunchUri)) {
              await launchUrl(emailLaunchUri);
            }
          } catch (e) {
            // Hata durumunda loglanabilir
            print('Email gönderilemedi: $e');
          }
        }
      return -1;
    }
    Database db = await database;
    return await db.insert('messages', row, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> getMessages() async {
    Database db = await database;
    return await db.query('messages', orderBy: 'timestamp DESC');
  }

  Future<int> deleteMessage(int id) async {
    Database db = await database;
    return await db.delete('messages', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteExpiredMessages() async {
    Database db = await database;
    int currentTime = DateTime.now().millisecondsSinceEpoch;
    return await db.delete('messages', where: 'ttl < ?', whereArgs: [currentTime]);
  }
}
