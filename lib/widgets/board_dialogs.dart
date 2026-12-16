import 'package:flutter/material.dart';

import '../services/research_board.dart';
import '../utils/app_strings.dart';

/// 观察任务编辑/新建对话框的返回值。
class TaskEditResult {
  const TaskEditResult.save(this.payload) : action = 'save';
  const TaskEditResult.delete() : action = 'delete', payload = null;
  const TaskEditResult.reset() : action = 'reset', payload = null;

  final String action; // save | delete | reset
  final Map<String, dynamic>? payload;
}

/// 定时提醒编辑/新建对话框的返回值。
class ReminderEditResult {
  const ReminderEditResult.save({
    required this.when,
    required this.title,
    required this.note,
    required this.granOverride,
  })  : action = 'save',
        deleted = false;
  const ReminderEditResult.delete()
      : action = 'delete',
        deleted = true,
        when = '',
        title = '',
        note = '',
        granOverride = null;

  final String action; // save | delete
  final bool deleted;
  final String when;
  final String title;
  final String note;
  final String? granOverride; // day/hour/minute 或 null(自动)
}

// ===========================================================================
// 观察任务
// ===========================================================================

Future<TaskEditResult?> showTaskEditDialog(
  BuildContext context, {
  BoardTask? task,
  String? prefillTitle,
}) {
  return showDialog<TaskEditResult>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _TaskEditDialog(task: task, prefillTitle: prefillTitle),
  );
}

class _TaskEditDialog extends StatefulWidget {
  const _TaskEditDialog({this.task, this.prefillTitle});

  final BoardTask? task;
  final String? prefillTitle;

  @override
  State<_TaskEditDialog> createState() => _TaskEditDialogState();
}

class _TaskEditDialogState extends State<_TaskEditDialog> {
  late final TextEditingController _title = TextEditingController(
      text: widget.task?.title ?? widget.prefillTitle ?? '');
  late final TextEditingController _note =
      TextEditingController(text: widget.task?.note ?? '');
  late final TextEditingController _due =
      TextEditingController(text: _rawDue(widget.task));
  late final TextEditingController _target =
      TextEditingController(text: _rawTargetText(widget.task));
  late final TextEditingController _unit =
      TextEditingController(text: _rawStr(widget.task, 'unit'));
  final TextEditingController _value = TextEditingController();

  late String _kind = widget.task?.kind ?? 'manual';
  late String _op = _initialOp(widget.task);
  String? _error;

  bool get _isNew => widget.task == null;

  static String _rawStr(BoardTask? t, String key) =>
      t == null ? '' : ((t.raw[key] ?? '').toString());

  static String _rawDue(BoardTask? t) =>
      t == null ? '' : (t.raw['due'] ?? '').toString().trim();

  static String _rawTargetText(BoardTask? t) {
    if (t == null) return '';
    final tgt = t.raw['target'];
    if (tgt is List && tgt.isNotEmpty) {
      return tgt.map(_numText).join(',');
    }
    if (tgt is Map) {
      return '${_numText(tgt['lo'])},${_numText(tgt['hi'])}';
    }
    if (tgt == null) return '';
    return _numText(tgt);
  }

  static String _numText(Object? v) {
    if (v == null) return '';
    final d = v is num ? v.toDouble() : double.tryParse(v.toString());
    if (d == null) return v.toString();
    if ((d - d.roundToDouble()).abs() < 1e-9) return d.round().toString();
    return d.toString();
  }

  static String _initialOp(BoardTask? t) {
    final raw = (t?.raw['op'] ?? 'ge').toString().toLowerCase();
    return const {'le', 'ge', 'between', 'outside'}.contains(raw) ? raw : 'ge';
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _due.dispose();
    _target.dispose();
    _unit.dispose();
    _value.dispose();
    super.dispose();
  }

