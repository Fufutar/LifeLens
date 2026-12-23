import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../../data/app_database.dart';
import '../../ui/tokens.dart';

/// Lens 助手的内置柔和形象预设。
/// 全部取自设计系统 LL 色系，延续暖白卡片与克制温润的陪伴感。
class LensPreset {
  const LensPreset({
    required this.id,
    required this.label,
    required this.primary,
    required this.soft,
    required this.accent,
  });

  final String id;
  final String label;
  final Color primary;
  final Color soft;
  final Color accent;
}

const lensPresets = <LensPreset>[
  LensPreset(
    id: 'moss',
    label: '青苔镜头',
    primary: LL.brand,
    soft: LL.brandSoft,
    accent: Color(0xFF4F8A6B),
  ),
  LensPreset(
    id: 'mist',
    label: '水雾微光',
    primary: LL.water,
    soft: LL.waterSoft,
    accent: Color(0xFF5D9FC9),
  ),
  LensPreset(
    id: 'apricot',
    label: '暖杏晨光',
    primary: LL.food,
    soft: LL.foodSoft,
    accent: Color(0xFFE59D55),
  ),
  LensPreset(
    id: 'lavender',
    label: '静谧夜空',
    primary: LL.sleep,
    soft: LL.sleepSoft,
    accent: Color(0xFF8B82C4),
  ),
  LensPreset(
    id: 'slate',
    label: '素雅原石',
    primary: LL.weight,
    soft: LL.weightSoft,
    accent: Color(0xFF6E8E87),
  ),
];

LensPreset lensPresetById(String id) => lensPresets.firstWhere(
  (p) => p.id == id,
  orElse: () => lensPresets.first,
);

/// 助手个人形象与称呼配置，默认名为 Lens。
class LensPersona {
  const LensPersona({
    this.name = defaultName,
    this.tagline = defaultTagline,
    this.presetId = 'moss',
    this.customAvatarPath,
  });

  static const defaultName = 'Lens';
  static const defaultTagline = '说说今天吃了什么、动了多久，剩下的交给我';

  final String name;
  final String tagline;
  final String presetId;
  final String? customAvatarPath;

  static const defaults = LensPersona();

  String get displayName => name.trim().isEmpty ? defaultName : name.trim();
  String get displayTagline =>
      tagline.trim().isEmpty ? defaultTagline : tagline.trim();

  bool get hasCustomAvatar =>
      customAvatarPath != null &&
      customAvatarPath!.isNotEmpty &&
      File(customAvatarPath!).existsSync();

  LensPersona copyWith({
    String? name,
    String? tagline,
    String? presetId,
    String? customAvatarPath,
    bool clearCustomAvatar = false,
  }) => LensPersona(
    name: name ?? this.name,
    tagline: tagline ?? this.tagline,
    presetId: presetId ?? this.presetId,
    customAvatarPath: clearCustomAvatar
        ? null
        : (customAvatarPath ?? this.customAvatarPath),
  );

  Map<String, dynamic> toJson() => {
    'name': displayName,
    'tagline': displayTagline,
    'presetId': presetId,
    if (customAvatarPath != null) 'customAvatarPath': customAvatarPath,
  };

  factory LensPersona.fromJson(Map<String, dynamic> json) => LensPersona(
    name: (json['name'] as String?) ?? defaultName,
    tagline: (json['tagline'] as String?) ?? defaultTagline,
    presetId: (json['presetId'] as String?) ?? 'moss',
    customAvatarPath: json['customAvatarPath'] as String?,
  );
}

class LensPersonaStore {
  const LensPersonaStore();

  static const _kvKey = 'lens_persona_v1';

