import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../models/log_entry.dart';
import '../providers/log_provider.dart';
import '../services/global_hotkeys.dart';
import '../services/mouse_polling_service.dart';
import '../services/research_board.dart';
import '../utils/app_strings.dart';
import '../utils/contrast.dart';
import '../widgets/board_dialogs.dart';
import '../widgets/custom_reorderable_listener.dart';
import '../widgets/hover_builder.dart';
import '../widgets/log_editor_popup.dart';
import '../widgets/log_item_widget.dart';
import '../widgets/research_board_panel.dart';
import '../widgets/settings_popup.dart';

class FloatingOverlay extends StatefulWidget {
  const FloatingOverlay({super.key, this.enableBoard = true});

  /// 是否启用「研投看板」的自动读取（widget 测试里关掉，避免读真实文件/起定时器）
  final bool enableBoard;

  @override
  State<FloatingOverlay> createState() => _FloatingOverlayState();
}

class _FloatingOverlayState extends State<FloatingOverlay> {
  final GlobalKey _lockButtonKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  MousePollingService? _pollingService;

  /// 保存 provider 引用：dispose() 里不能再 context.read（此时 element 已失活）
  LogProvider? _provider;

  bool _showSettings = false;
  LogEntry? _editingLog;
  bool _showEditor = false;

  double? _editorTop;
  double? _editorBottom;

  /// 记录上一次的锁定状态，避免 provider 每次 notify 都重置轮询节拍
  bool _wasLocked = false;

  /// 全局快捷键「新建便签」的请求计数
  int _wasNewNoteSignal = 0;

  /// 研投看板（观察任务 + 定时提醒）数据，双向：外部改动 15s 内刷进来，本地编辑立刻写回
  BoardData? _board;
  bool _boardLoading = false;
  bool _boardSaving = false;
  int _boardLoadSeq = 0;
  Timer? _boardTimer;

  static const Duration _boardInterval = Duration(seconds: 15);