  bool get _hasCondition => _kind == 'value' || _kind == 'price' || _kind == 'job';

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = AppStrings.get(context, 'fieldTitle'));
      return;
    }
    final dueRaw = _due.text.trim();
    String dueNorm = '';
    if (dueRaw.isNotEmpty) {
      final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:\s+\d{1,2}(?::\d{2})?)?$')
          .firstMatch(dueRaw);
      if (m == null) {
        setState(() => _error = AppStrings.get(context, 'fieldDue'));
        return;
      }
      dueNorm =
          '${m.group(1)}-${m.group(2)!.padLeft(2, '0')}-${m.group(3)!.padLeft(2, '0')}';
    }

    dynamic targetVal;
    String unit = '';
    if (_hasCondition) {
      final tRaw = _target.text.trim();
      if (_op == 'between' || _op == 'outside') {
        final parts = tRaw.split(RegExp(r'[,~，]')).map((e) => e.trim()).toList();
        final lo = parts.isNotEmpty ? double.tryParse(parts[0]) : null;
        final hi = parts.length > 1 ? double.tryParse(parts[1]) : null;
        if (lo == null || hi == null) {
          setState(() => _error = AppStrings.get(context, 'targetPairHint'));
          return;
        }
        targetVal = [lo, hi];
      } else if (tRaw.isNotEmpty) {
        final t = double.tryParse(tRaw);
        if (t == null) {
          setState(() => _error = AppStrings.get(context, 'fieldTarget'));
          return;
        }
        targetVal = t;
      } else {
        targetVal = null;
      }
      unit = _unit.text.trim();
    }

    if (!_isNew) {
      final task = widget.task!;
      final payload = task.editPayload(
        title: title,
        note: _note.text.trim(),
        due: dueNorm,
        op: _hasCondition ? _op : null,
        target: _hasCondition ? targetVal : null,
        unit: _hasCondition ? unit : null,
      );
      // editPayload 对 null target 是"不改"语义；需要清空时直接覆写。
      if (_hasCondition && targetVal == null) payload['target'] = null;
      Navigator.pop(context, TaskEditResult.save(payload));
      return;
    }

    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final payload = <String, dynamic>{
      'id': 't-${now.microsecondsSinceEpoch.toRadixString(36)}',
      'title': title,
      'kind': _kind,
      'note': _note.text.trim(),
      'due': dueNorm,
      'owner': 'manual',
      'source': '',
      'interval': 3600,
      'created_at': '${now.year}-${two(now.month)}-${two(now.day)} '
          '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
    };
    if (_kind == 'value') {
      payload['op'] = _op;
      payload['target'] = targetVal;
      payload['unit'] = unit;
      payload['value'] = double.tryParse(_value.text.trim());
    } else {
      payload['op'] = 'le';
      payload['target'] = null;
      payload['unit'] = '';
    }
    Navigator.pop(context, TaskEditResult.save(payload));
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    return AlertDialog(
      backgroundColor: const Color(0xFF1B1D21),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      title: Text(
        AppStrings.get(context, _isNew ? 'newTask' : 'editTask'),
        style: const TextStyle(
            color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
      ),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(context, 'fieldTitle'),
              TextField(
                controller: _title,
                autofocus: true,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: _inputDeco(),
              ),
              const SizedBox(height: 10),
              if (_isNew) ...[
                _label(context, 'fieldKind'),
                DropdownButtonFormField<String>(
                  value: _kind,
                  isExpanded: true,
                  dropdownColor: Colors.grey[900],
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: _inputDeco(),
                  items: [
                    DropdownMenuItem(
                        value: 'manual',
                        child: Text(AppStrings.get(context, 'kindManual'),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 13))),
                    DropdownMenuItem(
                        value: 'value',
                        child: Text(AppStrings.get(context, 'kindValue'),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 13))),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _kind = v);
                  },
                ),
                const SizedBox(height: 10),
              ] else if (task != null) ...[
                Text(
                  '${task.kindLabel} · ${task.statusLabel} · ${task.valueText}',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45), fontSize: 11),
                ),
                const SizedBox(height: 8),
              ],
              if (_hasCondition) ...[
                _label(context, 'fieldCondition'),
                Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: DropdownButtonFormField<String>(
                        value: _op,
                        isExpanded: true,
                        dropdownColor: Colors.grey[900],
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                        decoration: _inputDeco(),
                        items: [
                          DropdownMenuItem(
                              value: 'ge',
                              child: Text(AppStrings.get(context, 'opGe'),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12))),
                          DropdownMenuItem(
                              value: 'le',
                              child: Text(AppStrings.get(context, 'opLe'),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12))),
                          DropdownMenuItem(
                              value: 'between',
                              child: Text(AppStrings.get(context, 'opBetween'),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12))),
                          DropdownMenuItem(
                              value: 'outside',
                              child: Text(AppStrings.get(context, 'opOutside'),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12))),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _op = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 5,
                      child: TextField(
                        controller: _target,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: _inputDeco(
                            hint: (_op == 'between' || _op == 'outside')
                                ? '68,72'
                                : '70'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: TextField(
                        controller: _unit,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: _inputDeco(
                            hint: AppStrings.get(context, 'fieldUnit')),
                      ),
                    ),
                  ],
                ),
                if (_isNew && _kind == 'value') ...[
                  const SizedBox(height: 10),
                  _label(context, 'fieldValue'),
                  TextField(
                    controller: _value,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: _inputDeco(hint: 'value'),
                  ),
                ],
                const SizedBox(height: 10),
              ],
              _label(context, 'fieldDue'),
              TextField(
                controller: _due,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: _inputDeco(hint: '2027-01-06'),
              ),
              const SizedBox(height: 10),
              _label(context, 'fieldNote'),
              TextField(
                controller: _note,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                maxLines: 3,
                minLines: 1,
                decoration: _inputDeco(),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!,
                      style:
                          const TextStyle(color: Colors.redAccent, fontSize: 11)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (!_isNew)
          TextButton(
            onPressed: () async {
              final nav = Navigator.of(context);
              final ok = await confirmDialog(
                  context, 'confirmDeleteTitle', 'confirmDeleteMsg');
              if (ok && mounted) {
                nav.pop(const TaskEditResult.delete());
              }
            },
            child: Text(AppStrings.get(context, 'delete'),
                style: const TextStyle(color: Colors.redAccent)),
          ),
        if (!_isNew && (task?.marked ?? false))
          TextButton(
            onPressed: () async {
              final nav = Navigator.of(context);
              final ok = await confirmDialog(
                  context, 'resetHit', 'resetHitConfirm');
              if (ok && mounted) {
                nav.pop(const TaskEditResult.reset());
              }
            },
            child: Text(AppStrings.get(context, 'resetHit'),
                style: const TextStyle(color: Colors.orangeAccent)),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppStrings.get(context, 'cancel'),
              style: const TextStyle(color: Colors.white60)),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(AppStrings.get(context, 'save')),
        ),
      ],
    );
  }

  Widget _label(BuildContext context, String key) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(AppStrings.get(context, key),
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6), fontSize: 11)),
      );
}

