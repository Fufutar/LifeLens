import 'package:flutter/material.dart';

/// 全局视觉 token：颜色、圆角、间距、文字层级集中在这里，页面不再各自写色值。
abstract final class LL {
  // 底色与文字
  static const paper = Color(0xFFF6F5F0);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceMuted = Color(0xFFEFEEE7);
  static const ink = Color(0xFF1F2A24);
  static const inkSoft = Color(0xFF5E6B63);
  static const inkFaint = Color(0xFF97A29B);
  static const line = Color(0xFFE6E5DD);

  // 品牌主色：比原来的墨绿更亮一点，只用在强调处
  static const brand = Color(0xFF2F6B55);
  static const brandSoft = Color(0xFFDCEBE2);
  static const accent = Color(0xFFD9EBA0);

  // 分类色：每类一个浅底 + 一个深色前景
  static const water = Color(0xFF3D8C9A);
  static const waterSoft = Color(0xFFE0F0F1);
  static const weight = Color(0xFF7A7444);
  static const weightSoft = Color(0xFFEFEDDA);
  static const food = Color(0xFFB07A2E);
  static const foodSoft = Color(0xFFF6EBD9);
  static const move = Color(0xFFB8613F);
  static const moveSoft = Color(0xFFF6E3DA);
  static const sleep = Color(0xFF6A63A0);
  static const sleepSoft = Color(0xFFE9E7F4);

  static const danger = Color(0xFFB4453A);

  // 圆角
  static const rSm = 12.0;
  static const rMd = 18.0;
  static const rLg = 26.0;

  // 页面左右留白
  static const gutter = 20.0;

  static const shadow = [
    BoxShadow(color: Color(0x0F1F2A24), blurRadius: 18, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x081F2A24), blurRadius: 3, offset: Offset(0, 1)),
  ];

  // 文字层级
  static const display = TextStyle(
    fontSize: 28,
    height: 1.25,
    fontWeight: FontWeight.w700,
    color: ink,
    letterSpacing: -0.3,
  );
  static const title = TextStyle(
    fontSize: 18,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: ink,
  );
  static const body = TextStyle(fontSize: 14, height: 1.5, color: ink);
  static const caption = TextStyle(fontSize: 12, height: 1.4, color: inkSoft);
  static const overline = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: inkFaint,
    letterSpacing: 0.4,
  );

  /// 大号数字：等宽数字，避免数值变化时跳动
  static TextStyle number(double size, {Color color = ink}) => TextStyle(
    fontSize: size,
    height: 1.1,
    fontWeight: FontWeight.w700,
    color: color,
    letterSpacing: -0.5,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

String twoDigits(int value) => value.toString().padLeft(2, '0');

String hhmm(DateTime t) => '${twoDigits(t.hour)}:${twoDigits(t.minute)}';

const weekdayNames = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

String greetingFor(DateTime now) {
  final h = now.hour;
  if (h < 5) return '夜深了';
  if (h < 11) return '早上好';
  if (h < 13) return '中午好';
  if (h < 18) return '下午好';
  return '晚上好';
}

/// “今天 / 昨天 / 3 天前 / 10月2日”，比纯日期更好读。
String relativeDay(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final days = DateTime(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime(t.year, t.month, t.day)).inDays;
  if (days == 0) return '今天';
  if (days == 1) return '昨天';
  if (days > 1 && days < 7) return '$days 天前';
  return '${t.month}月${t.day}日';
}
