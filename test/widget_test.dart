import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/main.dart';

void main() {
  testWidgets('main navigation and settings open', (tester) async {
    await tester.pumpWidget(const LifeLensApp());
    expect(find.text('今天还没有饮食记录'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.edit_note_outlined));
    await tester.pumpAndSettle();
    expect(find.text('生活记录'), findsOneWidget);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.text('个人档案'), findsOneWidget);
  });
}