// ===========================================================================
// 定时提醒
// ===========================================================================

Future<ReminderEditResult?> showReminderEditDialog(
  BuildContext context, {
  BoardReminder? reminder,
  String? prefillTitle,
}) {
  return showDialog<ReminderEditResult>(
    context: context,
    barrierDismissible: true,
    builder: (_) =>
        _ReminderEditDialog(reminder: reminder, prefillTitle: prefillTitle),
  );
}

class _ReminderEditDialog extends StatefulWidget {
  const _ReminderEditDialog({this.reminder, this.prefillTitle});

  final BoardReminder? reminder;
  final String? prefillTitle;

  @override
  State<_ReminderEditDialog> createState() => _ReminderEditDialogState();
}

class _ReminderEditDialogState extends State<_ReminderEditDialog> {
  late final TextEditingController _when =
      TextEditingController(text: widget.reminder?.when ?? '');
  late final TextEditingController _title = TextEditingController(
      text: widget.reminder?.title ?? widget.prefillTitle ?? '');
  late final TextEditingController _note =
      TextEditingController(text: widget.reminder?.note ?? '');
  String? _gran;
  String? _error;

  bool get _isNew => widget.reminder == null;

  @override
  void initState() {
    super.initState();
    final g = widget.reminder?.granOverride;
    _gran = (g == 'day' || g == 'hour' || g == 'minute') ? g : null;
  }

