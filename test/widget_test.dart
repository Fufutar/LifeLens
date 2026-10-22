import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/main.dart';

void main() {
  testWidgets('main navigation and settings open', (tester) async {
    await tester.pumpWidget(const LifeLensApp());
    expect(find.text('今天想记下什么？'), findsOneWidget);

    await tester.tap(find.byKey(const Key('assistant-entry')));
    await tester.pumpAndSettle();
    expect(find.text('AI 助手'), findsWidgets);

    await tester.tap(find.text('记录'));
    await tester.pumpAndSettle();
    expect(find.text('生活记录'), findsOneWidget);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.text('个人档案'), findsOneWidget);
  });
}
