import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import 'food_repository.dart';

/// “约 523 kcal”；有未测定项时写“至少 523 kcal”
String kcalText(double kcal, bool partial) =>
    '${partial ? '至少' : ''}${kcal.round()}';

String gText(double? v) {
  if (v == null) return '—';
  if (v < 10) return v.toStringAsFixed(1);
  return v.round().toString();
}

/// 三大营养素一行：蛋白 · 脂肪 · 碳水
class MacroLine extends StatelessWidget {
  const MacroLine({
    super.key,
    required this.protein,
    required this.fat,
    required this.carbs,
    this.size = 12,
    this.color = LL.inkSoft,
  });

  final String protein;
  final String fat;
  final String carbs;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    '蛋白 ${protein}g · 脂肪 ${fat}g · 碳水 ${carbs}g',
    style: TextStyle(fontSize: size, color: color),
  );
}

/// 三大营养素供能比例条：蛋白 4、脂肪 9、碳水 4 kcal/g。
/// 任何一项未知时不画，避免画出错误比例。
class MacroBar extends StatelessWidget {
  const MacroBar({super.key, required this.sum, this.height = 8});

  final NutrientSum sum;
  final double height;

  static const proteinColor = Color(0xFF3D8C9A);
  static const fatColor = Color(0xFFD9A441);
  static const carbsColor = Color(0xFFB8613F);

  @override
  Widget build(BuildContext context) {
    final p = sum.protein * 4, f = sum.fat * 9, c = sum.carbs * 4;
    final total = p + f + c;
    if (total <= 0) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: LL.surfaceMuted,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            Expanded(
              flex: (p / total * 1000).round(),
              child: const ColoredBox(
                color: proteinColor,
                child: SizedBox.expand(),
              ),
            ),
            Expanded(
              flex: (f / total * 1000).round(),
              child: const ColoredBox(
                color: fatColor,
                child: SizedBox.expand(),
              ),
            ),
            Expanded(
              flex: (c / total * 1000).round(),
              child: const ColoredBox(
                color: carbsColor,
                child: SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MacroLegend extends StatelessWidget {
  const MacroLegend({super.key, required this.sum});

  final NutrientSum sum;

  @override
  Widget build(BuildContext context) {
    Widget item(Color c, String label, double g, bool partial) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label ${partial ? '≥' : ''}${gText(g)} g',
          style: const TextStyle(fontSize: 12, color: LL.inkSoft),
        ),
      ],
    );
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      children: [
        item(MacroBar.proteinColor, '蛋白', sum.protein, sum.proteinPartial),
        item(MacroBar.fatColor, '脂肪', sum.fat, sum.fatPartial),
        item(MacroBar.carbsColor, '碳水', sum.carbs, sum.carbsPartial),
      ],
    );
  }
}

/// 搜索结果、常吃列表里的一行食物
class FoodRow extends StatelessWidget {
  const FoodRow({
    super.key,
    required this.food,
    required this.onTap,
    this.trailing,
  });

  final Food food;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final k = food.per100.kcal;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          food.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, color: LL.ink),
                        ),
                      ),
                      if (food.isCustom) ...[
                        const SizedBox(width: 6),
                        const _Tag('自定义'),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    food.isCustom
                        ? (food.servingG == null
                              ? '每 100 g'
                              : '一${food.servingName ?? '份'} ${fmtG(food.servingG!)} g')
                        : (food.category ?? ''),
                    style: const TextStyle(fontSize: 11, color: LL.inkFaint),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              k == null ? '—' : '${k.round()}',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: LL.ink,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const Text(
              ' kcal/100g',
              style: TextStyle(fontSize: 11, color: LL.inkFaint),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: LL.foodSoft,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(text, style: const TextStyle(fontSize: 10, color: LL.food)),
  );
}
