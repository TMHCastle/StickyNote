import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../models/log_entry.dart';
import '../providers/log_provider.dart';
import '../services/mouse_polling_service.dart';
import '../utils/app_strings.dart';
import '../widgets/custom_reorderable_listener.dart';
import '../widgets/log_editor_popup.dart';
import '../widgets/log_item_widget.dart';
import '../widgets/settings_popup.dart';

class FloatingOverlay extends StatefulWidget {
  const FloatingOverlay({super.key});

  @override
  State<FloatingOverlay> createState() => _FloatingOverlayState();
}

class _FloatingOverlayState extends State<FloatingOverlay> {
  final GlobalKey _lockButtonKey = GlobalKey();
  MousePollingService? _pollingService;

  bool _showSettings = false;
  LogEntry? _editingLog;
  bool _showEditor = false;

  double? _editorTop;
  double? _editorBottom;

  /// 记录上一次的锁定状态，避免 provider 每次 notify 都重置轮询节拍
  bool _wasLocked = false;

  /// 全局快捷键「新建便签」的请求计数
  int _wasNewNoteSignal = 0;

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
    context.read<LogProvider>().removeListener(_onProviderChanged);
    _pollingService?.stop();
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

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LogProvider>();
    final hasImage = provider.useBackgroundImage && provider.hasBackgroundImage;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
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
                      borderRadius: BorderRadius.circular(provider.borderRadius),
                      border:
                          Border.all(color: Colors.white.withValues(alpha: 0.1), width: 1),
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

          // ===== Log List + Footer Button =====
          Positioned.fill(
            top: 52,
            bottom: 12,
            child: IgnorePointer(
              ignoring: provider.locked,
              child: ReorderableListView.builder(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                // Disable default handles to control which items are draggable
                buildDefaultDragHandles: false,
                onReorder: provider.reorderLogs,
                itemCount: provider.logs.length + 1, // +1 for Add Button
                itemBuilder: (context, index) {
                  if (index == provider.logs.length) {
                    // === Footer: Add Button ===
                    // Not wrapped in ReorderableDragStartListener -> Not Draggable
                    return Opacity(
                      key: const ValueKey('add_button_footer'),
                      opacity: provider.controlOpacity,
                      child: Container(
                        margin: const EdgeInsets.only(top: 8, bottom: 20),
                        alignment: Alignment.center,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => _openEditor(null),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                        color:
                                            Colors.white.withValues(alpha: 0.2)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.add_circle,
                                          size: 16,
                                          color: Colors.white
                                              .withValues(alpha: 0.9)),
                                      const SizedBox(width: 8),
                                      Text(
                                        AppStrings.get(context, 'addLog'),
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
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

          // ===== Top Left Lock Button =====
          Positioned(
            top: 16,
            left: 16,
            child: Opacity(
              opacity: provider.controlOpacity,
              child: GestureDetector(
                onPanStart: (_) => windowManager.startDragging(),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        key: _lockButtonKey,
                        onTap: () async {
                          await provider.toggleLocked();
                        },
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.4),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.2)),
                            boxShadow: const [
                              BoxShadow(color: Colors.black26, blurRadius: 4)
                            ],
                          ),
                          child: Icon(
                            provider.locked ? Icons.lock : Icons.lock_open,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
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
                            color: Colors.white.withValues(alpha: 0.8),
                            shadows: [
                              Shadow(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  blurRadius: 2)
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ===== Top Right Settings Button =====
          Positioned(
            top: 16,
            right: 16,
            child: Opacity(
              opacity: provider.controlOpacity,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _showSettings = !_showSettings;
                      _showEditor = false;
                    });
                  },
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.2)),
                      boxShadow: [
                        BoxShadow(color: Colors.black26.withValues(alpha: 0.26), blurRadius: 4)
                      ],
                    ),
                    child: const Icon(
                      Icons.settings,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
