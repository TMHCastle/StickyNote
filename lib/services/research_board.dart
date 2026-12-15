import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

/// 研投工作台「🔭 观察任务」+「⏰ 定时提醒」的只读数据源。
///
/// 读取 `研投工作台\_userdata\` 下的文件（不依赖 8765 daemon 在跑）：
///   - `watch_tasks.json`     观察任务（Agent 投放的任务 + 状态）
///   - `reminders.json`       定时提醒（一行一条：时间 | 标题 | 备注）
///   - `_reminder_auto.json`  自动提醒（分红/解禁/披露等）
///
/// 解析规则与工作台保持一致（reminders.py / watch_tasks.py）：
///   - 粒度决定标记窗口：天=前 1 天起含当天；小时=前 6 小时 +59 分宽限；
///     分钟=前 3 小时 +30 分宽限
///   - 过期超过 1 天隐藏；最多显示 8 条；排序：窗口内 → 未到期 → 已过期 → 错误
///   - 观察任务排序：已触发 → 异常 → 运行中 → 等待中 → 暂停
class ResearchBoardLoader {
  ResearchBoardLoader._();

  static const String defaultBoardDir = r'D:\量化\apps\研投工作台\_userdata';

  /// 可用环境变量 `STICKYNOTE_BOARD_DIR` 覆盖数据目录
  static String resolveDir() {
    final env = Platform.environment['STICKYNOTE_BOARD_DIR']?.trim();
    if (env != null && env.isNotEmpty) return env;
    return defaultBoardDir;
  }

  static Future<BoardData> load({DateTime? now, String? dir}) async {
    final n = now ?? DateTime.now();
    final base = dir ?? resolveDir();
    final dirObj = Directory(base);
    if (!dirObj.existsSync()) {
      return BoardData(
        dirMissing: true,
        loadedAt: n,
        tasks: const [],
        reminders: const [],
        tasksUpdatedAt: '',
        remindersUpdatedAt: '',
        autoAt: '',
      );
    }

    final errors = <String>[];
    final sep = Platform.pathSeparator;

    // ── 观察任务 ──
    var tasks = <BoardTask>[];
    var tasksUpdatedAt = '';
    final tf = File('$base${sep}watch_tasks.json');
    if (tf.existsSync()) {
      try {
        final doc = _decodeJson(await tf.readAsString());
        final List raw;
        if (doc is Map) {
          raw = (doc['tasks'] is List) ? doc['tasks'] as List : const [];
          tasksUpdatedAt = (doc['updated_at'] ?? '').toString();
        } else if (doc is List) {
          raw = doc;
        } else {
          throw const FormatException('watch_tasks.json 结构异常');
        }
        tasks = raw
            .whereType<Map>()
            .map((m) => _taskFromMap(Map<String, dynamic>.from(m), n))
            .toList();
        tasks.sort(_compareTask);
      } catch (e) {
        errors.add('watch_tasks.json 解析失败：$e');
      }
    }

    // ── 定时提醒（手动 + 自动）──
    var reminders = <BoardReminder>[];
    var remindersUpdatedAt = '';
    var autoAt = '';
    final rf = File('$base${sep}reminders.json');
    var reminderText = '';
    if (rf.existsSync()) {
      try {
        final doc = _decodeJson(await rf.readAsString());
        if (doc is Map) {
          reminderText = (doc['text'] ?? '').toString();
          remindersUpdatedAt = (doc['updated_at'] ?? '').toString();
        } else if (doc is String) {
          reminderText = doc;
        }
      } catch (e) {
        errors.add('reminders.json 解析失败：$e');
      }
    }

    var autoItems = <Map<String, dynamic>>[];
    final af = File('$base${sep}_reminder_auto.json');
    if (af.existsSync()) {
      try {
        final doc = _decodeJson(await af.readAsString());
        if (doc is Map) {
          autoAt = (doc['at'] ?? '').toString();
          final items = doc['items'];
          if (items is List) {
            autoItems = items
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList();
          }
        }
      } catch (e) {
        errors.add('_reminder_auto.json 解析失败：$e');
      }
    }

    try {
      reminders = _parseReminders(reminderText, autoItems, n);
    } catch (e) {
      errors.add('定时提醒解析失败：$e');
    }

    return BoardData(
      dirMissing: false,
      loadedAt: n,
      tasks: tasks,
      reminders: reminders,
      tasksUpdatedAt: tasksUpdatedAt,
      remindersUpdatedAt: remindersUpdatedAt,
      autoAt: autoAt,
      errors: errors,
    );
  }

