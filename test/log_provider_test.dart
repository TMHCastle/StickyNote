import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:floating_log_app/providers/log_provider.dart';

/// LogProvider 的行为测试（数据层，不碰窗口/托盘等平台通道）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late LogProvider provider;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sticky_note_test');
    Hive.init(tempDir.path);
    await Hive.openBox('logBox');
    provider = LogProvider();
  });

  tearDown(() async {
    await Hive.close();
    await Hive.deleteBoxFromDisk('logBox');
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('日志增删改', () {
    test('新增后可读回，并落盘', () {
      final entry = provider.addLog('买牛奶');
      expect(provider.logs.length, 1);
      expect(provider.logs.first.title, '买牛奶');
      expect(entry.id, isNotEmpty);

      final stored = Hive.box('logBox').get('logs') as List;
      expect(stored.length, 1);
      expect((stored.first as Map)['title'], '买牛奶');
    });

    test('勾选完成、删除都写回存储', () {
      final entry = provider.addLog('写周报');
      provider.updateLog(entry.copyWith(done: true));
      expect(provider.logs.first.done, isTrue);

      provider.removeLog(entry.id);
      expect(provider.logs, isEmpty);
      expect((Hive.box('logBox').get('logs') as List), isEmpty);
    });

    test('空标题不会被保存为空 id', () {
      // 历史数据里 id 缺失时也要能用（否则列表 key 冲突直接崩）
      Hive.box('logBox').put('logs', [
        {'title': '老数据', 'done': false},
      ]);
      final reloaded = LogProvider();
      expect(reloaded.logs.length, 1);
      expect(reloaded.logs.first.id, isNotEmpty);
    });
  });

  group('颜色', () {
    test('可以设置颜色', () {
      final entry = provider.addLog('红色便签', color: 0xFFFF0000);
      expect(provider.logs.first.color, 0xFFFF0000);
      expect(entry.color, 0xFFFF0000);
    });

    test('copyWith 必须能清空颜色（回归：重置按钮曾经无效）', () {
      final entry = provider.addLog('彩色便签', color: 0xFFFF0000, backgroundColor: 0xFF00FF00);

      // 不传 clear* 时：null 表示"不修改"
      var updated = entry.copyWith(title: '改标题');
      expect(updated.color, 0xFFFF0000);
      expect(updated.backgroundColor, 0xFF00FF00);

      // 传 clear* 时：真的清空
      updated = updated.copyWith(clearColor: true, clearBackgroundColor: true);
      expect(updated.color, isNull);
      expect(updated.backgroundColor, isNull);

      provider.updateLog(updated);
      final stored = (Hive.box('logBox').get('logs') as List).first as Map;
      expect(stored['color'], isNull);
      expect(stored['backgroundColor'], isNull);
    });
  });

  group('标签', () {
    test('默认标签等于列表第一项', () {
      expect(provider.categories, isNotEmpty);
      expect(provider.defaultCategory, provider.categories.first.name);
    });

    test('拒绝空名与重名', () {
      expect(provider.addCategory('工作', 0xFF000000), isFalse); // 已存在
      expect(provider.addCategory('   ', 0xFF000000), isFalse);
      expect(provider.addCategory('学习', 0xFF000000), isTrue);
      expect(provider.updateCategory('学习', '工作', 0xFF000000), isFalse);
      expect(provider.updateCategory('学习', '  ', 0xFF000000), isFalse);
    });

    test('改名会同步已有日志的标签', () {
      final entry = provider.addLog('看书', category: '生活');
      expect(provider.updateCategory('生活', '阅读', 0xFF000000), isTrue);
      expect(provider.logs.firstWhere((l) => l.id == entry.id).category, '阅读');
    });

    test('改掉「默认」之后，新便签落在新的默认标签上', () {
      expect(provider.updateCategory('默认', '随手记', 0xFF000000), isTrue);
      expect(provider.defaultCategory, '随手记');

      final entry = provider.addLog('新便签');
      expect(entry.category, '随手记');
      // 不允许存出一个谁都不认识的标签
      expect(provider.categoryOf(entry.category), isNotNull);
    });

    test('删除标签时日志并回其它标签，且不允许删到零个', () {
      provider.addLog('买菜', category: '生活');
      expect(provider.removeCategory('生活'), isTrue);
      expect(provider.logs.first.category, isNot('生活'));
      expect(provider.categoryOf(provider.logs.first.category), isNotNull);

      // 把剩下的依次删掉，最后一个必须留下（否则新建便签无处可去）
      while (provider.categories.length > 1) {
        expect(provider.removeCategory(provider.categories.last.name), isTrue);
      }
      expect(provider.categories.length, 1);
      expect(provider.removeCategory(provider.categories.first.name), isFalse);
      expect(provider.categories, isNotEmpty);
    });
  });

  group('排序', () {
    test('拖动排序会切到手动顺序，且结果与界面一致', () {
      // Windows 上 DateTime.now() 只有毫秒级精度，同一毫秒建两条会并列，
      // 排序结果取决于插入顺序 —— 这里显式给时间，保证用例稳定。
      final now = DateTime(2026, 1, 1, 12);
      final a = provider.addLog('A', createdAt: now);
      final b = provider.addLog('B', createdAt: now.add(const Duration(seconds: 1)));

      // 默认最新在前 => 界面顺序 [B, A]
      expect(provider.logs.map((e) => e.title).toList(), ['B', 'A']);
      expect(provider.isManualSort, isFalse);

      // 把第 0 项拖到末尾
      provider.reorderLogs(0, 2);
      expect(provider.isManualSort, isTrue);
      expect(provider.logs.map((e) => e.title).toList(), ['A', 'B']);
      expect(provider.logs.map((e) => e.id).toList(), [a.id, b.id]);

      // 切回日期排序
      provider.toggleSortOrder();
      expect(provider.isManualSort, isFalse);
    });
  });

  group('全局快捷键', () {
    test('requestNewNote 会让计数自增并通知监听者（悬浮窗据此打开新增框）', () {
      var notified = 0;
      provider.addListener(() => notified++);

      final before = provider.newNoteSignal;
      provider.requestNewNote();
      provider.requestNewNote();

      expect(provider.newNoteSignal, before + 2);
      expect(notified, 2);
    });
  });
}