  Future<LensPersona> load() async {
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.query(
        'kv',
        where: 'key = ?',
        whereArgs: [_kvKey],
        limit: 1,
      );
      if (rows.isEmpty) return LensPersona.defaults;
      final raw = rows.first['value'] as String?;
      if (raw == null || raw.isEmpty) return LensPersona.defaults;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return LensPersona.defaults;
      return LensPersona.fromJson(decoded);
    } catch (_) {
      return LensPersona.defaults;
    }
  }

  Future<void> save(LensPersona persona) async {
    final db = await AppDatabase.instance.database;
    await db.insert('kv', {
      'key': _kvKey,
      'value': jsonEncode(persona.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// 将相册选中的图片复制到应用私有目录，避免原图移动或清理后失效。
  Future<String> persistAvatarFile(String sourcePath) async {
    final dirPath = await getDatabasesPath();
    final avatarDir = Directory('$dirPath/avatars');
    avatarDir.createSync(recursive: true);
    final ext = sourcePath.contains('.')
        ? sourcePath.substring(sourcePath.lastIndexOf('.')).toLowerCase()
        : '.jpg';
    final safeExt = ext.length <= 6 ? ext : '.jpg';
    final dest = File(
      '${avatarDir.path}/lens_${DateTime.now().millisecondsSinceEpoch}$safeExt',
    );
    await File(sourcePath).copy(dest.path);
    return dest.path;
  }
}

/// Lens 形象头像：支持用户相册照片，或由 CustomPainter 绘制的极简柔和光学镜头形象。
class LensAvatar extends StatelessWidget {
  const LensAvatar({
    super.key,
    required this.persona,
    this.size = 40,
    this.showRing = false,
  });

  final LensPersona persona;
  final double size;
  final bool showRing;

  @override
  Widget build(BuildContext context) {
    final preset = lensPresetById(persona.presetId);
    final Widget core;
    if (persona.hasCustomAvatar) {
      core = ClipOval(
        child: Image.file(
          File(persona.customAvatarPath!),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _BuiltInLensMark(
            preset: preset,
            size: size,
          ),
        ),
      );
    } else {
      core = _BuiltInLensMark(preset: preset, size: size);
    }

    if (!showRing) return core;
    return Container(
      padding: EdgeInsets.all(size * 0.08),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: preset.soft.withValues(alpha: 0.7),
      ),
      child: core,
    );
  }
}

/// 极简温润的 Lens 图形标识：柔和圆底 + 同心光圈 + 双瞳高光 + 微弧笑意。
class _BuiltInLensMark extends StatelessWidget {
  const _BuiltInLensMark({required this.preset, required this.size});

  final LensPreset preset;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(
      painter: _LensAvatarPainter(preset: preset),
    ),
  );
}

class _LensAvatarPainter extends CustomPainter {
  const _LensAvatarPainter({required this.preset});

  final LensPreset preset;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;

    // 1. 温润底圆
    canvas.drawCircle(c, r, Paint()..color = preset.soft);

    // 2. 柔和内光圈
    canvas.drawCircle(
      c,
      r * 0.72,
      Paint()
        ..color = preset.primary.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, size.width * 0.045),
    );

    // 3. 主镜头圆核（略微偏上，呈现轻松灵动的视觉重心）
    final coreCenter = Offset(c.dx, c.dy - r * 0.04);
    final coreR = r * 0.44;
    canvas.drawCircle(coreCenter, coreR, Paint()..color = preset.primary);

    // 4. 镜头内柔光环
    canvas.drawCircle(
      coreCenter,
      coreR * 0.62,
      Paint()
        ..color = preset.accent.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, size.width * 0.03),
    );

    // 5. 右上角一枚轻盈高光点 + 左下角一枚微光点（赋予“镜头/生命感”而不显生硬）
    canvas.drawCircle(
      Offset(coreCenter.dx + coreR * 0.28, coreCenter.dy - coreR * 0.26),
      coreR * 0.22,
      Paint()..color = LL.surface.withValues(alpha: 0.92),
    );
    canvas.drawCircle(
      Offset(coreCenter.dx - coreR * 0.26, coreCenter.dy + coreR * 0.24),
      coreR * 0.10,
      Paint()..color = LL.surface.withValues(alpha: 0.55),
    );

    // 6. 底部极轻的一抹微笑弧线（仅在大尺寸或常规尺寸下自然呈现）
    if (size.width >= 28) {
      final smileRect = Rect.fromCenter(
        center: Offset(c.dx, c.dy + r * 0.46),
        width: r * 0.46,
        height: r * 0.22,
      );
      canvas.drawArc(
        smileRect,
        0.15 * math.pi,
        0.70 * math.pi,
        false,
        Paint()
          ..color = preset.primary.withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.3, size.width * 0.042)
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LensAvatarPainter oldDelegate) =>
      oldDelegate.preset.id != preset.id;
}