  static dynamic _decodeJson(String text) {
    var t = text;
    if (t.isNotEmpty && t.codeUnitAt(0) == 0xFEFF) t = t.substring(1);
    if (t.trim().isEmpty) return null;
    return jsonDecode(t);
  }

  // ==========================================================================
  // 观察任务
  // ==========================================================================

  static const Map<String, String> _kindLabel = {
    'price': '价位',
    'value': '数值',
    'job': '后台',
    'manual': '手动',
  };
  static const Map<String, int> _kindColor = {
    'price': 0xFF60A5FA,
    'value': 0xFFA78BFA,
    'job': 0xFF4ADE80,
    'manual': 0xFF888888,
  };
  static const Map<String, String> _statusLabel = {
    'running': '运行中',
    'hit': '已触发',
    'error': '异常',
    'paused': '暂停',
    'waiting': '等待中',
  };
  static const Map<String, int> _statusSort = {
    'hit': 0,
    'error': 1,
    'running': 2,
    'waiting': 3,
    'paused': 4,
  };

  static BoardTask _taskFromMap(Map<String, dynamic> t, DateTime now) {
    final kind = (t['kind'] ?? '').toString();
    final status = (t['status'] ?? '').toString();
    final op = (t['op'] ?? 'le').toString();
    final unit = (t['unit'] ?? '').toString();
    final value = _num(t['value']);

    var valueText = _valueText(value, unit);
    var condText = _condText(op, t['target'], unit);

    final due = _dueDate((t['due'] ?? '').toString());
    if (due != null) {
      final today = DateTime(now.year, now.month, now.day);
      final left = due.difference(today).inDays;
      valueText = left > 0 ? '还剩 $left 天' : '已到期待办';
      condText = ' · 到期 ${_fmtDate(due)}';
    }

    return BoardTask(
      id: (t['id'] ?? '').toString(),
      title: (t['title'] ?? '').toString(),
      kind: kind,
      kindLabel: _kindLabel[kind] ?? (kind.isEmpty ? '?' : kind),
      kindColor: Color(_kindColor[kind] ?? 0xFF888888),
      status: status,
      statusLabel: _statusLabel[status] ?? (status.isEmpty ? '?' : status),
      marked: status == 'hit',
      valueText: valueText,
      condText: condText,
      note: (t['note'] ?? '').toString(),
      error: (t['error'] ?? '').toString(),
      hitAt: (t['hit_at'] ?? '').toString(),
      createdAt: (t['created_at'] ?? '').toString(),
    );
  }

  static int _compareTask(BoardTask a, BoardTask b) {
    final sa = _statusSort[a.status] ?? 9;
    final sb = _statusSort[b.status] ?? 9;
    if (sa != sb) return sa.compareTo(sb);
    final h = a.hitAt.compareTo(b.hitAt);
    if (h != 0) return h;
    return a.createdAt.compareTo(b.createdAt);
  }

  static String _valueText(double? v, String unit) {
    if (v == null) return '--';
    final isInt = (v - v.roundToDouble()).abs() < 1e-9;
    final s = isInt ? v.round().toString() : _g(v, prec: 4);
    return unit.isEmpty ? s : '$s $unit';
  }

  static String _condText(String op, Object? target, String unit) {
    final suffix = unit.isEmpty ? '' : ' $unit';
    if (op == 'between' || op == 'outside') {
      double? lo;
      double? hi;
      if (target is List && target.length >= 2) {
        lo = _num(target[0]);
        hi = _num(target[1]);
      } else if (target is Map) {
        lo = _num(target['lo']);
        hi = _num(target['hi']);
      }
      if (lo == null || hi == null) return '';
      final body = '${_g(lo)} ~ ${_g(hi)}';
      return (op == 'between' ? '区间 ' : '超出 ') + body + suffix;
    }
    final t = _num(target);
    if (t == null) return '';
    final opLabel = op == 'ge' ? '≥' : '≤';
    return '$opLabel ${_g(t)}$suffix';
  }

  // ==========================================================================
  // 定时提醒
  // ==========================================================================

  static const String _gDay = 'day';
  static const String _gHour = 'hour';
  static const String _gMinute = 'minute';

