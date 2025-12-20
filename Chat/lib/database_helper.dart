import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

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
        ttl INTEGER
      )
    ''');
    // role: 0 = Normal vatandaş, 1 = Depremzede, 2 = AFAD (yetkili kişi)
    // rol 0 ise packet taşayacaksın sadece depolayacak
    // rol 1 hem packet taşayıp hem oluşturcak depolamayacak (sadece kendi bilgisini depolayacak)
    // rol 2 ise packet taşayacaksın sadece depolayacak

    // status: kurtarıldı kurtarılmadı (kurtarıldı ise kurtarıldığı için artık packet atmasına gerek olmayacak)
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
      return -1;
    }
    Database db = await database;
    return await db.insert(
      'messages',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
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
    return await db.delete(
      'messages',
      where: 'ttl < ?',
      whereArgs: [currentTime],
    );
  }
}
