import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

/// 按下时轻微缩小并给一次触感反馈，替代生硬的水波纹。
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool value) {
    if (widget.onTap == null) return;
    if (_down != value) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: widget.onTap != null,
    label: widget.semanticLabel,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    ),
  );
}

/// 白色圆角卡片，带很淡的阴影。
class LLCard extends StatelessWidget {
  const LLCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color = LL.surface,
    this.onTap,
    this.radius = LL.rLg,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: color == LL.surface ? LL.shadow : null,
      ),
      child: child,
    );
    return onTap == null ? card : Pressable(onTap: onTap, child: card);
  }
}

/// 四个底栏页共用的页头：小字说明 + 大标题 + 设置按钮，位置完全一致。
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.onSettings,
  });

  final String eyebrow;
  final String title;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(LL.gutter, 10, LL.gutter - 4, 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(eyebrow, style: LL.overline),
              const SizedBox(height: 4),
              Text(title, style: LL.display),
            ],
          ),
        ),
        IconButton(
          tooltip: '设置',
          onPressed: onSettings,
          icon: const Icon(Icons.tune_rounded, size: 22),
          style: IconButton.styleFrom(
            backgroundColor: LL.surface,
            foregroundColor: LL.ink,
            minimumSize: const Size(44, 44),
          ),
        ),
      ],
    ),
  );
}

/// 区块标题：左侧标题，右侧可选动作。左边缘与卡片边缘对齐。
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(child: Text(title, style: LL.title)),
        // 不用 TextButton：它自带内边距，会让文字右边缘缩进，和卡片对不齐
        if (action != null)
          Pressable(
            onTap: onAction,
            child: SizedBox(
              height: 32,
              child: Row(
                children: [
                  Text(
                    action!,
                    style: const TextStyle(fontSize: 13, color: LL.inkSoft),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: LL.inkFaint,
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// 分类图标徽章。
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    required this.color,
    required this.background,
    this.size = 44,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(size * 0.34),
    ),
    child: Icon(icon, color: color, size: size * 0.5),
  );
}

/// 带动画的环形进度。value 允许超过 1，超出部分不再继续画。
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    required this.color,
    required this.track,
    this.size = 120,
    this.stroke = 12,
    this.child,
  });

  final double value;
  final Color color;
  final Color track;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value.clamp(0, 1).toDouble()),
    duration: const Duration(milliseconds: 700),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(v, color, track, stroke),
        child: Center(child: child),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.value, this.color, this.track, this.stroke);

  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke / 2);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(arcRect, 0, math.pi * 2, false, base);
    if (value <= 0) return;
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, -math.pi / 2, math.pi * 2 * value, false, arc);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// 数字变化时平滑滚动。
class AnimatedNumber extends StatelessWidget {
  const AnimatedNumber({
    super.key,
    required this.value,
    required this.style,
    this.format,
  });

  final num value;
  final TextStyle style;
  final String Function(num value)? format;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value.toDouble()),
    duration: const Duration(milliseconds: 600),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) =>
        Text(format?.call(v) ?? v.round().toString(), style: style),
  );
}

/// 空状态：图标 + 一句说明，可选按钮。
class EmptyHint extends StatelessWidget {
  const EmptyHint({
    super.key,
    required this.icon,
    required this.text,
    this.color = LL.inkFaint,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 22),
    child: Column(
      children: [
        Icon(icon, color: color, size: 30),
        const SizedBox(height: 10),
        Text(text, style: LL.caption, textAlign: TextAlign.center),
      ],
    ),
  );
}

/// 统一的底部弹层外壳：圆角、拖拽条、跟随键盘抬升。
Future<T?> showLLSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: LL.surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(LL.gutter, 0, LL.gutter, 16),
        child: builder(context),
      ),
    ),
  ),
);

/// 带撤销的轻提示。
void showLLToast(BuildContext context, String message, {VoidCallback? onUndo}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: LL.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      duration: const Duration(seconds: 3),
      // 有撤销按钮时默认会一直挂着，这里强制 3 秒后自动消失。
      persist: false,
      action: onUndo == null
          ? null
          : SnackBarAction(
              label: '撤销',
              textColor: LL.accent,
              onPressed: onUndo,
            ),
    ),
  );
}