  static const Map<String, String> _granLabel = {
    _gDay: '天',
    _gHour: '小时',
    _gMinute: '分钟',
  };
  static const Map<String, int> _granColor = {
    _gDay: 0xFF60A5FA,
    _gHour: 0xFFA78BFA,
    _gMinute: 0xFFF0C040,
  };

  static final RegExp _reFull =
      RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2})(?::(\d{2}))?)?$');
  static final RegExp _reMd =
      RegExp(r'^(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2})(?::(\d{2}))?)?$');
  static final RegExp _reGran =
      RegExp(r'^(day|hour|minute|天|小时|分钟)$');

  static List<BoardReminder> _parseReminders(
      String text, List<Map<String, dynamic>> autoItems, DateTime now) {
    final manual = <BoardReminder>[];
    for (final line in const LineSplitter().convert(text)) {
      final item = _parseReminderLine(line, now);
      if (item != null) manual.add(item);
    }

    final auto = <BoardReminder>[];
    for (final a in autoItems) {
      final item = _autoToReminder(a, now);
      if (item != null) auto.add(item);
    }

    // 手动优先：同一天且手动标题里写了该代码（或标题相同）→ 丢掉自动项
    final merged = <BoardReminder>[...manual];
    for (final it in auto) {
      var dup = false;
      for (final m in merged) {
        if (m.dateKey != it.dateKey) continue;
        final code = it.code;
        if (code.isNotEmpty && m.title.contains(code)) {
          dup = true;
          break;
        }
        if (m.title == it.title) {
          dup = true;
          break;
        }
      }
      if (!dup) merged.add(it);
    }

    final decorated = merged.map((r) => _decorateReminder(r, now)).toList();
    final keep = <BoardReminder>[];
    for (final r in decorated) {
      final dt = r.dt;
      if (r.status == 'expired' && dt != null) {
        if (now.difference(dt) > const Duration(days: 1)) continue;
      }
      keep.add(r);
    }

    final marked = keep.where((r) => r.status == 'marked').toList()
      ..sort((a, b) => _ts(a).compareTo(_ts(b)));
    final upcoming = keep.where((r) => r.status == 'upcoming').toList()
      ..sort((a, b) => _ts(a).compareTo(_ts(b)));
    final expired = keep.where((r) => r.status == 'expired').toList()
      ..sort((a, b) => _ts(b).compareTo(_ts(a)));
    final errors = keep.where((r) => r.status == 'error').toList();

    final ordered = [...marked, ...upcoming, ...expired, ...errors];
    return ordered.take(8).toList();
  }

  static int _ts(BoardReminder r) => r.dt?.millisecondsSinceEpoch ?? 0;

  static BoardReminder? _parseReminderLine(String line, DateTime now) {
    final raw = line.trim();
    if (raw.isEmpty || raw.startsWith('#')) return null;
    final parts = raw.split('|').map((p) => p.trim()).toList();
    final when = parts.isNotEmpty ? parts[0] : '';
    final title = parts.length > 1 ? parts[1] : '';
    final note = parts.length > 2 ? parts[2] : '';
    final gOver = parts.length > 3 ? _normGran(parts[3]) : null;

    final parsed = _parseTime(when, now);
    if (parsed == null) {
      return BoardReminder(
        title: title.isEmpty ? raw : title,
        note: note,
        when: when,
        dateKey: '',
        granularity: '',
        granLabel: '?',
        color: const Color(0xFFF87171),
        dt: null,
        status: 'error',
        rel: '',
        marked: false,
        error: '时间无法解析：$when',
        isAuto: false,
        autoKind: '',
        code: '',
      );
    }

    final g = gOver ?? parsed.granularity;
    return BoardReminder(
      title: title.isEmpty ? when : title,
      note: note,
      when: when,
      dateKey: _fmtDate(parsed.dt),
      granularity: g,
      granLabel: _granLabel[g] ?? g,
      color: Color(_granColor[g] ?? 0xFF60A5FA),
      dt: parsed.dt,
      status: 'upcoming',
      rel: '',
      marked: false,
      error: '',
      isAuto: false,
      autoKind: '',
      code: '',
    );
  }

  static BoardReminder? _autoToReminder(Map<String, dynamic> a, DateTime now) {
    final whenRaw = (a['when'] ?? a['dt'] ?? '').toString();
    final parsed = _parseTime(whenRaw, now);
    if (parsed == null) return null;
    final g = _normGran((a['granularity'] ?? '').toString()) ?? parsed.granularity;
    return BoardReminder(
      title: (a['title'] ?? '').toString(),
      note: (a['note'] ?? '').toString(),
      when: whenRaw,
      dateKey: _fmtDate(parsed.dt),
      granularity: g,
      granLabel: _granLabel[g] ?? g,
      color: Color(_granColor[g] ?? 0xFF60A5FA),
      dt: parsed.dt,
      status: 'upcoming',
      rel: '',
      marked: false,
      error: '',
      isAuto: true,
      autoKind: (a['auto'] ?? '').toString(),
      code: (a['code'] ?? '').toString(),
    );
  }

  static BoardReminder _decorateReminder(BoardReminder r, DateTime now) {
    final dt = r.dt;
    if (dt == null || r.status == 'error') {
      return r.copyWith(status: 'error', marked: false, rel: '');
    }
    final g = r.granularity.isEmpty ? _gDay : r.granularity;

    final lead = switch (g) {
      _gHour => const Duration(hours: 6),
      _gMinute => const Duration(hours: 3),
      _ => const Duration(days: 1),
    };
    final start = dt.subtract(lead);
    final DateTime end;
    if (g == _gDay) {
      end = DateTime(dt.year, dt.month, dt.day, 23, 59, 59);
    } else if (g == _gHour) {
      end = dt.add(const Duration(minutes: 59, seconds: 59));
    } else {
      end = dt.add(const Duration(minutes: 30));
    }

    String status;
    String rel;
    if (now.isBefore(start)) {
      status = 'upcoming';
      rel = _human(start.difference(now));
    } else if (!now.isAfter(end)) {
      status = 'marked';
      rel = !now.isBefore(dt) ? '已到点' : _human(dt.difference(now));
    } else {
      status = 'expired';
      rel = '已过 ${_human(now.difference(dt))}';
    }
    return r.copyWith(status: status, rel: rel, marked: status == 'marked');
  }

  static String? _normGran(String s) {
    final v = s.trim().toLowerCase();
    if (v.isEmpty) return null;
    if (!_reGran.hasMatch(v)) return null;
    const alias = {'天': _gDay, '小时': _gHour, '分钟': _gMinute};
    return alias[v] ?? v;
  }

  /// `YYYY-MM-DD[ HH[:MM]]` 或 `MM-DD[ HH[:MM]]`（只有月日时：过去 60 天以上视为明年）
  static ParsedTime? _parseTime(String s, DateTime now) {
    final t = s.trim();
    if (t.isEmpty) return null;
    String y;
    String mo;
    String d;
    String? hh;
    String? mi;
    final m1 = _reFull.firstMatch(t);
    if (m1 != null) {
      y = m1.group(1)!;
      mo = m1.group(2)!;
      d = m1.group(3)!;
      hh = m1.group(4);
      mi = m1.group(5);
    } else {
      final m2 = _reMd.firstMatch(t);
      if (m2 == null) return null;
      mo = m2.group(1)!;
      d = m2.group(2)!;
      hh = m2.group(3);
      mi = m2.group(4);
      int year;
      try {
        final guess = DateTime(now.year, int.parse(mo), int.parse(d));
        year = guess.difference(now).inDays >= -60 ? now.year : now.year + 1;
      } catch (_) {
        return null;
      }
      y = year.toString();
    }
    try {
      final dt = DateTime(int.parse(y), int.parse(mo), int.parse(d),
          hh == null ? 0 : int.parse(hh), mi == null ? 0 : int.parse(mi));
      final gran = mi != null
          ? _gMinute
          : (hh != null ? _gHour : _gDay);
      return ParsedTime(dt, gran);
    } catch (_) {
      return null;
    }
  }

  static String _human(Duration td) {
    var sec = td.inSeconds;
    if (sec < 0) sec = 0;
    final d = sec ~/ 86400;
    sec -= d * 86400;
    final h = sec ~/ 3600;
    sec -= h * 3600;
    final m = sec ~/ 60;
    if (d > 0) return '$d天$h小时';
    if (h > 0) return '$h小时$m分';
    return '$m分';
  }

  // ==========================================================================
  // 通用小工具
  // ==========================================================================

  static double? _num(Object? x) {
    if (x == null || x is bool) return null;
    if (x is num) {
      final v = x.toDouble();
      if (v.isNaN || v.isInfinite) return null;
      return v;
    }
    if (x is String) {
      final v = double.tryParse(x.trim());
      if (v == null || v.isNaN || v.isInfinite) return null;
      return v;
    }
    return null;
  }

  /// 近似 Python `%g` / `%.4g`
  static String _g(double v, {int prec = 6}) {
    if ((v - v.roundToDouble()).abs() < 1e-9) return v.round().toString();
    var s = v.toStringAsPrecision(prec);
    if (s.contains('e') || s.contains('E')) return s;
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  static final RegExp _reDue =
      RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T]\d{1,2}(?::\d{2})?(?::\d{2})?)?$');

  static DateTime? _dueDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    final m = _reDue.firstMatch(s);
    if (m == null) return null;
    try {
      return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!),
          int.parse(m.group(3)!));
    } catch (_) {
      return null;
    }
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _fmtDate(DateTime d) =>
      '${d.year}-${_two(d.month)}-${_two(d.day)}';
}

