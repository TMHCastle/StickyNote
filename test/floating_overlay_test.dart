import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';

import 'package:floating_log_app/pages/floating_overlay.dart';
import 'package:floating_log_app/providers/log_provider.dart';

/// widget 测试里不写盘：`box.put` 是 fire-and-forget 的，
/// 在 FakeAsync 里挂起的写 Future 会让 tearDown 的 `Hive.close()` 一直等下去。
/// 落盘本身由 log_provider_test.dart 覆盖。
class _NoWriteProvider extends LogProvider {
  @override
  void saveLogs() {}

  @override
  Future<void> flush() async {}
}

/// 悬浮窗 UI 流程冒烟：新增 → 列表出现 → 编辑 → 删除。
/// 只走 widget 树，不碰窗口/托盘等平台通道（悬浮窗的 initState 只注册监听）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late LogProvider provider;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sticky_note_widget_test');
    Hive.init(tempDir.path);
    await Hive.openBox('logBox');
    provider = _NoWriteProvider();
  });

  tearDown(() async {
    await Hive.close();
    await Hive.deleteBoxFromDisk('logBox');
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider<LogProvider>.value(
        value: provider,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
          // 关掉研投看板：测试里不读真实文件、不起定时器
          home: const FloatingOverlay(enableBoard: false),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('空态 → 新增日志 → 便签出现', (tester) async {
    await pumpApp(tester);

    // 空状态提示
    expect(find.text('还没有便签'), findsOneWidget);

    // 点空态里的「新增日志」
    await tester.tap(find.text('新增日志').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('添加'), findsOneWidget);

    // 输入内容并保存
    await tester.enterText(find.byType(TextField).first, '第一条测试便签');
    await tester.tap(find.text('添加'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(provider.logs.length, 1);
    expect(provider.logs.first.title, '第一条测试便签');
    expect(find.text('第一条测试便签'), findsOneWidget);
    // 编辑器已关闭
    expect(find.text('添加'), findsNothing);
  });

  testWidgets('空标题不会保存', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('新增日志').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('添加'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(provider.logs, isEmpty);
  });

  testWidgets('点便签打开编辑 → 删除并确认 → 便签消失', (tester) async {
    provider.addLog('要被删掉的便签', createdAt: DateTime(2026, 1, 1, 12));
    await pumpApp(tester);
    expect(find.text('要被删掉的便签'), findsOneWidget);

    // 点正文进入编辑
    await tester.tap(find.text('要被删掉的便签'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);

    // 点删除图标 → 二次确认
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('确定要删除这条日志吗？'), findsOneWidget);

    await tester.tap(find.text('确认'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(provider.logs, isEmpty);
    expect(find.text('要被删掉的便签'), findsNothing);
    expect(find.text('还没有便签'), findsOneWidget);
  });

  testWidgets('Esc 关闭编辑弹层', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('新增日志').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('添加'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('添加'), findsNothing);
  });

  testWidgets('requestNewNote 信号会打开新增编辑框（全局快捷键路径）', (tester) async {
    await pumpApp(tester);
    provider.requestNewNote();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('添加'), findsOneWidget);
  });
}
