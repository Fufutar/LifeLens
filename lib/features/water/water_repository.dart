import '../../data/app_database.dart';

class WaterRecord {
  const WaterRecord({
    required this.id,
    required this.amountMl,
    required this.recordedAt,
  });

  final int id;
  final int amountMl;
  final DateTime recordedAt;
}

class WaterRepository {
  const WaterRepository();

  Future<int> add(int amountMl, {DateTime? recordedAt}) async {
    if (amountMl <= 0 || amountMl > 5000) {
      throw ArgumentError.value(amountMl, 'amountMl', '请输入 1–5000 毫升');
    }
    final db = await AppDatabase.instance.database;
    return db.insert('water_records', {
      'amount_ml': amountMl,
      'recorded_at_ms': (recordedAt ?? DateTime.now()).millisecondsSinceEpoch,
    });
  }

  Future<List<WaterRecord>> forDay(DateTime day) async {
    final db = await AppDatabase.instance.database;
    final start = DateTime(day.year, day.month, day.day).millisecondsSinceEpoch;
    final end = DateTime(
      day.year,
      day.month,
      day.day + 1,
    ).millisecondsSinceEpoch;
    final rows = await db.query(
      'water_records',
      where: 'recorded_at_ms >= ? AND recorded_at_ms < ?',
      whereArgs: [start, end],
      orderBy: 'recorded_at_ms DESC, id DESC',
    );
    return rows
        .map(
          (row) => WaterRecord(
            id: row['id'] as int,
            amountMl: row['amount_ml'] as int,
            recordedAt: DateTime.fromMillisecondsSinceEpoch(
              row['recorded_at_ms'] as int,
            ),
          ),
        )
        .toList();
  }

  /// [start, end) 之间的全部饮水记录，趋势页用
  Future<List<WaterRecord>> between(DateTime start, DateTime end) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'water_records',
      where: 'recorded_at_ms >= ? AND recorded_at_ms < ?',
      whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
    );
    return rows
        .map(
          (row) => WaterRecord(
            id: row['id'] as int,
            amountMl: row['amount_ml'] as int,
            recordedAt: DateTime.fromMillisecondsSinceEpoch(
              row['recorded_at_ms'] as int,
            ),
          ),
        )
        .toList();
  }

  Future<int> totalForDay(DateTime day) async {
    final records = await forDay(day);
    return records.fold<int>(0, (total, record) => total + record.amountMl);
  }

  Future<void> delete(int id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('water_records', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateAmount(int id, int amountMl) async {
    if (amountMl <= 0 || amountMl > 5000) {
      throw ArgumentError.value(amountMl, 'amountMl', '请输入 1–5000 毫升');
    }
    final db = await AppDatabase.instance.database;
    await db.update(
      'water_records',
      {'amount_ml': amountMl},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<WaterRecord?> byId(int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'water_records',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty
        ? null
        : WaterRecord(
            id: rows.first['id'] as int,
            amountMl: rows.first['amount_ml'] as int,
            recordedAt: DateTime.fromMillisecondsSinceEpoch(
              rows.first['recorded_at_ms'] as int,
            ),
          );
  }
}
