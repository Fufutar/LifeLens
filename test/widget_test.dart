import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/main.dart';
import 'package:lifelens/ui/tokens.dart';

void main() {
  testWidgets('main navigation and settings open', (tester) async {
    await tester.pumpWidget(const LifeLensApp());
    // 顶部营养方案卡默认可见
    expect(find.text('设置营养方案'), findsOneWidget);
    // 底部 Lens 助手入口需滚动到可见区域后再点击
    final assistantEntry = find.byKey(const Key('assistant-entry'));
    await tester.ensureVisible(assistantEntry);
    await tester.pumpAndSettle();
    expect(assistantEntry, findsOneWidget);

    await tester.tap(assistantEntry);
    await tester.pumpAndSettle();
    expect(find.text('Lens'), findsWidgets);
    expect(find.text('先去设置里配置模型'), findsOneWidget);

    await tester.tap(find.text('记录').last);
    await tester.pumpAndSettle();
    expect(find.text('饮食'), findsOneWidget);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.text('个人档案'), findsOneWidget);
    expect(find.text('助手形象'), findsOneWidget);
    expect(find.text('用量与预警'), findsOneWidget);
  });

  test('relative day labels', () {
    final now = DateTime(2026, 10, 22, 12);
    expect(relativeDay(DateTime(2026, 10, 22, 8), now: now), '今天');
    expect(relativeDay(DateTime(2026, 10, 21, 23), now: now), '昨天');
    expect(relativeDay(DateTime(2026, 10, 19), now: now), '3 天前');
    expect(relativeDay(DateTime(2026, 10, 2), now: now), '10月2日');
  });
}
