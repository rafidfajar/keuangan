import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/transaksi.dart';

class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const String _dbName = 'efinance.db';
  static const int _dbVersion = 3;
  static const String tableTransaksi = 'Transaksi';

  Database? _database;

  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  // Dipanggil saat install baru (database belum ada)
  Future<void> _onCreate(Database db, int version) async {
    await _createTableTransaksi(db);
  }

  // Dipanggil saat database lama dinaikkan versinya
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      await _createTableTransaksi(db);
      await db.execute('DROP TABLE IF EXISTS pemasukan');
      await db.execute('DROP TABLE IF EXISTS pengeluaran');
    }
  }

  Future<void> _createTableTransaksi(Database db) async {
    await db.execute('''
    CREATE TABLE IF NOT EXISTS $tableTransaksi (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      jenis TEXT NOT NULL,
      kategori TEXT NOT NULL,
      jumlah REAL NOT NULL,
      tanggal TEXT NOT NULL
    )
  ''');
  }

  Future<int> insertTransaksi(Transaksi transaksi) async {
    final db = await database;
    return db.insert(
      tableTransaksi,
      transaksi.toMap()..remove('id'),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // READ (terbaru di atas)
  Future<List<Transaksi>> getTransaksi() async {
    final db = await database;
    final result = await db.query(
      tableTransaksi,
      orderBy: 'tanggal DESC, id DESC',
    );
    return result.map((e) => Transaksi.fromMap(e)).toList();
  }

  Future<List<Transaksi>> getTransaksiPengeluaran() async {
    final db = await database;
    final result = await db.query(
      tableTransaksi,
      where: 'jenis= ?',
      whereArgs: ['Pengeluaran'],
      orderBy: 'tanggal DESC, id DESC',
    );
    return result.map((e) => Transaksi.fromMap(e)).toList();
  }

  Future<List<Transaksi>> getTransaksiPemasukan() async {
    final db = await database;
    final result = await db.query(
      tableTransaksi,
      where: 'jenis= ?',
      whereArgs: ['Pemasukan'],
      orderBy: 'tanggal DESC, id DESC',
    );
    return result.map((e) => Transaksi.fromMap(e)).toList();
  }

  // UPDATE
  Future<int> updateTransaksi(Transaksi transaksi) async {
    final db = await database;
    return db.update(
      tableTransaksi,
      transaksi.toMap(),
      where: 'id = ?',
      whereArgs: [transaksi.id],
    );
  }

  // DELETE
  Future<int> deleteTransaksi(int id) async {
    final db = await database;
    return db.delete(tableTransaksi, where: 'id = ?', whereArgs: [id]);
  }

  // Total semua Transaksi
  Future<double> getTotalTransaksi() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT SUM(amount) AS total FROM $tableTransaksi',
    );
    final total = result.first['total'];
    return total == null ? 0 : (total as num).toDouble();
  }

  // ANALISIS KEUANGAN BERDASARKAN PERIODE
  Future<Map<String, dynamic>> getRingkasanKeuangan({
    required String tanggalMulai,
    required String tanggalAkhir,
  }) async {
    final db = await database;

    // Total transaksi
    final transaksi = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(amount), 0) AS total
      FROM $tableTransaksi
      WHERE date >= ? AND date <= ?
      ''',
      [tanggalMulai, tanggalAkhir],
    );

    // Total pengeluaran
    final pengeluaran = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(amount), 0) AS total
      FROM $tableTransaksi
      WHERE date >= ? AND date <= ? AND jenis= ?
      ''',
      [tanggalMulai, tanggalAkhir, 'Pengeluaran'],
    );

    // Pengeluaran berdasarkan kategori
    final kategoriPengeluaran = await db.rawQuery(
      '''
      SELECT
        kategori,
        SUM(jumlah) AS total,
        COUNT(*) AS jumlah_transaksi
      FROM $tableTransaksi
      WHERE date >= ? AND date <= ? AND jenis= ?
      GROUP BY category
      ORDER BY total DESC
      ''',
      [tanggalMulai, tanggalAkhir, 'Pengeluaran'],
    );

    // Transaksi berdasarkan kategori
    final kategoriTransaksi = await db.rawQuery(
      '''
      SELECT
        kategori,
        SUM(jumlah) AS total,
        COUNT(*) AS jumlah_transaksi
      FROM $tableTransaksi
      WHERE date >= ? AND date <= ?
      GROUP BY category
      ORDER BY total DESC
      ''',
      [tanggalMulai, tanggalAkhir],
    );

    final totalTransaksi = (transaksi.first['total'] as num).toDouble();

    final totalPengeluaran = (pengeluaran.first['total'] as num).toDouble();

    return {
      'tanggal_mulai': tanggalMulai,
      'tanggal_akhir': tanggalAkhir,
      'total_transaksi': totalTransaksi,
      'total_pengeluaran': totalPengeluaran,
      'saldo_bersih': totalTransaksi - totalPengeluaran,
      'kategori_transaksi': kategoriTransaksi,
      'kategori_pengeluaran': kategoriPengeluaran,
      'jumlah_transaksi_transaksi': kategoriTransaksi.fold<int>(
        0,
        (total, item) => total + (item['jumlah_transaksi'] as int),
      ),
      'jumlah_transaksi_pengeluaran': kategoriPengeluaran.fold<int>(
        0,
        (total, item) => total + (item['jumlah_transaksi'] as int),
      ),
    };
  }
}
