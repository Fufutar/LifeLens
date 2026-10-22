import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final directory = await getDatabasesPath();
    _database = await openDatabase(
      path.join(directory, 'lifelens.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE water_records (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            amount_ml INTEGER NOT NULL CHECK (amount_ml > 0),
            recorded_at_ms INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX water_records_time ON water_records(recorded_at_ms)',
        );
      },
    );
    return _database!;
  }
}
