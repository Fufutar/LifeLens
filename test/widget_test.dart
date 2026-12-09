import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/main.dart';
import 'package:lifelens/ui/tokens.dart';

void main() {
  testWidgets('main navigation and settings open', (tester) async {
    await tester.pumpWidget(const LifeLensApp());
    expect(find.byKey(const Key('assistant-entry')), findsOneWidget);

    await tester.tap(find.byKey(const Key('assistant-entry')));
    await tester.pumpAndSettle();
    expect(find.text('先接入模型'), findsOneWidget);

    await tester.tap(find.text('记录').last);
    await tester.pumpAndSettle();
    expect(find.text('饮食'), findsOneWidget);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.text('个人档案'), findsOneWidget);
  });

  test('relative day labels', () {
    final now = DateTime(2026, 10, 22, 12);
    expect(relativeDay(DateTime(2026, 10, 22, 8), now: now), '今天');
    expect(relativeDay(DateTime(2026, 10, 21, 23), now: now), '昨天');
    expect(relativeDay(DateTime(2026, 10, 19), now: now), '3 天前');
    expect(relativeDay(DateTime(2026, 10, 2), now: now), '10月2日');
  });
}
