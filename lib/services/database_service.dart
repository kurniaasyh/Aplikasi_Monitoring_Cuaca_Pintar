import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class DatabaseService {
  // Singleton: satu instance database untuk seluruh aplikasi.
  DatabaseService._();

  static final DatabaseService instance = DatabaseService._();

  static Database? _database;

  // Membuka database jika belum tersedia.
  Future<Database> get database async {
    if (_database != null) {
      return _database!;
    }

    _database = await _initDatabase();
    return _database!;
  }

  // Inisialisasi file database SQLite.
  Future<Database> _initDatabase() async {
    final databaseDirectory = await getDatabasesPath();

    final databasePath = p.join(
      databaseDirectory,
      'smart_weather.db',
    );

    return openDatabase(
      databasePath,
      version: 4,

      // Membuat seluruh tabel ketika database pertama kali dibuat.
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE search_history (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id TEXT NOT NULL,
            city TEXT NOT NULL,
            city_key TEXT NOT NULL,
            searched_at INTEGER NOT NULL,
            UNIQUE(user_id, city_key)
          )
        ''');

        await db.execute('''
          CREATE TABLE favorite_cities (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id TEXT NOT NULL,
            city TEXT NOT NULL,
            city_key TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            UNIQUE(user_id, city_key)
          )
        ''');

        await _createReminderTable(db);
        await _createWeatherMonitorTable(db);
      },

      // Upgrade database tanpa menghapus data lama.
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 3) {
          await _createReminderTable(db);
        }
        if (oldVersion < 4) {
          await _createWeatherMonitorTable(db);
        }
      },
    );
  }

  // Membuat tabel pengingat.
  Future<void> _createReminderTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS weather_reminders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        notification_id INTEGER NOT NULL UNIQUE,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        scheduled_at INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
  }

// Membuat tabel kota yang sedang dipantau.
  Future<void> _createWeatherMonitorTable(Database db) async {
    await db.execute('''
    CREATE TABLE IF NOT EXISTS weather_monitors (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id TEXT NOT NULL,
      city TEXT NOT NULL,
      city_key TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      UNIQUE(user_id, city_key)
    )
  ''');
  }

  // Normalisasi nama kota agar tidak tersimpan ganda.
  String _normalizeCity(String city) {
    return city.trim().toLowerCase();
  }

  // ================= RIWAYAT PENCARIAN =================

  Future<void> addSearchHistory({
    required String userId,
    required String city,
  }) async {
    final cleanCity = city.trim();

    if (cleanCity.isEmpty) return;

    final db = await database;

    await db.insert(
      'search_history',
      {
        'user_id': userId,
        'city': cleanCity,
        'city_key': _normalizeCity(cleanCity),
        'searched_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<String>> getSearchHistory(String userId) async {
    final db = await database;

    final result = await db.query(
      'search_history',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'searched_at DESC',
      limit: 10,
    );

    return result.map((row) => row['city'] as String).toList();
  }

  Future<void> removeSearchHistory({
    required String userId,
    required String city,
  }) async {
    final db = await database;

    await db.delete(
      'search_history',
      where: 'user_id = ? AND city_key = ?',
      whereArgs: [userId, _normalizeCity(city)],
    );
  }

  Future<void> clearSearchHistory(String userId) async {
    final db = await database;

    await db.delete(
      'search_history',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }

  // ================= KOTA FAVORIT =================

  Future<void> addFavoriteCity({
    required String userId,
    required String city,
  }) async {
    final cleanCity = city.trim();

    if (cleanCity.isEmpty) return;

    final db = await database;

    await db.insert(
      'favorite_cities',
      {
        'user_id': userId,
        'city': cleanCity,
        'city_key': _normalizeCity(cleanCity),
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<List<String>> getFavoriteCities(String userId) async {
    final db = await database;

    final result = await db.query(
      'favorite_cities',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at DESC',
    );

    return result.map((row) => row['city'] as String).toList();
  }

  Future<void> removeFavoriteCity({
    required String userId,
    required String city,
  }) async {
    final db = await database;

    await db.delete(
      'favorite_cities',
      where: 'user_id = ? AND city_key = ?',
      whereArgs: [userId, _normalizeCity(city)],
    );
  }

  Future<bool> isFavoriteCity({
    required String userId,
    required String city,
  }) async {
    final db = await database;

    final result = await db.query(
      'favorite_cities',
      columns: ['id'],
      where: 'user_id = ? AND city_key = ?',
      whereArgs: [userId, _normalizeCity(city)],
      limit: 1,
    );

    return result.isNotEmpty;
  }

  // ================= ALARM & SCHEDULER =================

  // Menambahkan pengingat ke SQLite.
  Future<int> addReminder({
    required String userId,
    required int notificationId,
    required String title,
    required String body,
    required DateTime scheduledAt,
  }) async {
    final db = await database;

    return db.insert(
      'weather_reminders',
      {
        'user_id': userId,
        'notification_id': notificationId,
        'title': title,
        'body': body,
        'scheduled_at': scheduledAt.millisecondsSinceEpoch,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
    );
  }

  // Mengambil semua pengingat milik pengguna.
  Future<List<Map<String, Object?>>> getReminders(
    String userId,
  ) async {
    final db = await database;

    return db.query(
      'weather_reminders',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'scheduled_at ASC',
    );
  }

  // Menghapus pengingat berdasarkan ID.
  Future<void> deleteReminder({
    required String userId,
    required int reminderId,
  }) async {
    final db = await database;

    await db.delete(
      'weather_reminders',
      where: 'id = ? AND user_id = ?',
      whereArgs: [reminderId, userId],
    );
  }
  // ================= WEATHER MONITORING =================

// Menambahkan kota ke daftar pemantauan.
  Future<void> addWeatherMonitor({
    required String userId,
    required String city,
  }) async {
    final cleanCity = city.trim();

    if (cleanCity.isEmpty) return;

    final db = await database;

    await db.insert(
      'weather_monitors',
      {
        'user_id': userId,
        'city': cleanCity,
        'city_key': _normalizeCity(cleanCity),
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

// Mengambil daftar kota yang dipantau pengguna.
  Future<List<Map<String, Object?>>> getWeatherMonitors(
    String userId,
  ) async {
    final db = await database;

    return db.query(
      'weather_monitors',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at DESC',
    );
  }

// Menghapus kota dari daftar pemantauan.
  Future<void> removeWeatherMonitor({
    required String userId,
    required String city,
  }) async {
    final db = await database;

    await db.delete(
      'weather_monitors',
      where: 'user_id = ? AND city_key = ?',
      whereArgs: [userId, _normalizeCity(city)],
    );
  }
}
