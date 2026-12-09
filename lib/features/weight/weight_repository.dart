import '../../data/app_database.dart';

class WeightRecord {
  const WeightRecord({
    required this.id,
    required this.grams,
    required this.recordedAt,
  });

  final int id;
  final int grams;
  final DateTime recordedAt;

  double get kilograms => grams / 1000;
  String get label => WeightRepository.formatGrams(grams);
}

class WeightRepository {
  const WeightRepository();

  static int gramsFromKilograms(double kilograms) {
    if (!kilograms.isFinite || kilograms < 20 || kilograms > 500) {
      throw ArgumentError.value(kilograms, 'kilograms', '请输入 20–500 千克');
    }
    return (kilograms * 100).round() * 10;
  }

  static String formatGrams(int grams) => grams % 100 == 0
      ? (grams / 1000).toStringAsFixed(1)
      : (grams / 1000).toStringAsFixed(2);

  Future<int> add(double kilograms, {DateTime? recordedAt}) async {
    final db = await AppDatabase.instance.database;
    return db.insert('weight_records', {
      'weight_g': gramsFromKilograms(kilograms),
      'recorded_at_ms': (recordedAt ?? DateTime.now()).millisecondsSinceEpoch,
    });
  }

  Future<List<WeightRecord>> recent({int limit = 30}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'weight_records',
      orderBy: 'recorded_at_ms DESC, id DESC',
      limit: limit,
    );
    return rows
        .map(
          (row) => WeightRecord(
            id: row['id'] as int,
            grams: row['weight_g'] as int,
            recordedAt: DateTime.fromMillisecondsSinceEpoch(
              row['recorded_at_ms'] as int,
            ),
          ),
        )
        .toList();
  }

  Future<void> update(int id, double kilograms) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'weight_records',
      {'weight_g': gramsFromKilograms(kilograms)},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> delete(int id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('weight_records', where: 'id = ?', whereArgs: [id]);
  }

  Future<WeightRecord?> byId(int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'weight_records',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty
        ? null
        : WeightRecord(
            id: rows.first['id'] as int,
            grams: rows.first['weight_g'] as int,
            recordedAt: DateTime.fromMillisecondsSinceEpoch(
              rows.first['recorded_at_ms'] as int,
            ),
          );
  }
}