  /// 弹出编辑框的估算高度（用于判断放下方还是上方）
  static const double _editorEstimateHeight = 320;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initService();
    });
  }

  void _initService() {
    if (!mounted) return;
    final provider = context.read<LogProvider>();
    _provider = provider;
    _pollingService = MousePollingService(
      onHoverChanged: (isHovering) {
        provider.setTempUnlock(isHovering);
      },
      getHotArea: () {
        final renderBox =
            _lockButtonKey.currentContext?.findRenderObject() as RenderBox?;
        if (renderBox != null && renderBox.hasSize) {
          final offset = renderBox.localToGlobal(Offset.zero);
          return offset & renderBox.size;
        }
        return Rect.zero;
      },
    );

    _wasLocked = provider.locked;
    _wasNewNoteSignal = provider.newNoteSignal;
    provider.addListener(_onProviderChanged);
    if (provider.locked) {
      _pollingService?.start();
    }

    // 研投看板：启动即读一次，之后每 60s 刷新
    if (widget.enableBoard) {
      _loadBoard();
      _boardTimer = Timer.periodic(_boardInterval, (_) {
        _loadBoard();
      });
    }
  }

  Future<void> _loadBoard() async {
    final seq = ++_boardLoadSeq;
    if (!_boardLoading && mounted) setState(() => _boardLoading = true);
    BoardData data;
    try {
      data = await ResearchBoardLoader.load();
    } catch (e) {
      data = BoardData(
        dirMissing: false,
        loadedAt: DateTime.now(),
        tasks: const [],
        reminders: const [],
        tasksUpdatedAt: '',
        remindersUpdatedAt: '',
        autoAt: '',
        errors: ['看板读取失败：$e'],
      );
    }
    if (!mounted || seq != _boardLoadSeq) return; // 有更新的一次加载，丢弃旧结果
    setState(() {
      _board = data;
      _boardLoading = false;
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  /// 统一执行一次看板写操作：成功后立刻重载；失败弹提示（不静默）。
  Future<void> _runBoardWrite(
    Future<BoardWriteResult> Function() op, {
    String? okMessage,
  }) async {
    if (_boardSaving) return;
    setState(() => _boardSaving = true);
    BoardWriteResult res;
    try {
      res = await op();
    } catch (e) {
      res = BoardWriteResult(ok: false, error: '$e');
    }
    await _loadBoard();
    if (!mounted) return;
    setState(() => _boardSaving = false);
    if (!res.ok) {
      _toast('${AppStrings.get(context, 'boardSaveFailed')}：${res.error ?? ''}');
    } else if (okMessage != null && okMessage.isNotEmpty) {
      _toast(okMessage);
    }
  }

  // ── 看板编辑：观察任务 ──
  Future<void> _openTaskEditor({BoardTask? task, String? prefillTitle}) async {
    if (_boardSaving) return;
    final result =
        await showTaskEditDialog(context, task: task, prefillTitle: prefillTitle);
    if (result == null || !mounted) return;
    if (result.action == 'delete') {
      if (task == null) return;
      await _runBoardWrite(
        () => ResearchBoardWriter.removeTask(task.id),
        okMessage: AppStrings.get(context, 'deleted'),
      );
    } else if (result.action == 'reset') {
      if (task == null) return;
      await _runBoardWrite(() => ResearchBoardWriter.resetTask(task.id));
    } else {
      final payload = result.payload;
      if (payload == null) return;
      await _runBoardWrite(
        () => ResearchBoardWriter.putTask(payload),
        okMessage: AppStrings.get(context, 'saved'),
      );
    }
  }

  // ── 看板编辑：定时提醒（按行改写 reminders 原文，保留注释/空行/隐藏行）──
  Future<void> _openReminderEditor({
    BoardReminder? reminder,
    String? prefillTitle,
  }) async {
    if (_boardSaving) return;
    if (reminder != null && reminder.isAuto) return; // 自动提醒只读
    final result = await showReminderEditDialog(
      context,
      reminder: reminder,
      prefillTitle: prefillTitle,
    );
    if (result == null || !mounted) return;

    await _runBoardWrite(
      () async {
        final fresh = await ResearchBoardLoader.load();
        final lines = fresh.remindersText.split('\n');

        int locate() {
          if (reminder == null) return -1;
          final raw = reminder.rawLine.trim();
          final i = lines.indexWhere((l) => l.trim() == raw);
          if (i >= 0) return i;
          // 行内容在外部改过了：只认行号兜底（避免删错行，必须仍含同一标题）
          final idx = reminder.lineIndex;
          if (idx >= 0 && idx < lines.length && lines[idx].contains(reminder.title)) {
            return idx;
          }
          return -2;
        }

        String newText;
        if (result.action == 'delete') {
          final i = locate();
          if (i < 0) {
            return const BoardWriteResult(
                ok: false, error: '该提醒已在工作台被修改，请刷新后重试');
          }
          lines.removeAt(i);
          newText = lines.join('\n');
        } else {
          final line = ResearchBoardWriter.formatReminderLine(
            when: result.when,
            title: result.title,
            note: result.note,
            granOverride: result.granOverride,
          );
          if (reminder == null) {
            var base = fresh.remindersText;
            if (base.isNotEmpty && !base.endsWith('\n')) base = '$base\n';
            newText = '$base$line\n';
          } else {
            final i = locate();
            if (i < 0) {
              return const BoardWriteResult(
                  ok: false, error: '该提醒已在工作台被修改，请刷新后重试');
            }
            lines[i] = line;
            newText = lines.join('\n');
          }
        }
        return ResearchBoardWriter.saveRemindersText(newText);
      },
      okMessage: AppStrings.get(
          context, result.action == 'delete' ? 'deleted' : 'saved'),
    );
  }

  // ── 跨模块联动：看板 → 便签（复制为独立便签）──
  void _copyBoardToNote(BoardDragPayload p) {
    final title = p.title.trim();
    final note = p.note.trim();
    final text = note.isEmpty ? title : '$title\n$note';
    if (text.trim().isEmpty) return;
    context.read<LogProvider>().addLog(text.trim());
  }

  // ── 跨模块联动：便签 → 观察任务（复制为手动任务）──
  Future<void> _copyNoteToTask(String noteText) async {
    final lines = noteText.trim().split('\n');
    final title = lines.first.trim();
    if (title.isEmpty) return;
    final rest = lines.skip(1).join('\n').trim();
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final payload = <String, dynamic>{
      'id': 't-${now.microsecondsSinceEpoch.toRadixString(36)}',
      'title': title,
      'kind': 'manual',
      'note': rest,
      'due': '',
      'owner': 'manual',
      'source': '',
      'interval': 3600,
      'op': 'le',
      'target': null,
      'unit': '',
      'created_at': '${now.year}-${two(now.month)}-${two(now.day)} '
          '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
    };
    await _runBoardWrite(
      () => ResearchBoardWriter.putTask(payload),
      okMessage: AppStrings.get(context, 'saved'),
    );
  }

  // ── 跨模块联动：便签 → 定时提醒（弹出新建框，预填标题）──
  Future<void> _copyNoteToReminder(String noteText) async {
    final lines = noteText.trim().split('\n');
    final title = lines.first.trim();
    if (title.isEmpty) return;
    await _openReminderEditor(prefillTitle: title);
  }

  void _onProviderChanged() {
    if (!mounted) return;
    final provider = context.read<LogProvider>();

    // 全局快捷键「新建便签」：计数变了就打开新增编辑框（锁定时先解锁）
    if (provider.newNoteSignal != _wasNewNoteSignal) {
      _wasNewNoteSignal = provider.newNoteSignal;
      if (provider.locked) {
        provider.setLocked(false);
      }
      _openEditor(null);
      return;
    }

    if (provider.locked == _wasLocked) return;
    _wasLocked = provider.locked;

    if (provider.locked) {
      _pollingService?.start();
      // 锁定后弹层不该还留在窗口上可点
      if (_showSettings || _showEditor) {
        setState(() {
          _showSettings = false;
          _showEditor = false;
        });
      }
    } else {
      _pollingService?.stop();
      provider.setTempUnlock(false);
    }
  }

  @override
  void dispose() {
    _boardTimer?.cancel();
    _provider?.removeListener(_onProviderChanged);
    _pollingService?.stop();
    _scrollController.dispose();
    super.dispose();
  }

  /// 把编辑框放在被点便签的下方；下方放不下（贴近窗口底部）就翻到上方，
  /// 否则保存按钮会被窗口底边裁掉、根本点不到。
  void _placeEditorAt(Rect? anchor) {
    if (anchor == null || anchor.isEmpty) {
      _editorTop = null;
      _editorBottom = 50;
      return;
    }

    final windowHeight = MediaQuery.sizeOf(context).height;
    const gap = 4.0;

    final spaceBelow = windowHeight - anchor.bottom - gap;
    final spaceAbove = anchor.top - gap;

    if (spaceBelow >= _editorEstimateHeight || spaceBelow >= spaceAbove) {
      _editorTop = anchor.bottom + gap;
      _editorBottom = null;
    } else {
      // 贴底显示：bottom 距离 = 窗口高 - 便签顶部
      _editorTop = null;
      _editorBottom = windowHeight - (anchor.top - gap);
    }
  }

  void _openEditor(LogEntry? log, {Rect? anchor}) {
    setState(() {
      _editingLog = log;
      _showEditor = true;
      _showSettings = false;
      _placeEditorAt(anchor);
    });
  }

  /// 关闭设置/编辑弹层（点空白、点顶栏、按 Esc 都走这里）
  void _closePopups() {
    if (_showSettings || _showEditor) {
      setState(() {
        _showSettings = false;
        _showEditor = false;
      });
    }
  }

  /// 面板上应该用白字还是深色字（跟着用户设置的背景色/透明度走）
  Color _panelForeground(LogProvider p) => Contrast.on(
        Contrast.panelColor(
          layoutColor: p.layoutBackgroundColorValue,
          bgOpacity: p.bgOpacity,
          hasImage: p.useBackgroundImage && p.hasBackgroundImage,
        ),
        whiteMinContrast: 3.0,
        dark: Colors.black87,
      );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LogProvider>();
    final hasImage = provider.useBackgroundImage && provider.hasBackgroundImage;
    final onPanel = _panelForeground(provider);
    // 浅色背景（用户把背景色调白 / 高不透明度）时，文字与顶部遮罩都要反过来
    final isLightPanel = Contrast.ratio(onPanel, Colors.white) < 3.0;
    final scrim = isLightPanel ? Colors.white : Colors.black;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CallbackShortcuts(
        // Esc 关闭设置/编辑弹层（焦点在输入框里时也能冒泡到这里）
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _closePopups,
        },
        child: Stack(
          children: [
          // ===== Background with Blur =====
          Positioned.fill(
            child: Listener(
              onPointerDown: (_) => windowManager.startDragging(),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(provider.borderRadius),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius:
                          BorderRadius.circular(provider.borderRadius),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.1), width: 1),
                      image: hasImage
                          ? DecorationImage(
                              image: FileImage(File(provider.backgroundImage!)),
                              fit: BoxFit.cover,
                              opacity: provider.bgOpacity,
                            )
                          : null,
                      // 背景色本身可能带 alpha，再乘上 bgOpacity 才是最终效果
                      color: provider.layoutBackgroundColorValue.withValues(
                        alpha: provider.layoutBackgroundColorValue.a *
                            provider.bgOpacity,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // ===== Log List / Empty State =====
          Positioned.fill(
            top: 52,
            bottom: 12,
            child: IgnorePointer(
              ignoring: provider.locked,
              child: Column(
                children: [
                  ResearchBoardPanel(
                    data: _board,
                    loading: _boardLoading,
                    saving: _boardSaving,
                    collapsed: provider.boardCollapsed,
                    onToggleCollapsed: () =>
                        provider.setBoardCollapsed(!provider.boardCollapsed),
                    onRefresh: _loadBoard,
                    onAddTask: () => _openTaskEditor(),
                    onAddReminder: () => _openReminderEditor(),
                    onEditTask: (t) => _openTaskEditor(task: t),
                    onEditReminder: (r) => _openReminderEditor(reminder: r),
                    onNoteDroppedOnTasks: _copyNoteToTask,
                    onNoteDroppedOnReminders: _copyNoteToReminder,
                    // 给"观察任务 + 定时提醒"留够高度；窗口矮时面板内部滚动
                    maxBodyHeight: MediaQuery.sizeOf(context).height * 0.55,
                  ),
                  // 便签区：可接收从看板拖来的任务/提醒（复制为新便签）
                  Expanded(
                    child: DragTarget<BoardDragPayload>(
                      onWillAcceptWithDetails: (d) =>
                          d.data.title.trim().isNotEmpty ||
                          d.data.note.trim().isNotEmpty,
                      onAcceptWithDetails: (d) => _copyBoardToNote(d.data),
                      builder: (ctx, candidate, rejected) {
                        final hovering = candidate.isNotEmpty;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          decoration: hovering
                              ? BoxDecoration(
                                  color: const Color(0xFF4ADE80)
                                      .withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: const Color(0xFF4ADE80)
                                          .withValues(alpha: 0.75),
                                      width: 1),
                                )
                              : null,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: provider.logs.isEmpty
                                    ? _buildEmptyState(context, provider, onPanel)
                                    : _buildLogList(context, provider, onPanel),
                              ),
                              if (hovering)
                                Positioned(
                                  top: 6,
                                  left: 0,
                                  right: 0,
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xF215171B),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                            color: const Color(0xFF4ADE80)
                                                .withValues(alpha: 0.7)),
                                      ),
                                      child: Text(
                                        AppStrings.get(context, 'dropToCopyNote'),
                                        style: const TextStyle(
                                            color: Color(0xFF4ADE80),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ===== Settings Popup Layer =====
          if (_showSettings)
            Positioned.fill(
              child: Stack(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _showSettings = false),
                    behavior: HitTestBehavior.opaque,
                    child: Container(color: Colors.transparent),
                  ),
                  // 左右各留 16：面板宽度跟随窗口，窗口拖窄也不会被裁掉
                  const Positioned(
                    top: 50,
                    left: 16,
                    right: 16,
                    child: SettingsPopup(),
                  ),
                ],
              ),
            ),

          // ===== Log Editor Popup Layer =====
          if (_showEditor)
            Positioned.fill(
              child: Stack(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _showEditor = false),
                    behavior: HitTestBehavior.opaque,
                    child: Container(color: Colors.black12),
                  ),
                  Positioned(
                    top: _editorTop,
                    bottom: _editorBottom,
                    left: 16,
                    right: 16,
                    child: LogEditorPopup(
                      log: _editingLog,
                      onClose: () => setState(() => _showEditor = false),
                    ),
                  ),
                ],
              ),
            ),

          // ===== Top Bar (整条可拖动) =====
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 52,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (_) => windowManager.startDragging(),
              // 顶栏盖在弹层之上：点空白处也应当能关掉设置/编辑弹层
              onTap: _closePopups,
              child: Opacity(
                opacity: provider.controlOpacity,
                child: DecoratedBox(
                  // 顶部淡压一层：浅色壁纸上白字也看得清；浅色面板时反过来用白罩
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        scrim.withValues(alpha: 0.28),
                        scrim.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        // 锁按钮
                        HoverBuilder(
                          onTap: () => provider.toggleLocked(),
                          tooltip: AppStrings.get(
                              context, provider.locked ? 'unlockTip' : 'lockTip'),
                          builder: (ctx, hovered) => _roundIconButton(
                            key: _lockButtonKey,
                            icon: provider.locked
                                ? Icons.lock
                                : Icons.lock_open,
                            size: 16,
                            hovered: hovered,
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 70,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            child: Text(
                              provider.locked
                                  ? AppStrings.get(context, 'unlockInTray')
                                  : AppStrings.get(context, 'clickToLock'),
                              key: ValueKey('lock_text_${provider.locked}'),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: onPanel.withValues(alpha: 0.85),
                                shadows: isLightPanel
                                    ? null
                                    : [
                                        Shadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.5),
                                            blurRadius: 2)
                                      ],
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        // 设置按钮
                        HoverBuilder(
                          onTap: () {
                            // 锁定时整个窗口应该穿透：悬停解锁热区只是为了方便点锁按钮，
                            // 不应该顺手把设置面板打开（移开鼠标后又点不到，会很怪）
                            if (provider.locked) return;
                            setState(() {
                              _showSettings = !_showSettings;
                              _showEditor = false;
                            });
                          },
                          tooltip: AppStrings.get(context, 'settings'),
                          builder: (ctx, hovered) => _roundIconButton(
                            icon: Icons.settings,
                            size: 18,
                            hovered: hovered,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _roundIconButton({
    Key? key,
    required IconData icon,
    required double size,
    required bool hovered,
  }) {
    return Container(
      key: key,
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: hovered ? 0.65 : 0.4),
        shape: BoxShape.circle,
        border: Border.all(
            color: Colors.white.withValues(alpha: hovered ? 0.5 : 0.2)),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
      ),
      child: Icon(icon, size: size, color: Colors.white),
    );
  }

  Widget _buildLogList(
      BuildContext context, LogProvider provider, Color onPanel) {
    return Scrollbar(
      controller: _scrollController,
      interactive: true,
      thickness: 6,
      radius: const Radius.circular(3),
      child: ReorderableListView.builder(
        scrollController: _scrollController,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        // Disable default handles to control which items are draggable
        buildDefaultDragHandles: false,
        onReorder: provider.reorderLogs,
        itemCount: provider.logs.length + 1, // +1 for Add Button
        itemBuilder: (context, index) {
          if (index == provider.logs.length) {
            // === Footer: Add Button ===
            // Not wrapped in ReorderableDragStartListener -> Not Draggable
            return Container(
              key: const ValueKey('add_button_footer'),
              margin: const EdgeInsets.only(top: 8, bottom: 20),
              alignment: Alignment.center,
              child: _buildAddButton(context, provider, onPanel),
            );
          }

          final log = provider.logs[index];
          // Wrapped in listener -> Draggable
          return CustomReorderableDelayedDragStartListener(
            key: ValueKey(log.id),
            index: index,
            child: Builder(
              builder: (ctx) => LogItemWidget(
                log: log,
                noteOpacity: provider.noteBgOpacity,
                fontSize: provider.fontSize,
                textOpacity: provider.textOpacity,
                controlOpacity: provider.controlOpacity,
                onEdit: (l) {
                  final box = ctx.findRenderObject() as RenderBox?;
                  if (box == null || !box.hasSize) {
                    _openEditor(l);
                    return;
                  }
                  _openEditor(
                    l,
                    anchor: box.localToGlobal(Offset.zero) & box.size,
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  /// 「新增日志」按钮（空态与列表尾部共用）
  /// 颜色跟随面板前景色（浅色主题时自动换成深色字），并受"控件不透明度"控制。
  Widget _buildAddButton(
      BuildContext context, LogProvider provider, Color onPanel) {
    return Opacity(
      opacity: provider.controlOpacity,
      child: HoverBuilder(
        onTap: () => _openEditor(null),
        tooltip:
            '${AppStrings.get(context, 'hotkeyNewNote')}  ${GlobalHotkeys.newNoteLabel}',
        builder: (ctx, hovered) => ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: onPanel.withValues(alpha: hovered ? 0.16 : 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color:
                        onPanel.withValues(alpha: hovered ? 0.42 : 0.2)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_circle,
                      size: 16, color: onPanel.withValues(alpha: 0.9)),
                  const SizedBox(width: 8),
                  Text(
                    AppStrings.get(context, 'addLog'),
                    style: TextStyle(
                        color: onPanel,
                        fontWeight: FontWeight.bold,
                        fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 空状态：不要只留一个孤零零的按钮挂在顶部
  Widget _buildEmptyState(
      BuildContext context, LogProvider provider, Color onPanel) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sticky_note_2_outlined,
                size: 44, color: onPanel.withValues(alpha: 0.22)),
            const SizedBox(height: 10),
            Text(
              AppStrings.get(context, 'emptyTitle'),
              style: TextStyle(
                  color: onPanel.withValues(alpha: 0.82),
                  fontSize: 14,
                  fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            Text(
              AppStrings.get(context, 'emptySubtitle'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: onPanel.withValues(alpha: 0.5),
                  fontSize: 12,
                  height: 1.5),
            ),
            const SizedBox(height: 18),
            _buildAddButton(context, provider, onPanel),
          ],
        ),
      ),
    );
  }
}
