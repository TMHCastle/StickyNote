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
      remindersText: reminderText,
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
      raw: Map<String, dynamic>.from(t),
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
    // 行号用于编辑/删除时精确改写 reminders 原文里的那一行（保留注释与空行）
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final item = _parseReminderLine(lines[i], now, i);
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

  static BoardReminder? _parseReminderLine(
      String line, DateTime now, int lineIndex) {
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
        lineIndex: lineIndex,
        granOverride: gOver,
        rawLine: raw,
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
      lineIndex: lineIndex,
      granOverride: gOver,
      rawLine: raw,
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
      lineIndex: -1,
      granOverride: null,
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
  static String _fmtTs(DateTime d) =>
      '${_fmtDate(d)} ${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';

  /// 供编辑表单校验时间写法用（同 parse_time 规则）
  static ParsedTime? parseTimeForForm(String s, DateTime now) => _parseTime(s, now);

  /// 时间规范化成 "YYYY-MM-DD" 或 "YYYY-MM-DD HH:MM"（保留用户写的粒度；写成
  /// 纯日期时返回纯日期，以便 4 段粒度覆盖仍能生效）
  static String? normalizeWhenText(String s, DateTime now) {
    final p = _parseTime(s, now);
    if (p == null) return null;
    if (p.granularity == _gMinute) {
      return _fmtTs(p.dt).substring(0, 16);
    }
    if (p.granularity == _gHour) {
      return '${_fmtDate(p.dt)} ${_two(p.dt.hour)}';
    }
    return _fmtDate(p.dt);
  }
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
    required this.raw,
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

  /// 工作台原始字段（编辑保存时整包回传，避免丢字段）
  final Map<String, dynamic> raw;

  /// 编辑时可选修改的字段（没传的保持原值）
  Map<String, dynamic> editPayload({
    String? title,
    String? note,
    String? op,
    Object? target,
    String? unit,
    String? due,
  }) {
    final out = Map<String, dynamic>.from(raw);
    if (title != null) out['title'] = title;
    if (note != null) out['note'] = note;
    if (op != null) out['op'] = op;
    if (target != null) out['target'] = target;
    if (unit != null) out['unit'] = unit;
    if (due != null) out['due'] = due;
    return out;
  }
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
    this.lineIndex = -1,
    this.granOverride,
    this.rawLine = '',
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

  /// 手动提醒在 reminders 原文里的行号（自动提醒 = -1，只读）
  final int lineIndex;

  /// 原文第 4 段显式粒度（day/hour/minute）；null = 按时间写法自动推断
  final String? granOverride;

  /// 手动提醒在原文里的原始行（trim 后）；编辑/删除时按它定位，防并发改串行
  final String rawLine;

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
        lineIndex: lineIndex,
        granOverride: granOverride,
        rawLine: rawLine,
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
    this.remindersText = '',
    this.errors = const [],
  });

  final bool dirMissing;
  final DateTime loadedAt;
  final List<BoardTask> tasks;
  final List<BoardReminder> reminders;
  final String tasksUpdatedAt;
  final String remindersUpdatedAt;
  final String autoAt;

  /// reminders.json 的原文（编辑/删除某一行时按行号改写它）
  final String remindersText;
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

// ============================================================================
// 写入：双向编辑（优先走 研投工作台 8765 的写接口；服务没起再按同样规则直接写文件）
// ============================================================================

class BoardWriteResult {
  const BoardWriteResult({required this.ok, this.error, this.viaApi = false});
  final bool ok;
  final String? error;
  final bool viaApi;
}

class ResearchBoardWriter {
  ResearchBoardWriter._();

  static String get _base => 'http://127.0.0.1:8765';

  /// 只有数据目录就是"默认的研投工作台 _userdata"时才走 8765 API（API 只认默认目录）。
  /// 用 STICKYNOTE_BOARD_DIR 指向了别的目录（便携/沙盒）→ 直接改那个目录的文件。
  static bool _useApi(String? dir, String base) {
    if (dir != null) return false;
    String norm(String s) =>
        s.replaceAll('/', '\\').replaceAll(RegExp(r'\\+$'), '').toLowerCase();
    return norm(base) == norm(ResearchBoardLoader.defaultBoardDir);
  }
  static const Duration _timeout = Duration(milliseconds: 1000);

