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
      version: 9,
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
        await _createWeightRecords(db);
        await _createProfileAndGoals(db);
        await _createSleepRecords(db);
        await _createExerciseRecords(db);
        await _addCustomExercises(db);
        await _createFood(db);
        await _createAssistantChatAndMemory(db);
        await _createAssistantUsage(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createWeightRecords(db);
        if (oldVersion < 3) await _createProfileAndGoals(db);
        if (oldVersion < 4) await _createSleepRecords(db);
        if (oldVersion < 5) await _createExerciseRecords(db);
        if (oldVersion < 6) await _addCustomExercises(db);
        if (oldVersion < 7) await _createFood(db);
        if (oldVersion < 8) await _createAssistantChatAndMemory(db);
        if (oldVersion < 9) await _createAssistantUsage(db);
      },
    );
    return _database!;
  }

  static Future<void> _createWeightRecords(Database db) async {
    await db.execute('''
      CREATE TABLE weight_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        weight_g INTEGER NOT NULL CHECK (weight_g > 0),
        recorded_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX weight_records_time ON weight_records(recorded_at_ms)',
    );
  }

  /// v3：个人档案（单行）与健康目标。
  /// 目标表只追加不覆盖：每次修改新插一行，最新一行即当前值，旧行就是变更历史。
  static Future<void> _createProfileAndGoals(Database db) async {
    await db.execute('''
      CREATE TABLE profile (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        sex TEXT CHECK (sex IN ('male', 'female')),
        birth_year INTEGER,
        height_mm INTEGER CHECK (height_mm IS NULL OR height_mm > 0),
        activity_level TEXT,
        diet_note TEXT,
        updated_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        goal_key TEXT NOT NULL,
        value_int INTEGER,
        value_text TEXT,
        effective_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX goals_key_time ON goals(goal_key, effective_at_ms)',
    );
  }

  /// v4：睡眠。只存入睡和起床两个时间点，时长和“算在哪天”都由它们推出。
  static Future<void> _createSleepRecords(Database db) async {
    await db.execute('''
      CREATE TABLE sleep_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bed_at_ms INTEGER NOT NULL,
        wake_at_ms INTEGER NOT NULL CHECK (wake_at_ms > bed_at_ms)
      )
    ''');
    await db.execute(
      'CREATE INDEX sleep_records_wake ON sleep_records(wake_at_ms)',
    );
  }

  /// v5：运动。kcal 在保存时按当时体重估算并存下来，之后体重变化不影响旧记录。
  static Future<void> _createExerciseRecords(Database db) async {
    await db.execute('''
      CREATE TABLE exercise_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        minutes INTEGER NOT NULL CHECK (minutes > 0),
        intensity TEXT NOT NULL,
        started_at_ms INTEGER NOT NULL,
        kcal INTEGER,
        note TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX exercise_records_time ON exercise_records(started_at_ms)',
    );
  }

  /// v6：用户自定义运动。热量按“每分钟”或“每次”存，二选一。
  /// 记录表加两列：custom_id 指向自定义运动；kcal_manual 标记热量是用户手填的。
  static Future<void> _addCustomExercises(Database db) async {
    await db.execute('''
      CREATE TABLE custom_exercises (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        kcal_mode TEXT NOT NULL CHECK (kcal_mode IN ('per_minute', 'per_session')),
        kcal_value REAL NOT NULL CHECK (kcal_value > 0),
        created_at_ms INTEGER NOT NULL,
        archived INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'ALTER TABLE exercise_records ADD COLUMN custom_id INTEGER',
    );
    await db.execute(
      'ALTER TABLE exercise_records ADD COLUMN kcal_manual INTEGER NOT NULL DEFAULT 0',
    );
  }

  /// v7：饮食。
  /// - foods：内置（source='cn6'）和自定义（source='custom'）放一张表，营养值按每 100 g 可食部，
  ///   未测定为 NULL，不当 0。内置数据由 FoodRepository 从 assets 导入。
  /// - meal_items：保存时把营养值按克重算好存下（快照），之后改了食物不影响历史。
  /// - meal_templates：用户固定的食物组合，例如“早餐：鸡蛋 + 牛奶 + 面包”。
  static Future<void> _createFood(Database db) async {
    await db.execute('''
      CREATE TABLE foods (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source TEXT NOT NULL,
        code TEXT,
        name TEXT NOT NULL,
        category TEXT,
        edible_pct INTEGER NOT NULL DEFAULT 100,
        kcal REAL,
        protein REAL,
        fat REAL,
        carbs REAL,
        fiber REAL,
        sodium REAL,
        flags INTEGER NOT NULL DEFAULT 0,
        serving_g REAL,
        serving_name TEXT,
        archived INTEGER NOT NULL DEFAULT 0,
        UNIQUE (source, code)
      )
    ''');
    await db.execute('CREATE INDEX foods_name ON foods(name)');
    await db.execute('''
      CREATE TABLE meal_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        day TEXT NOT NULL,
        meal TEXT NOT NULL,
        food_id INTEGER,
        name TEXT NOT NULL,
        grams REAL NOT NULL CHECK (grams > 0),
        kcal REAL,
        protein REAL,
        fat REAL,
        carbs REAL,
        created_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX meal_items_day ON meal_items(day, meal)');
    await db.execute('''
      CREATE TABLE meal_templates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        created_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE meal_template_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        template_id INTEGER NOT NULL REFERENCES meal_templates(id) ON DELETE CASCADE,
        food_id INTEGER NOT NULL,
        grams REAL NOT NULL CHECK (grams > 0),
        position INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE kv (
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');
  }

  /// v8：AI 助手多会话历史与分层长期记忆（严格与聊天消息分离）。
  static Future<void> _createAssistantChatAndMemory(Database db) async {
    await db.execute('''
      CREATE TABLE chat_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        created_at_ms INTEGER NOT NULL,
        updated_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX chat_sessions_updated ON chat_sessions(updated_at_ms DESC)',
    );
    await db.execute('''
      CREATE TABLE chat_messages (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id INTEGER NOT NULL REFERENCES chat_sessions(id) ON DELETE CASCADE,
        role TEXT NOT NULL CHECK (role IN ('user', 'assistant')),
        content TEXT NOT NULL,
        actions_json TEXT,
        created_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX chat_messages_session_time ON chat_messages(session_id, created_at_ms, id)',
    );
    await db.execute('''
      CREATE TABLE memory_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL CHECK (category IN ('preference', 'habit', 'health_note', 'goal_context')),
        content TEXT NOT NULL,
        source TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'archived')),
        created_at_ms INTEGER NOT NULL,
        updated_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX memory_items_status_time ON memory_items(status, updated_at_ms DESC)',
    );
  }

  /// v9：AI 助手 Token 用量与费用估算流水表。
  static Future<void> _createAssistantUsage(Database db) async {
    await db.execute('''
      CREATE TABLE ai_usage_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        provider_id TEXT NOT NULL,
        model_id TEXT NOT NULL,
        prompt_tokens INTEGER NOT NULL DEFAULT 0,
        completion_tokens INTEGER NOT NULL DEFAULT 0,
        total_tokens INTEGER NOT NULL DEFAULT 0,
        estimated_cost_cny REAL NOT NULL DEFAULT 0,
        created_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX ai_usage_logs_time ON ai_usage_logs(created_at_ms DESC)',
    );
  }
}
