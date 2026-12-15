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
}
