import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import 'assistant_config.dart';

/// 模型配置的文件存储。
///
/// 为了调试方便，优先写到 /storage/emulated/0/LifeLens/config.json；
/// 系统不授权或写不进去时，自动退到应用私有目录，保证重启后仍能读回。
class AssistantConfigStore {
  const AssistantConfigStore();

  static const _channel = MethodChannel('cn.lifelens.lifelens/storage');
  static const publicDirPath = '/storage/emulated/0/LifeLens';
  static const fileName = 'config.json';

  Future<AssistantConfig?> load() async {
    final public = _readFile('$publicDirPath/$fileName');
    if (public != null) return public;
    final privateDir = await _privateDir();
    if (privateDir == null) return null;
    return _readFile('$privateDir/$fileName');
  }

  Future<String> save(AssistantConfig config) async {
    if (await savePublic(config)) return '$publicDirPath/$fileName';
    return savePrivate(config);
  }

  Future<bool> savePublic(AssistantConfig config) async {
    try {
      final dir = Directory(publicDirPath);
      dir.createSync(recursive: true);
      final file = File('${dir.path}/$fileName');
      file.writeAsStringSync(jsonEncode(config.toJson()), flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 当前真正生效的配置文件路径：公共目录有就优先，否则返回私有目录。
  Future<String?> activeConfigFilePath() async {
    final publicFile = File('$publicDirPath/$fileName');
    if (publicFile.existsSync()) return publicFile.path;
    final privateDir = await _privateDir();
    if (privateDir == null) return null;
    final privateFile = File('$privateDir/$fileName');
    if (privateFile.existsSync()) return privateFile.path;
    return null;
  }

  Future<String?> databaseDirectory() async {
    try {
      return await getDatabasesPath();
    } catch (_) {
      return null;
    }
  }

  Future<String> savePrivate(AssistantConfig config) async {
    final dir = await _privateDir() ?? Directory.systemTemp.path;
    final file = File('$dir/$fileName');
    file.writeAsStringSync(jsonEncode(config.toJson()), flush: true);
    return file.path;
  }

  /// Android 11 及以上是否已获得“所有文件访问”；旧系统按可写处理。
  Future<bool> isExternalStorageManager() async {
    try {
      return await _channel.invokeMethod<bool>('isExternalStorageManager') ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// 打开系统“所有文件访问”设置页，返回时机是用户从该页回到 App。
  Future<void> openAllFilesAccessSettings() async {
    try {
      await _channel.invokeMethod<void>('openAllFilesAccessSettings');
    } catch (_) {
      // 打不开设置页时静默失败，保存会走私有目录。
    }
  }

  Future<String?> _privateDir() async {
    try {
      return await getDatabasesPath();
    } catch (_) {
      return null;
    }
  }

  AssistantConfig? _readFile(String path) {
    try {
      final file = File(path);
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return null;
      return AssistantConfig.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }
}
