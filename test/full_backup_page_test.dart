import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noodles/features/profile/presentation/profile_page.dart';

void main() {
  testWidgets('profile opens the full backup and restore page', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: ProfilePage())),
      ),
    );

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('备份与恢复'));
    await tester.pumpAndSettle();

    expect(find.text('备份到 SD 卡文件夹'), findsOneWidget);
    expect(find.text('从备份文件夹恢复'), findsOneWidget);
    expect(find.textContaining('饭否用餐计划和到期提醒设置不纳入备份'), findsOneWidget);
  });
}
