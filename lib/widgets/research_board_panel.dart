import 'package:flutter/material.dart';

import '../services/research_board.dart';
import '../utils/app_strings.dart';
import 'hover_builder.dart';

/// 从看板拖到便签区的载荷（观察任务 / 定时提醒 → 复制为便签）。
class BoardDragPayload {
  const BoardDragPayload({
    required this.kind,
    required this.title,
    required this.note,
  });

  final String kind; // task | reminder
  final String title;
  final String note;
}

/// 悬浮窗顶部的「📡 研投看板」：观察任务 + 定时提醒，双向可编辑。
///
/// - 点行：编辑（任务/手动提醒）；自动提醒只读
/// - 节标题「＋」：新建任务 / 新建提醒
/// - 行可拖到便签区 → 复制为个人便签
/// - 便签把手可拖到「观察任务 / 定时提醒」节 → 复制为任务 / 提醒
class ResearchBoardPanel extends StatelessWidget {
  const ResearchBoardPanel({
    super.key,
    required this.data,
    required this.loading,
    required this.saving,
    required this.collapsed,
    required this.onToggleCollapsed,
    required this.onRefresh,
    required this.onAddTask,
    required this.onAddReminder,
    required this.onEditTask,
    required this.onEditReminder,
    required this.onNoteDroppedOnTasks,
    required this.onNoteDroppedOnReminders,
    this.maxBodyHeight = 220,
  });

  final BoardData? data;
  final bool loading;
  final bool saving;
  final bool collapsed;
  final VoidCallback onToggleCollapsed;
  final VoidCallback onRefresh;
  final VoidCallback onAddTask;
  final VoidCallback onAddReminder;
  final void Function(BoardTask task) onEditTask;
  final void Function(BoardReminder reminder) onEditReminder;
  final void Function(String noteTitle) onNoteDroppedOnTasks;
  final void Function(String noteTitle) onNoteDroppedOnReminders;
  final double maxBodyHeight;