class ParsedTime {
  ParsedTime(this.dt, this.granularity);
  final DateTime dt;
  final String granularity;
}

class BoardTask {
  const BoardTask({
    required this.id,
    required this.title,
    required this.kind,
    required this.kindLabel,
    required this.kindColor,
    required this.status,
    required this.statusLabel,
    required this.marked,
    required this.valueText,
    required this.condText,
    required this.note,
    required this.error,
    required this.hitAt,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String kind;
  final String kindLabel;
  final Color kindColor;
  final String status;
  final String statusLabel;
  final bool marked;
  final String valueText;
  final String condText;
  final String note;
  final String error;
  final String hitAt;
  final String createdAt;
}

class BoardReminder {
  const BoardReminder({
    required this.title,
    required this.note,
    required this.when,
    required this.dateKey,
    required this.granularity,
    required this.granLabel,
    required this.color,
    required this.dt,
    required this.status,
    required this.rel,
    required this.marked,
    required this.error,
    required this.isAuto,
    required this.autoKind,
    required this.code,
  });

  final String title;
  final String note;
  final String when;
  final String dateKey;
  final String granularity;
  final String granLabel;
  final Color color;
  final DateTime? dt;
  final String status;
  final String rel;
  final bool marked;
  final String error;
  final bool isAuto;
  final String autoKind;
  final String code;

  BoardReminder copyWith({String? status, String? rel, bool? marked}) =>
      BoardReminder(
        title: title,
        note: note,
        when: when,
        dateKey: dateKey,
        granularity: granularity,
        granLabel: granLabel,
        color: color,
        dt: dt,
        status: status ?? this.status,
        rel: rel ?? this.rel,
        marked: marked ?? this.marked,
        error: error,
        isAuto: isAuto,
        autoKind: autoKind,
        code: code,
      );

  /// 列表里显示的短日期：天粒度 MM-DD；小时/分钟粒度 MM-DD HH:mm
  String get dateLabel {
    final d = dt;
    if (d == null) return '';
    final md = '${_two(d.month)}-${_two(d.day)}';
    if (granularity == 'day') return md;
    return '$md ${_two(d.hour)}:${_two(d.minute)}';
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}

class BoardData {
  const BoardData({
    required this.dirMissing,
    required this.loadedAt,
    required this.tasks,
    required this.reminders,
    required this.tasksUpdatedAt,
    required this.remindersUpdatedAt,
    required this.autoAt,
    this.errors = const [],
  });

  final bool dirMissing;
  final DateTime loadedAt;
  final List<BoardTask> tasks;
  final List<BoardReminder> reminders;
  final String tasksUpdatedAt;
  final String remindersUpdatedAt;
  final String autoAt;
  final List<String> errors;

  int get hitCount => tasks.where((t) => t.marked).length;
  int get markedReminders => reminders.where((r) => r.marked).length;

  /// 标题栏的一句话摘要
  String get summary {
    if (dirMissing) return '';
    final parts = <String>[];
    if (hitCount > 0) parts.add('$hitCount 命中');
    if (markedReminders > 0) parts.add('$markedReminders 提醒到点');
    if (parts.isEmpty) {
      if (tasks.isEmpty && reminders.isEmpty) return '暂无内容';
      return '无到期 / 命中';
    }
    return parts.join(' · ');
  }
}