  /// 把一条定时提醒拼成 reminders 文本里的一行
  static String formatReminderLine({
    required String when,
    required String title,
    String note = '',
    String? granOverride,
  }) {
    final w = when.trim();
    final t = title.trim();
    final n = note.trim();
    if (granOverride != null && granOverride.isNotEmpty) {
      return '$w | $t | $n | $granOverride';
    }
    if (n.isEmpty) return '$w | $t';
    return '$w | $t | $n';
  }

  // ── 对 8765 的 JSON POST；连不上/超时返回 null（调用方回落文件写） ──
  // 注意：服务有响应（哪怕是 400 校验错误）时返回 {status, body}，绝不能当"连不上"去改文件。
  static Future<Map<String, dynamic>?> _postJson(
      String path, Map<String, dynamic> body, String base) async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final req = await client
          .postUrl(Uri.parse('$base$path'))
          .timeout(_timeout);
      req.headers.contentType = ContentType.json;
      final bytes = utf8.encode(jsonEncode(body));
      // 关键：工作台 _read_body 只按 Content-Length 读 body；
      // 不设 contentLength 时 Dart 会走 chunked，服务端读到空对象。
      req.contentLength = bytes.length;
      req.add(bytes);
      final resp = await req.close().timeout(_timeout);
      final txt = await resp.transform(utf8.decoder).join().timeout(_timeout);
      dynamic decoded;
      try {
        decoded = jsonDecode(txt);
      } catch (_) {
        decoded = {'ok': false, 'error': '服务返回无法解析（HTTP ${resp.statusCode}）'};
      }
      return {'status': resp.statusCode, 'body': decoded};
    } catch (_) {
      return null; // 网络层失败（服务没起 / 超时）→ 交给文件回落
    } finally {
      client.close(force: true);
    }
  }

  static BoardWriteResult _fromApiResp(Map<String, dynamic> resp,
      {bool expectSaved = true}) {
    final status = resp['status'] as int? ?? 0;
    final body = resp['body'];
    if (status == 200 && body is Map && body['ok'] != false) {
      if (expectSaved && body['saved'] == false) {
        return BoardWriteResult(
            ok: false, error: '${body['error'] ?? '保存失败'}', viaApi: true);
      }
      return const BoardWriteResult(ok: true, viaApi: true);
    }
    final err = (body is Map ? body['error'] : null) ?? 'HTTP $status';
    return BoardWriteResult(ok: false, error: '$err', viaApi: true);
  }

  /// 新增/修改一个观察任务（整包 payload）。dir 仅用于测试/自定义数据目录。
  static Future<BoardWriteResult> putTask(Map<String, dynamic> payload,
      {String? dir, String? baseUrl}) async {
    final base = dir ?? ResearchBoardLoader.resolveDir();
    final resp = _useApi(dir, base)
        ? await _postJson(
            '/api/watch_tasks/put', {'task': payload}, baseUrl ?? _base)
        : null;
    if (resp != null) return _fromApiResp(resp);

    // ── 文件回落 ──
    try {
      final f = File('$base${Platform.pathSeparator}watch_tasks.json');
      Map<String, dynamic> doc = {'tasks': <dynamic>[], 'updated_at': ''};
      if (f.existsSync()) {
        final raw = await f.readAsString();
        if (raw.trim().isNotEmpty) {
          final decoded = jsonDecode(raw.startsWith('\uFEFF') ? raw.substring(1) : raw);
          if (decoded is Map) {
            doc = {'tasks': decoded['tasks'] ?? <dynamic>[], 'updated_at': decoded['updated_at'] ?? ''};
          } else if (decoded is List) {
            doc = {'tasks': decoded, 'updated_at': ''};
          } else {
            return const BoardWriteResult(ok: false, error: 'watch_tasks.json 结构异常，未写入');
          }
        }
      }
      final tasks = (doc['tasks'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      final now = DateTime.now();
      final norm = _normalizeTaskFile(payload, tasks, now);
      final idx = tasks.indexWhere((t) => t['id'] == norm['id']);
      if (idx >= 0) {
        tasks[idx] = norm;
      } else {
        if (tasks.length >= 40) {
          return const BoardWriteResult(ok: false, error: '任务过多（上限 40）');
        }
        tasks.add(norm);
      }
      await _writeTasksFile(f, tasks, now);
      return const BoardWriteResult(ok: true, viaApi: false);
    } catch (e) {
      return BoardWriteResult(ok: false, error: '写入 watch_tasks.json 失败：$e');
    }
  }

  /// 删除观察任务
  static Future<BoardWriteResult> removeTask(String id,
      {String? dir, String? baseUrl}) async {
    final base = dir ?? ResearchBoardLoader.resolveDir();
    final resp = _useApi(dir, base)
        ? await _postJson(
            '/api/watch_tasks/remove', {'id': id}, baseUrl ?? _base)
        : null;
    if (resp != null) return _fromApiResp(resp);
    try {
      final f = File('$base${Platform.pathSeparator}watch_tasks.json');
      if (!f.existsSync()) {
        return const BoardWriteResult(ok: false, error: 'watch_tasks.json 不存在');
      }
      final raw = await f.readAsString();
      final decoded = jsonDecode(raw.startsWith('\uFEFF') ? raw.substring(1) : raw);
      final tasks = <Map<String, dynamic>>[];
      if (decoded is Map && decoded['tasks'] is List) {
        for (final e in decoded['tasks'] as List) {
          if (e is Map) tasks.add(Map<String, dynamic>.from(e));
        }
      } else if (decoded is List) {
        for (final e in decoded) {
          if (e is Map) tasks.add(Map<String, dynamic>.from(e));
        }
      } else {
        return const BoardWriteResult(ok: false, error: 'watch_tasks.json 结构异常，未写入');
      }
      final before = tasks.length;
      tasks.removeWhere((t) => t['id'] == id);
      if (tasks.length == before) {
        return BoardWriteResult(ok: false, error: '没有这个任务：$id');
      }
      await _writeTasksFile(f, tasks, DateTime.now());
      return const BoardWriteResult(ok: true, viaApi: false);
    } catch (e) {
      return BoardWriteResult(ok: false, error: '写入 watch_tasks.json 失败：$e');
    }
  }

  /// 重置命中（相当于工作台 update(id, reset=True)）：status→running、hit_at→null、
  /// acked→true（到期类）。不重新判定（否则条件仍成立会立刻再亮）。
  static Future<BoardWriteResult> resetTask(String id,
      {String? dir, String? baseUrl}) async {
    final base = dir ?? ResearchBoardLoader.resolveDir();
    final resp = _useApi(dir, base)
        ? await _postJson('/api/watch_tasks/update', {'id': id, 'reset': true},
            baseUrl ?? _base)
        : null;
    if (resp != null) return _fromApiResp(resp);
    // 文件回落
    return _resetTaskFile(id, base);
  }

  static Future<BoardWriteResult> _resetTaskFile(String id, String base) async {
    try {
      final f = File('$base${Platform.pathSeparator}watch_tasks.json');
      if (!f.existsSync()) {
        return const BoardWriteResult(ok: false, error: 'watch_tasks.json 不存在');
      }
      final raw = await f.readAsString();
      final decoded = jsonDecode(raw.startsWith('\uFEFF') ? raw.substring(1) : raw);
      final tasks = <Map<String, dynamic>>[];
      if (decoded is Map && decoded['tasks'] is List) {
        for (final e in decoded['tasks'] as List) {
          if (e is Map) tasks.add(Map<String, dynamic>.from(e));
        }
      } else if (decoded is List) {
        for (final e in decoded) {
          if (e is Map) tasks.add(Map<String, dynamic>.from(e));
        }
      } else {
        return const BoardWriteResult(ok: false, error: 'watch_tasks.json 结构异常，未写入');
      }
      Map<String, dynamic>? hit;
      for (final t in tasks) {
        if (t['id'] == id) {
          hit = t;
          break;
        }
      }
      if (hit == null) {
        return BoardWriteResult(ok: false, error: '没有这个任务：$id');
      }
      hit['status'] = 'running';
      hit['hit_at'] = null;
      hit['hits'] = 0;
      hit['error'] = null;
      hit['agent_status'] = 'running';
      final due = (hit['due'] ?? '').toString().trim();
      if (due.isNotEmpty) hit['acked'] = true;
      await _writeTasksFile(f, tasks, DateTime.now());
      return const BoardWriteResult(ok: true, viaApi: false);
    } catch (e) {
      return BoardWriteResult(ok: false, error: '写入 watch_tasks.json 失败：$e');
    }
  }

  /// 保存整段定时提醒文本（原文）。
  static Future<BoardWriteResult> saveRemindersText(String text,
      {String? dir, String? baseUrl}) async {
    final normalized =
        text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final base = dir ?? ResearchBoardLoader.resolveDir();
    final resp = _useApi(dir, base)
        ? await _postJson(
            '/api/reminders/save', {'text': normalized}, baseUrl ?? _base)
        : null;
    if (resp != null) return _fromApiResp(resp);
    try {
      final dirObj = Directory(base);
      if (!dirObj.existsSync()) dirObj.createSync(recursive: true);
      final f = File('$base${Platform.pathSeparator}reminders.json');
      final obj = {
        'text': normalized,
        'updated_at': ResearchBoardLoader._fmtTs(DateTime.now()),
      };
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(obj), flush: true);
      await tmp.rename(f.path);
      return const BoardWriteResult(ok: true, viaApi: false);
    } catch (e) {
      return BoardWriteResult(ok: false, error: '写入 reminders.json 失败：$e');
    }
  }

  static Future<void> _writeTasksFile(File f, List<Map<String, dynamic>> tasks,
      DateTime now) async {
    final obj = {
      'tasks': tasks,
      'updated_at': ResearchBoardLoader._fmtTs(now),
    };
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(obj), flush: true);
    await tmp.rename(f.path);
  }

  /// 文件回落的"规范化"：照着工作台 normalize/upsert/evaluate 的关键规则来，
  /// 保证写出的任务 研投工作台 读回来认。
  static Map<String, dynamic> _normalizeTaskFile(
      Map<String, dynamic> task, List<Map<String, dynamic>> existing, DateTime now) {
    final title = (task['title'] ?? '').toString().trim();
    if (title.isEmpty) throw const FormatException('缺少 title');
    final kindRaw = (task['kind'] ?? 'value').toString().trim().toLowerCase();
    final kind = const {'price', 'value', 'job', 'manual'}.contains(kindRaw)
        ? kindRaw
        : (throw FormatException('kind 只支持 price / value / job / manual'))
        ;
    String code = '';
    if (kind == 'price') {
      code = (task['code'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
      if (code.length != 6) throw const FormatException('kind=price 需要 6 位 code');
    }
    final opRaw = (task['op'] ?? '').toString().trim().toLowerCase();
    const opAlias = {
      'le': 'le', 'lte': 'le', '<=': 'le', '<': 'le', 'lt': 'le',
      'ge': 'ge', 'gte': 'ge', '>=': 'ge', '>': 'ge', 'gt': 'ge',
      'between': 'between', 'range': 'between', 'in': 'between',
      'outside': 'outside', 'out': 'outside',
    };
    var op = opAlias[opRaw] ?? opRaw;
    if (op.isEmpty) op = task['target'] is List ? 'between' : 'le';
    if (!const {'le', 'ge', 'between', 'outside'}.contains(op)) {
      throw FormatException('op 不支持：$opRaw');
    }
    dynamic target = task['target'];
    if (target is Map) {
      final lo = ResearchBoardLoader._num(target['lo']);
      final hi = ResearchBoardLoader._num(target['hi']);
      if (lo == null || hi == null) throw const FormatException('target 区间需要 lo / hi 两个数字');
      target = [lo, hi];
    } else if (op == 'between' || op == 'outside') {
      if (target is List && target.length >= 2) {
        final lo = ResearchBoardLoader._num(target[0]);
        final hi = ResearchBoardLoader._num(target[1]);
        if (lo == null || hi == null) throw const FormatException('target 区间需要两个数字');
        target = [lo, hi];
      } else {
        throw const FormatException('条件需要区间 [lo, hi]');
      }
    } else if (target != null && target != '') {
      final t = ResearchBoardLoader._num(target);
      if (t == null) throw const FormatException('target 需要数字');
      target = t;
    } else {
      target = null;
    }

    final dueRaw = (task['due'] ?? '').toString().trim();
    String dueOut = '';
    if (dueRaw.isNotEmpty) {
      final dd = ResearchBoardLoader._dueDate(dueRaw);
      if (dd == null) {
        throw const FormatException('due 只支持 YYYY-MM-DD 或 YYYY-MM-DD HH:MM');
      }
      dueOut = ResearchBoardLoader._fmtDate(dd);
    }

    var id = (task['id'] ?? '').toString().trim();
    if (id.isEmpty) {
      id = 't-${now.microsecondsSinceEpoch.toRadixString(36)}';
    }
    final old = existing.where((t) => t['id'] == id).cast<Map<String, dynamic>?>().firstOrNull;

    final out = Map<String, dynamic>.from(task);
    final value = ResearchBoardLoader._num(task['value']);
    final progress = () {
      final p = ResearchBoardLoader._num(task['progress']);
      return p?.clamp(0.0, 100.0).toDouble();
    }();

    out.addAll({
      'id': id,
      'title': title,
      'kind': kind,
      'code': code,
      'field': const {'price', 'pct'}.contains((task['field'] ?? '').toString().toLowerCase())
          ? (task['field'] ?? 'price').toString().toLowerCase()
          : 'price',
      'op': op,
      'target': target,
      'unit': (task['unit'] ?? '').toString().trim(),
      'value': value,
      'progress': progress,
      'status': (task['status'] ?? 'running').toString().toLowerCase(),
      'agent_status': (task['agent_status'] ?? 'running').toString().toLowerCase(),
      'hits': ((ResearchBoardLoader._num(task['hits']) ?? 0)).toInt(),
      'hit_at': task['hit_at'],
      'checked_at': task['checked_at'],
      'created_at': (task['created_at'] ?? '').toString().isNotEmpty
          ? task['created_at']
          : ResearchBoardLoader._fmtTs(now),
      'note': (task['note'] ?? '').toString().trim(),
      'owner': ((task['owner'] ?? '').toString().trim().isEmpty)
          ? 'agent'
          : (task['owner'] ?? 'agent').toString().trim(),
      'source': (task['source'] ?? '').toString().trim(),
      'due': dueOut,
      'acked': task['acked'] == true,
      'interval': () {
        final iv = ResearchBoardLoader._num(task['interval']);
        return iv == null ? 60 : iv.round().clamp(10, 86400);
      }(),
      'error': (task['error'] == null || task['error'] == '') ? null : task['error'].toString(),
    });

    if (old != null) {
      // 与工作台 upsert 一致：保留创建时间 / 命中记录 / 命中态；acked 没传就沿用旧值
      out['created_at'] = old['created_at'] ?? out['created_at'];
      out['hits'] = (ResearchBoardLoader._num(old['hits']) ?? 0).toInt();
      out['hit_at'] = old['hit_at'];
      out['status'] = old['status'] ?? out['status'];
      if (!task.containsKey('acked')) out['acked'] = old['acked'] == true;
      if (task['reset'] == true) {
        out['status'] = 'running';
        out['hit_at'] = null;
        out['error'] = null;
        out['acked'] = true;
      }
    }
    if (!const {'running', 'hit', 'error', 'paused', 'waiting'}.contains(out['status'])) {
      out['status'] = 'running';
    }
    if (!const {'running', 'done', 'failed'}.contains(out['agent_status'])) {
      out['agent_status'] = 'running';
    }
    out.remove('reset');
    _evaluateTaskFile(out, now);
    return out;
  }

  /// 简化版 evaluate（对齐 watch_tasks.evaluate；price 类没行情时不做判定）
  static void _evaluateTaskFile(Map<String, dynamic> t, DateTime now) {
    final checked = ResearchBoardLoader._fmtTs(now);
    t['checked_at'] = checked;
    final st = (t['agent_status'] ?? 'running').toString().toLowerCase();
    if (st == 'failed') {
      t['status'] = 'error';
      t['error'] = (t['error'] == null || t['error'] == '')
          ? '任务报告失败'
          : (t['error'] ?? '').toString();
      return;
    }
    if (st == 'done') {
      t['status'] = 'hit';
      t['error'] = null;
      if (t['hit_at'] == null || t['hit_at'] == '') {
        t['hit_at'] = checked;
        t['hits'] = ((ResearchBoardLoader._num(t['hits']) ?? 0) + 1).toInt();
      }
      return;
    }
    if (t['status'] == 'paused') return;

    final dueRaw = (t['due'] ?? '').toString().trim();
    final dd = dueRaw.isEmpty ? null : ResearchBoardLoader._dueDate(dueRaw);
    if (dd != null) {
      final today = DateTime(now.year, now.month, now.day);
      if (today.isBefore(dd)) {
        t['status'] = 'waiting';
        t['error'] = null;
        t['value'] = null;
        return;
      }
      if (t['acked'] == true) {
        if (t['status'] != 'hit') t['status'] = 'running';
        t['error'] = null;
        return;
      }
      if (t['status'] != 'hit') {
        t['hit_at'] = checked;
        t['hits'] = ((ResearchBoardLoader._num(t['hits']) ?? 0) + 1).toInt();
      }
      t['status'] = 'hit';
      t['error'] = null;
      return;
    }

    final kind = (t['kind'] ?? 'value').toString();
    if (kind == 'price') return; // 没行情，不判
    if (kind == 'manual') return;
    double? val;
    if (kind == 'value' || kind == 'job') {
      val = ResearchBoardLoader._num(t['value']);
      if (val == null && kind == 'job') {
        val = ResearchBoardLoader._num(t['progress']);
      }
      if (val == null) {
        if (kind == 'job' && t['target'] == null) {
          t['error'] = null;
          return;
        }
        if (t['status'] != 'hit') t['error'] = '等待数值';
        return;
      }
    } else {
      return;
    }
    t['value'] = val;
    if (kind == 'job' && t['target'] == null) {
      t['error'] = null;
      return;
    }
    final op = (t['op'] ?? 'le').toString();
    final target = t['target'];
    double? lo;
    double? hi;
    if (op == 'between' || op == 'outside') {
      if (target is List && target.length >= 2) {
        lo = ResearchBoardLoader._num(target[0]);
        hi = ResearchBoardLoader._num(target[1]);
      } else if (target is Map) {
        lo = ResearchBoardLoader._num(target['lo']);
        hi = ResearchBoardLoader._num(target['hi']);
      }
      if (lo == null || hi == null) {
        t['error'] = '条件不完整';
        return;
      }
    } else {
      final tt = ResearchBoardLoader._num(target);
      if (tt == null) {
        t['error'] = '条件不完整';
        return;
      }
      lo = tt;
    }
    final double v = val;
    final double b1 = lo;
    final double b2 = hi ?? b1;
    final bool met;
    if (op == 'between') {
      met = v >= b1 && v <= b2;
    } else if (op == 'outside') {
      met = v < b1 || v > b2;
    } else if (op == 'ge') {
      met = v >= b1;
    } else {
      met = v <= b1;
    }
    t['error'] = null;
    if (met) {
      if (t['status'] != 'hit') {
        t['hit_at'] = checked;
        t['hits'] = ((ResearchBoardLoader._num(t['hits']) ?? 0) + 1).toInt();
      }
      t['status'] = 'hit';
    } else if (t['status'] == 'hit') {
      // 命中粘性
    } else {
      t['status'] = 'running';
    }
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final it = iterator;
    if (it.moveNext()) return it.current;
    return null;
  }
}