  static const Color _card = Color(0xE615171B);
  static const Color _amber = Color(0xFFFBBF24);
  static const Color _red = Color(0xFFF87171);
  static const Color _dropGreen = Color(0xFF4ADE80);

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHeader(context, d),
          if (!collapsed) _buildBody(context, d),
        ],
      ),
    );
  }

  String _summaryText(BuildContext context, BoardData? d) {
    if (d == null) return '';
    if (d.dirMissing) return '';
    final hit = AppStrings.get(context, 'boardHitUnit');
    final due = AppStrings.get(context, 'boardRemindUnit');
    final parts = <String>[];
    if (d.hitCount > 0) parts.add('${d.hitCount} $hit');
    if (d.markedReminders > 0) parts.add('${d.markedReminders} $due');
    if (parts.isEmpty) {
      if (d.tasks.isEmpty && d.reminders.isEmpty) {
        return AppStrings.get(context, 'boardEmpty');
      }
      return AppStrings.get(context, 'boardNoneDue');
    }
    return parts.join(' · ');
  }

  Widget _buildHeader(BuildContext context, BoardData? d) {
    final summary = _summaryText(context, d);
    final alert = d != null &&
        !d.dirMissing &&
        (d.hitCount > 0 || d.markedReminders > 0);
    final timeText = d == null
        ? ''
        : '更新 ${d.loadedAt.hour.toString().padLeft(2, '0')}:${d.loadedAt.minute.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      child: Row(
        children: [
          const Icon(Icons.radar, size: 15, color: Color(0xFF93C5FD)),
          const SizedBox(width: 6),
          Text(
            AppStrings.get(context, 'boardTitle'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Tooltip(
              message: d == null
                  ? ''
                  : [
                      if (summary.isNotEmpty) summary,
                      if (timeText.isNotEmpty) timeText,
                      if (d.tasksUpdatedAt.isNotEmpty) '任务更新 ${d.tasksUpdatedAt}',
                      if (d.remindersUpdatedAt.isNotEmpty)
                        '提醒更新 ${d.remindersUpdatedAt}',
                      if (d.autoAt.isNotEmpty) '自动提醒 ${d.autoAt}',
                      '点击行可编辑 · 拖到便签区可复制为便签',
                    ].join('\n'),
              waitDuration: const Duration(milliseconds: 600),
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: alert ? _amber : Colors.white.withValues(alpha: 0.42),
                  fontSize: 11,
                  fontWeight: alert ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ),
          if (loading || saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(
                    strokeWidth: 1.6, color: Color(0xFF93C5FD)),
              ),
            ),
          HoverBuilder(
            onTap: onRefresh,
            tooltip: AppStrings.get(context, 'boardRefresh'),
            builder: (ctx, hovered) => Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.refresh,
                  size: 14,
                  color: Colors.white.withValues(alpha: hovered ? 0.85 : 0.38)),
            ),
          ),
          HoverBuilder(
            onTap: onToggleCollapsed,
            tooltip: AppStrings.get(
                context, collapsed ? 'boardExpand' : 'boardCollapse'),
            builder: (ctx, hovered) => Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                collapsed ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up,
                size: 18,
                color: Colors.white.withValues(alpha: hovered ? 0.85 : 0.55),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, BoardData? d) {
    if (d == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(
          children: [
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                  strokeWidth: 1.6, color: Color(0xFF93C5FD)),
            ),
            const SizedBox(width: 8),
            Text(
              AppStrings.get(context, 'boardLoading'),
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.5), fontSize: 11),
            ),
          ],
        ),
      );
    }
    if (d.dirMissing) {
      return Tooltip(
        message: ResearchBoardLoader.resolveDir(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(
            children: [
              Icon(Icons.folder_off_outlined,
                  size: 13, color: Colors.white.withValues(alpha: 0.4)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  AppStrings.get(context, 'boardDirMissing'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45),
                      fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final rows = <Widget>[];
    for (final e in d.errors) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            const Icon(Icons.error_outline, size: 12, color: _red),
            const SizedBox(width: 5),
            Expanded(
              child: Text(e,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _red, fontSize: 10.5)),
            ),
          ],
        ),
      ));
    }

    // ── 观察任务（可编辑 + 可接收便签拖入）──
    rows.add(_dropZone(
      context,
      hint: AppStrings.get(context, 'dropToTask'),
      onAccept: onNoteDroppedOnTasks,
      children: [
        _sectionLabel(context, AppStrings.get(context, 'boardWatch'),
            d.tasks.length,
            onAdd: onAddTask),
        if (d.tasks.isEmpty)
          _emptyRow(context)
        else
          ...d.tasks.map((t) => _TaskRow(task: t, onTap: onEditTask)),
      ],
    ));

    // ── 定时提醒（手动可编辑；自动只读；可接收便签拖入）──
    rows.add(_dropZone(
      context,
      hint: AppStrings.get(context, 'dropToReminder'),
      onAccept: onNoteDroppedOnReminders,
      children: [
        _sectionLabel(context, AppStrings.get(context, 'boardReminders'),
            d.reminders.length,
            onAdd: onAddReminder),
        if (d.reminders.isEmpty)
          _emptyRow(context)
        else
          ...d.reminders.map((r) => _ReminderRow(
              reminder: r, onTap: r.isAuto ? null : onEditReminder)),
      ],
    ));

    if (d.tasks.isEmpty &&
        d.reminders.isEmpty &&
        d.errors.isEmpty) {
      // 两个节都空时 _emptyRow 已经提示，这里不再重复
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxBodyHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
  }

  Widget _emptyRow(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4, left: 2),
        child: Text(
          AppStrings.get(context, 'boardEmpty'),
          style:
              TextStyle(color: Colors.white.withValues(alpha: 0.32), fontSize: 10.5),
        ),
      );

  /// 接受"便签标题"拖入的落点（整节高亮 + 顶部提示）
  Widget _dropZone(
    BuildContext context, {
    required String hint,
    required void Function(String noteTitle) onAccept,
    required List<Widget> children,
  }) {
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => details.data.trim().isNotEmpty,
      onAcceptWithDetails: (details) => onAccept(details.data),
      builder: (context, candidate, rejected) {
        final hovering = candidate.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: hovering
                ? _dropGreen.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: hovering
                  ? _dropGreen.withValues(alpha: 0.75)
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hovering)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4, left: 2),
                  child: Text(
                    hint,
                    style: const TextStyle(
                        color: _dropGreen,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ...children,
            ],
          ),
        );
      },
    );
  }

  Widget _sectionLabel(BuildContext context, String text, int count,
      {VoidCallback? onAdd}) {
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      child: Row(
        children: [
          Text(
            '$text($count)',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.42),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
          const Spacer(),
          if (onAdd != null)
            HoverBuilder(
              onTap: onAdd,
              tooltip: AppStrings.get(context, 'add'),
              builder: (ctx, hovered) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Icon(Icons.add,
                    size: 15,
                    color: Colors.white
                        .withValues(alpha: hovered ? 0.9 : 0.45)),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 拖拽反馈小卡片（拖出时跟着鼠标）
// ---------------------------------------------------------------------------

Widget _dragFeedback(BuildContext context, String title, Color color) {
  return Material(
    color: Colors.transparent,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xF215171B),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.6)),
        boxShadow: const [
          BoxShadow(color: Colors.black45, blurRadius: 8, offset: Offset(0, 3))
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.drag_indicator, size: 13, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// 观察任务行
// ---------------------------------------------------------------------------

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task, required this.onTap});

  final BoardTask task;
  final void Function(BoardTask) onTap;

  static const Color _amber = Color(0xFFFBBF24);
  static const Color _amberBg = Color(0xFFF59E0B);
  static const Color _red = Color(0xFFF87171);

  @override
  Widget build(BuildContext context) {
    final t = task;
    final hit = t.marked;
    final isError = t.status == 'error';

    final right = t.condText.startsWith(' · ')
        ? '${t.valueText}${t.condText}'
        : (t.condText.isEmpty ? t.valueText : '${t.valueText}  ${t.condText}');

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: hit ? 0.97 : 0.88),
                  fontSize: 12,
                  fontWeight: hit ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              right,
              style: TextStyle(
                color: hit
                    ? _amber
                    : Colors.white.withValues(alpha: isError ? 0.5 : 0.62),
                fontSize: 11,
                fontWeight: hit ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
        if (hit && t.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              t.note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.55),
                fontSize: 10.5,
              ),
            ),
          ),
        if (isError && t.error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              t.error,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _red, fontSize: 10.5),
            ),
          ),
      ],
    );

    final row = Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: hit ? null : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: hit ? Border.all(color: _amber.withValues(alpha: 0.4)) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: hit ? 28 : 16,
            margin: const EdgeInsets.only(right: 8, top: 1),
            decoration: BoxDecoration(
              color: isError ? _red : t.kindColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(child: titleBlock),
          if (hit) ...[
            const SizedBox(width: 6),
            Container(
              margin: const EdgeInsets.only(top: 1),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(
                color: _amberBg.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: _amber.withValues(alpha: 0.55)),
              ),
              child: Text(
                t.statusLabel,
                style: const TextStyle(
                  color: _amber,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    Widget buildDecorated() =>
        hit ? _FlowingHighlight(color: _amber, child: row) : row;

    return Tooltip(
      message: [
        '${t.kindLabel} · ${t.statusLabel}',
        if (t.condText.isNotEmpty && !t.condText.startsWith(' · '))
          '条件 ${t.condText}',
        if (t.note.isNotEmpty) t.note,
        if (t.hitAt.isNotEmpty && hit) '触发于 ${t.hitAt}',
        '点击编辑 · 拖到便签区可复制为便签',
      ].join('\n'),
      waitDuration: const Duration(milliseconds: 500),
      child: Draggable<BoardDragPayload>(
        data: BoardDragPayload(kind: 'task', title: t.title, note: t.note),
        feedback: _dragFeedback(context, t.title, t.kindColor),
        childWhenDragging: Opacity(opacity: 0.3, child: buildDecorated()),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(t),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: buildDecorated(),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 定时提醒行
// ---------------------------------------------------------------------------

class _ReminderRow extends StatelessWidget {
  const _ReminderRow({required this.reminder, required this.onTap});

  final BoardReminder reminder;

  /// 手动提醒=编辑；自动提醒=null（只读）
  final void Function(BoardReminder)? onTap;

  @override
  Widget build(BuildContext context) {
    final r = reminder;
    final expired = r.status == 'expired';
    final error = r.status == 'error';

    final row = Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: r.marked ? null : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: r.marked
            ? Border.all(color: r.color.withValues(alpha: 0.55))
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 14,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: r.color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          if (r.dateLabel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(
                r.dateLabel,
                style: TextStyle(
                  color: r.color.withValues(alpha: expired ? 0.5 : 0.95),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: Text(
              r.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(
                    alpha: expired ? 0.45 : (r.marked ? 0.97 : 0.86)),
                fontSize: 12,
                fontWeight: r.marked ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            r.rel,
            style: TextStyle(
              color: r.marked
                  ? r.color
                  : Colors.white.withValues(alpha: error ? 0.5 : 0.55),
              fontSize: 11,
              fontWeight: r.marked ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );

    Widget buildDecorated() {
      Widget child = row;
      if (r.marked) {
        child = _FlowingHighlight(color: r.color, child: row);
      }
      if (expired) {
        child = Opacity(opacity: 0.75, child: child);
      }
      return child;
    }

    final tap = onTap;
    final tooltipLines = [
      r.title,
      if (r.note.isNotEmpty) r.note,
      if (r.dt != null) '时间 ${r.dateLabel}',
      if (r.isAuto) AppStrings.get(context, 'autoReadonly'),
      '点击${r.isAuto ? '查看' : '编辑'} · 拖到便签区可复制为便签',
    ];

    return Tooltip(
      message: tooltipLines.join('\n'),
      waitDuration: const Duration(milliseconds: 500),
      child: Draggable<BoardDragPayload>(
        data: BoardDragPayload(kind: 'reminder', title: r.title, note: r.note),
        feedback: _dragFeedback(context, r.title, r.color),
        childWhenDragging: Opacity(opacity: 0.3, child: buildDecorated()),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: tap == null ? null : () => tap(r),
          child: MouseRegion(
            cursor: tap == null
                ? SystemMouseCursors.basic
                : SystemMouseCursors.click,
            child: buildDecorated(),
          ),
        ),
      ),
    );
  }
}

/// 命中/到点行的"流动彩条"：一条柔光带从左到右慢慢扫过（7 秒一轮）。
class _FlowingHighlight extends StatefulWidget {
  const _FlowingHighlight({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  State<_FlowingHighlight> createState() => _FlowingHighlightState();
}

class _FlowingHighlightState extends State<_FlowingHighlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glow = widget.color;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: glow.withValues(alpha: 0.12)),
          ),
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (_, __) {
                final v = _controller.value * 2.6 - 0.8;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment(v - 0.35, 0),
                      end: Alignment(v + 0.35, 0),
                      colors: [
                        glow.withValues(alpha: 0),
                        glow.withValues(alpha: 0.24),
                        glow.withValues(alpha: 0),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}
