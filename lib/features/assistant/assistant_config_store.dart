import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import 'assistant_config.dart';

/// 模型配置的本地文件存储。
class AssistantConfigStore {
  const AssistantConfigStore();

  static const _channel = MethodChannel('cn.lifelens.lifelens/storage');
  static const publicDirPath = '/storage/emulated/0/LifeLens';
  static const fileName = 'config.json';

  Future<AssistantConfig?> load() async {
    final privateDir = await _privateDir();
    if (privateDir != null) {
      final privateFile = File('$privateDir/$fileName');
      if (privateFile.existsSync()) return _readFile(privateFile.path);
    }

    final legacy = _readFile('$publicDirPath/$fileName');
    if (legacy != null && privateDir != null) {
      try {
        _writePrivate(privateDir, legacy);
      } on FileSystemException {
        // Keep the legacy configuration usable if migration cannot be saved.
      }
    }
    return legacy;
  }

  Future<String> save(AssistantConfig config) => savePrivate(config);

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

  Future<String?> activeConfigFilePath() async {
    final privateDir = await _privateDir();
    if (privateDir != null) {
      final privateFile = File('$privateDir/$fileName');
      if (privateFile.existsSync()) return privateFile.path;
    }
    final publicFile = File('$publicDirPath/$fileName');
    return publicFile.existsSync() ? publicFile.path : null;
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
    return _writePrivate(dir, config);
  }

  String _writePrivate(String dir, AssistantConfig config) {
    final file = File('$dir/$fileName');
    file.parent.createSync(recursive: true);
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