  @override
  void dispose() {
    _when.dispose();
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final whenRaw = _when.text.trim();
    final parsed = ResearchBoardLoader.parseTimeForForm(whenRaw, DateTime.now());
    if (parsed == null) {
      setState(() => _error = AppStrings.get(context, 'fieldWhen'));
      return;
    }
    final normalized = ResearchBoardLoader.normalizeWhenText(
        whenRaw, DateTime.now());
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = AppStrings.get(context, 'fieldTitle'));
      return;
    }
    // 粒度覆盖与推断一致时不写第 4 段（保持原文干净）
    final override = (_gran != null && _gran != parsed.granularity) ? _gran : null;
    Navigator.pop(
      context,
      ReminderEditResult.save(
        when: normalized ?? whenRaw,
        title: title,
        note: _note.text.trim(),
        granOverride: override,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1B1D21),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      title: Text(
        AppStrings.get(context, _isNew ? 'newReminder' : 'editReminder'),
        style: const TextStyle(
            color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
      ),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(context, 'fieldWhen'),
              TextField(
                controller: _when,
                autofocus: true,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: _inputDeco(hint: '2026-12-18 10:00'),
              ),
              const SizedBox(height: 10),
              _label(context, 'fieldTitle'),
              TextField(
                controller: _title,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: _inputDeco(),
              ),
              const SizedBox(height: 10),
              _label(context, 'fieldGranularity'),
              DropdownButtonFormField<String?>(
                value: _gran,
                isExpanded: true,
                dropdownColor: Colors.grey[900],
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: _inputDeco(),
                items: [
                  DropdownMenuItem<String?>(
                      value: null,
                      child: Text(AppStrings.get(context, 'granAuto'),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13))),
                  DropdownMenuItem<String?>(
                      value: 'day',
                      child: Text('day',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13))),
                  DropdownMenuItem<String?>(
                      value: 'hour',
                      child: Text('hour',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13))),
                  DropdownMenuItem<String?>(
                      value: 'minute',
                      child: Text('minute',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13))),
                ],
                onChanged: (v) => setState(() => _gran = v),
              ),
              const SizedBox(height: 10),
              _label(context, 'fieldNote'),
              TextField(
                controller: _note,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                maxLines: 3,
                minLines: 1,
                decoration: _inputDeco(),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!,
                      style:
                          const TextStyle(color: Colors.redAccent, fontSize: 11)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (!_isNew)
          TextButton(
            onPressed: () async {
              final nav = Navigator.of(context);
              final ok = await confirmDialog(
                  context, 'confirmDeleteTitle', 'confirmDeleteMsg');
              if (ok && mounted) {
                nav.pop(const ReminderEditResult.delete());
              }
            },
            child: Text(AppStrings.get(context, 'delete'),
                style: const TextStyle(color: Colors.redAccent)),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppStrings.get(context, 'cancel'),
              style: const TextStyle(color: Colors.white60)),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(AppStrings.get(context, 'save')),
        ),
      ],
    );
  }

  Widget _label(BuildContext context, String key) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(AppStrings.get(context, key),
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6), fontSize: 11)),
      );
}

// ===========================================================================

Future<bool> confirmDialog(
    BuildContext context, String titleKey, String messageKey) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF1B1D21),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      title: Text(AppStrings.get(context, titleKey),
          style: const TextStyle(
              color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
      content: Text(AppStrings.get(context, messageKey),
          style: const TextStyle(color: Colors.white70, fontSize: 13)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(AppStrings.get(context, 'cancel'),
              style: const TextStyle(color: Colors.white60)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(AppStrings.get(context, 'confirm'),
              style: const TextStyle(color: Colors.redAccent)),
        ),
      ],
    ),
  );
  return ok == true;
}

InputDecoration _inputDeco({String? hint}) => InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
          color: Colors.white.withValues(alpha: 0.3), fontSize: 12),
      isDense: true,
      filled: true,
      fillColor: Colors.black.withValues(alpha: 0.25),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.35))),
    );
