import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:floating_log_app/services/research_board.dart';

/// 研投看板数据源测试（规则对齐 研投工作台 reminders.py / watch_tasks.py）。
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('board_test');
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Future<void> writeJson(String name, Object data) async {
    await File('${dir.path}${Platform.pathSeparator}$name')
        .writeAsString(jsonEncode(data));
  }

  group('定时提醒', () {
    test('粒度窗口：天=前1天起含当天 / 小时=前6小时 / 分钟=前3小时', () async {
      final now = DateTime(2026, 12, 16, 12, 0);
      await writeJson('reminders.json', {
        'text': [
          '2026-12-16 | 当天的事 | 备注A', // 天粒度 → 窗口内（已到点）
          '2026-12-17 10:00 | 明天十点 |', // 分钟粒度 → 未到期
          '2026-12-17 | 明天的事 |', // 天粒度：前 1 天起 => 12-16 00:00 起 → 已标记
          '2026-12-10 | 过期很久 |', // 超过 1 天 → 隐藏
          '2026-12-15 23:00 | 昨天的事 |', // 过期但在 1 天内 → 保留
          '坏时间 | 坏行 |',
        ].join('\n'),
        'updated_at': '2026-12-16 12:00:00',
      });
      final data = await ResearchBoardLoader.load(now: now, dir: dir.path);
      final titles = data.reminders.map((r) => r.title).toList();

      // 窗口内 → 未到期 → 已过期 → 错误
      expect(titles.contains('过期很久'), isFalse);
      expect(data.reminders.firstWhere((r) => r.title == '当天的事').status,
          'marked');
      expect(data.reminders.firstWhere((r) => r.title == '当天的事').rel, '已到点');
      expect(
          data.reminders.firstWhere((r) => r.title == '明天的事').status, 'marked');
      expect(data.reminders.firstWhere((r) => r.title == '明天十点').status,
          'upcoming');
      expect(data.reminders.firstWhere((r) => r.title == '明天十点').rel,
          '19小时0分');
      expect(
          data.reminders.firstWhere((r) => r.title == '昨天的事').status, 'expired');
      expect(data.reminders.last.title, '坏行');
      expect(data.reminders.last.status, 'error');
      // 标记在前、过期在后
      expect(titles.indexOf('当天的事') < titles.indexOf('明天十点'), isTrue);
      expect(titles.indexOf('明天十点') < titles.indexOf('昨天的事'), isTrue);
    });

    test('MM-DD 写法的跨年滚动：过去超过 60 天视为明年', () async {
      final now = DateTime(2026, 12, 30, 9, 0);
      await writeJson('reminders.json', {
        'text': '01-05 | 跨年事项 |\n12-01 | 已过去 |',
      });
      final data = await ResearchBoardLoader.load(now: now, dir: dir.path);
      expect(data.reminders.any((r) => r.title == '跨年事项'), isTrue);
      expect(data.reminders.firstWhere((r) => r.title == '跨年事项').dt!.year,
          2027);
    });

    test('第 4 段可强制粒度', () async {
      final now = DateTime(2026, 12, 16, 12, 0);
      await writeJson('reminders.json', {
        'text': '2026-12-17 10:00 | 强制按天 | | day',
      });
      final data = await ResearchBoardLoader.load(now: now, dir: dir.path);
      final r = data.reminders.first;
      expect(r.granularity, 'day');
      expect(r.status, 'marked'); // 按天：前 1 天起
    });

    test('自动提醒合并：同一天且手动写了代码 → 丢自动；其它保留', () async {
      final now = DateTime(2026, 12, 16, 12, 0);
      await writeJson('reminders.json', {
        'text': '2026-12-20 | 020602 分红登记 | 手动',
      });
      await writeJson('_reminder_auto.json', {
        'at': '2026-12-16 11:00:00',
        'items': [
          {
            'when': '2026-12-20',
            'title': '020602 分红（估）',
            'note': '估算',
            'granularity': 'day',
            'auto': 'div',
            'code': '020602',
          },
          {
            'when': '2026-12-18',
            'title': '020092 滚动持有到期',
            'note': '1830 份',
            'granularity': 'day',
            'auto': 'unlock',
            'code': '020092',
          },
        ],
      });
      final data = await ResearchBoardLoader.load(now: now, dir: dir.path);
      final titles = data.reminders.map((r) => r.title).toList();
      expect(titles.contains('020602 分红（估）'), isFalse);
      expect(titles.contains('020602 分红登记'), isTrue);
      final auto = data.reminders.firstWhere((r) => r.title.contains('020092'));
      expect(auto.isAuto, isTrue);
    });
  });

  group('观察任务', () {
    test('排序（已触发→异常→运行中→等待中）、值/条件文案、到期天数', () async {
      final now = DateTime(2026, 12, 16, 12, 0);
      await writeJson('watch_tasks.json', {
        'updated_at': '2026-12-16 02:30:05',
        'tasks': [
          {
            'id': 'a', 'title': '运行中的任务', 'kind': 'value', 'op': 'ge',
            'target': 70, 'unit': '分', 'value': 66.5, 'status': 'running',
            'created_at': '2026-11-27 14:03:07',
          },
          {
            'id': 'b', 'title': '到期任务', 'kind': 'manual', 'due': '2027-01-06',
            'status': 'waiting', 'created_at': '2026-12-12 00:46:07',
          },
          {
            'id': 'c', 'title': '命中任务', 'kind': 'value', 'op': 'ge',
            'target': 70, 'unit': '分', 'value': 71.9, 'status': 'hit',
            'note': '价格68 趋势83', 'hit_at': '2026-12-03 22:13:20',
            'created_at': '2026-11-27 14:03:07',
          },
          {
            'id': 'd', 'title': '异常任务', 'kind': 'job', 'status': 'error',
            'error': '任务报告失败', 'created_at': '2026-12-01 00:00:00',
          },
        ],
      });
      final data = await ResearchBoardLoader.load(now: now, dir: dir.path);
      final titles = data.tasks.map((t) => t.title).toList();
      expect(titles, ['命中任务', '异常任务', '运行中的任务', '到期任务']);

      final hit = data.tasks.first;
      expect(hit.marked, isTrue);
      expect(hit.statusLabel, '已触发');
      expect(hit.valueText, '71.9 分');
      expect(hit.condText, '≥ 70 分');
      expect(hit.kindColor.toARGB32(), 0xFFA78BFA);

      final due = data.tasks.last;
      expect(due.valueText, '还剩 21 天');
      expect(due.condText, ' · 到期 2027-01-06');

      final run = data.tasks.firstWhere((t) => t.title == '运行中的任务');
      expect(run.valueText, '66.5 分');
      expect(run.marked, isFalse);
      expect(data.hitCount, 1);
    });

    test('区间/小数条件文案', () async {
      final now = DateTime(2026, 12, 16, 12, 0);
      await writeJson('watch_tasks.json', {
        'tasks': [
          {
            'id': 'x', 'title': '区间任务', 'kind': 'price', 'op': 'between',
            'target': [68, 72], 'unit': '元', 'value': 70.123456, 'status': 'running',
            'created_at': '',
          },
        ],
      });
      final data = await ResearchBoardLoader.load(now: now, dir: dir.path);
      expect(data.tasks.first.condText, '区间 68 ~ 72 元');
      expect(data.tasks.first.valueText, '70.12 元');
    });
  });

  group('容错', () {
    test('目录不存在 → dirMissing', () async {
      final data = await ResearchBoardLoader.load(
          dir: '${dir.path}${Platform.pathSeparator}not-exist');
      expect(data.dirMissing, isTrue);
      expect(data.tasks, isEmpty);
      expect(data.reminders, isEmpty);
    });

    test('坏 JSON 记入 errors，另一数据源仍可用', () async {
      await File('${dir.path}${Platform.pathSeparator}watch_tasks.json')
          .writeAsString('{ not json');
      await writeJson('reminders.json', {'text': '2026-12-16 | 照常显示 |'});
      final data = await ResearchBoardLoader.load(
          now: DateTime(2026, 12, 16, 12, 0), dir: dir.path);
      expect(data.errors, isNotEmpty);
      expect(data.tasks, isEmpty);
      expect(data.reminders.single.title, '照常显示');
    });

    test('摘要计数：命中 + 提醒到点', () async {
      final now = DateTime(2026, 12, 16, 12, 0);
      await writeJson('watch_tasks.json', {
        'tasks': [
          {'id': 'c', 'title': '命中', 'kind': 'value', 'status': 'hit', 'value': 1},
        ],
      });
      await writeJson('reminders.json', {'text': '2026-12-16 | 今天的事 |'});
      final data = await ResearchBoardLoader.load(now: now, dir: dir.path);
      expect(data.hitCount, 1);
      expect(data.markedReminders, 1);
      expect(data.summary, contains('命中'));
    });
  });

  group('写入（文件回落，不打真实 8765）', () {
    // 硬编码一个不可达端口：_postJson 连接被拒 → 直接走文件回落逻辑
    const dead = 'http://127.0.0.1:1';

    test('新建手动任务（带到期日）→ 落盘 waiting，可被 loader 读回', () async {
      await writeJson('watch_tasks.json', {'tasks': [], 'updated_at': ''});
      final res = await ResearchBoardWriter.putTask({
        'id': 't-test-1',
        'title': '新任务A',
        'kind': 'manual',
        'note': '备注',
        'due': '2027-01-06',
        'owner': 'manual',
        'source': '',
        'created_at': '2026-12-16 12:00:00',
      }, dir: dir.path, baseUrl: dead);
      expect(res.ok, isTrue, reason: res.error);

      final data = await ResearchBoardLoader.load(
          now: DateTime(2026, 12, 16, 12, 0), dir: dir.path);
      expect(data.tasks.length, 1);
      final t = data.tasks.single;
      expect(t.title, '新任务A');
      expect(t.kind, 'manual');
      expect(t.status, 'waiting');
      expect(t.valueText, '还剩 21 天');
      expect(t.condText, ' · 到期 2027-01-06');
    });

    test('编辑已有任务：改标题/备注，保留 created_at / hit_at / hits / 命中态 / value', () async {
      await writeJson('watch_tasks.json', {
        'tasks': [
          {
            'id': 'li-cycle-entry', 'title': '锂周期建仓分', 'kind': 'value',
            'op': 'ge', 'target': 70, 'unit': '分', 'value': 71.9,
            'status': 'hit', 'agent_status': 'running', 'hits': 1,
            'hit_at': '2026-12-03 22:13:20', 'created_at': '2026-11-27 14:03:07',
            'note': '旧备注', 'owner': 'agent', 'source': 'cycle_score.lithium',
            'due': '', 'acked': false, 'interval': 3600, 'code': '', 'field': 'price',
          },
          {'id': 'other', 'title': '别的任务', 'kind': 'manual', 'status': 'running'},
        ],
        'updated_at': '',
      });
      final before = await ResearchBoardLoader.load(
          now: DateTime(2026, 12, 16, 12, 0), dir: dir.path);
      final target = before.tasks.firstWhere((t) => t.id == 'li-cycle-entry');
      final payload = target.editPayload(title: '锂周期建仓分（改）', note: '新备注');
      final res = await ResearchBoardWriter.putTask(payload,
          dir: dir.path, baseUrl: dead);
      expect(res.ok, isTrue, reason: res.error);

      final data = await ResearchBoardLoader.load(
          now: DateTime(2026, 12, 16, 12, 0), dir: dir.path);
      expect(data.tasks.length, 2); // 另一个任务保留
      final t = data.tasks.firstWhere((x) => x.id == 'li-cycle-entry');
      expect(t.title, '锂周期建仓分（改）');
      expect(t.note, '新备注');
      expect(t.raw['created_at'], '2026-11-27 14:03:07');
      expect(t.raw['hit_at'], '2026-12-03 22:13:20');
      expect(t.raw['hits'], 1);
      expect(t.status, 'hit');
      expect(t.raw['value'], 71.9);
      expect(t.raw['source'], 'cycle_score.lithium');
    });

    test('重置命中：清除 hit_at/hits，到期任务 acked=true，不再高亮', () async {
      await writeJson('watch_tasks.json', {
        'tasks': [
          {
            'id': 'due-1', 'title': '到期任务', 'kind': 'manual',
            'due': '2026-12-16', 'status': 'hit', 'agent_status': 'running',
            'hits': 1, 'hit_at': '2026-12-16 00:25:10', 'acked': false,
            'created_at': '2026-12-12 00:46:07', 'op': 'le', 'target': null,
          },
        ],
      });
      final res = await ResearchBoardWriter.resetTask('due-1',
          dir: dir.path, baseUrl: dead);
      expect(res.ok, isTrue, reason: res.error);
      final data = await ResearchBoardLoader.load(
          now: DateTime(2026, 12, 16, 12, 0), dir: dir.path);
      final t = data.tasks.single;
      expect(t.status, 'running');
      expect(t.marked, isFalse);
      expect(t.raw['acked'], isTrue);
      expect(t.raw['hit_at'], isNull);
    });

    test('删除任务：不存在时返回失败而不是静默成功', () async {
      await writeJson('watch_tasks.json', {
        'tasks': [
          {'id': 'a', 'title': 'A', 'kind': 'manual', 'status': 'running'},
          {'id': 'b', 'title': 'B', 'kind': 'manual', 'status': 'running'},
        ],
      });
      final ok = await ResearchBoardWriter.removeTask('a',
          dir: dir.path, baseUrl: dead);
      expect(ok.ok, isTrue, reason: ok.error);
      final data = await ResearchBoardLoader.load(
          now: DateTime(2026, 12, 16, 12, 0), dir: dir.path);
      expect(data.tasks.map((t) => t.id).toList(), ['b']);

      final miss = await ResearchBoardWriter.removeTask('nope',
          dir: dir.path, baseUrl: dead);
      expect(miss.ok, isFalse);
      expect(miss.error, isNotNull);
    });

    test('保存提醒原文：CRLF 归一化、updated_at 写入、可读回', () async {
      final text = '2026-12-18 | 新提醒 | 备注\r\n2026-12-19 | 第二条 |';
      final res = await ResearchBoardWriter.saveRemindersText(text,
          dir: dir.path, baseUrl: dead);
      expect(res.ok, isTrue, reason: res.error);
      final raw = await File('${dir.path}${Platform.pathSeparator}reminders.json')
          .readAsString();
      final doc = jsonDecode(raw) as Map<String, dynamic>;
      expect(doc['text'], '2026-12-18 | 新提醒 | 备注\n2026-12-19 | 第二条 |');
      expect((doc['updated_at'] ?? '').toString(), isNotEmpty);

      final data = await ResearchBoardLoader.load(
          now: DateTime(2026, 12, 16, 12, 0), dir: dir.path);
      expect(data.reminders.map((r) => r.title).toList(), ['新提醒', '第二条']);
    });

    test('formatReminderLine：空备注/第 4 段粒度', () {
      expect(
          ResearchBoardWriter.formatReminderLine(
              when: '2026-12-18', title: '标题'),
          '2026-12-18 | 标题');
      expect(
          ResearchBoardWriter.formatReminderLine(
              when: '2026-12-18', title: '标题', note: '备注'),
          '2026-12-18 | 标题 | 备注');
      expect(
          ResearchBoardWriter.formatReminderLine(
              when: '2026-12-18 10:00', title: '标题', note: '', granOverride: 'day'),
          '2026-12-18 10:00 | 标题 |  | day');
    });

    test('手动提醒的行号/原文行可用于精确改写（保留注释行）', () async {
      await writeJson('reminders.json', {
        'text': '# 注释行\n2026-12-18 | 要改的提醒 | 旧备注\n\n2026-12-20 | 别动 |',
      });
      final data = await ResearchBoardLoader.load(
          now: DateTime(2026, 12, 16, 12, 0), dir: dir.path);
      final r = data.reminders.firstWhere((x) => x.title == '要改的提醒');
      expect(r.lineIndex, 1);
      expect(r.rawLine, '2026-12-18 | 要改的提醒 | 旧备注');
      final lines = data.remindersText.split('\n');
      lines[r.lineIndex] = ResearchBoardWriter.formatReminderLine(
          when: '2026-12-19', title: '改好了', note: '新备注');
      final res = await ResearchBoardWriter.saveRemindersText(lines.join('\n'),
          dir: dir.path, baseUrl: dead);
      expect(res.ok, isTrue, reason: res.error);
      final after = await ResearchBoardLoader.load(
          now: DateTime(2026, 12, 16, 12, 0), dir: dir.path);
      expect(after.remindersText.split('\n')[0], '# 注释行'); // 注释保留
      expect(after.reminders.any((x) => x.title == '改好了'), isTrue);
      expect(after.reminders.any((x) => x.title == '别动'), isTrue);
      expect(after.reminders.any((x) => x.title == '要改的提醒'), isFalse);
    });
  });
}

