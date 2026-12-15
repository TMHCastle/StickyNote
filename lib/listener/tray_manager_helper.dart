import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../utils/app_info.dart';
import '../utils/app_strings.dart';
import '../utils/debug_log.dart';

// Callback definitions
typedef OnLockToggle = void Function();

/// Tray Helper: Stateless, driven by external calls
class TrayManagerHelper {
  static OnLockToggle? onLockToggle;

  /// 退出前的收尾（把 Hive 里待写的数据刷盘），由 main 注入
  static Future<void> Function()? onBeforeQuit;

  static Future<void> init({
    required OnLockToggle onToggle,
    Future<void> Function()? onBeforeQuit,
  }) async {
    onLockToggle = onToggle;
    TrayManagerHelper.onBeforeQuit = onBeforeQuit;
    try {
      final iconPath = await _getIconPath();
      debugLog('[Tray] 图标: $iconPath');
      await trayManager.setIcon(iconPath);
      await trayManager.setToolTip(AppInfo.appName);

      // Add listener
      trayManager.addListener(_MyTrayListener());
    } catch (e, stackTrace) {
      debugLog('[Tray] 初始化失败: $e\n$stackTrace');
    }
  }

  static String get _sep => Platform.pathSeparator;

  /// 托盘图标必须是**绝对路径**。
  ///
  /// `LoadImage(..., LR_LOADFROMFILE)` 按进程当前工作目录解析相对路径，而安装后
  /// 工作目录是安装目录（只有 `data\`，没有 `assets\`），相对路径必然失败，
  /// 结果是托盘图标为 NULL —— 菜单点不到，无边框窗口又没有关闭按钮，
  /// 用户只能去任务管理器杀进程。
  static Future<String> _getIconPath() async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[
      // 1) 安装后的真实位置（flutter 会把 assets 打进 data/flutter_assets）
      '$exeDir${_sep}data${_sep}flutter_assets${_sep}assets${_sep}icon_16x16.ico',
      // 2) 绿色版：图标与 exe 同级
      '$exeDir${_sep}assets${_sep}icon_16x16.ico',
      // 3) 开发态：flutter run 的 CWD 是项目根
      '${Directory.current.path}${_sep}assets${_sep}icon_16x16.ico',
    ];
    for (final path in candidates) {
      try {
        if (await File(path).exists()) return path;
      } catch (_) {
        // 权限/路径异常：继续试下一个
      }
    }
    debugLog('[Tray] 未找到图标文件，按安装路径兜底: ${candidates.first}');
    return candidates.first;
  }
}

// ---------------------------------------------------------------------------
// 菜单
// ---------------------------------------------------------------------------

/// 最近一次的锁定状态与语言，供 `refreshTrayMenu()` 复用
bool _lastLocked = false;
String _lastLocale = 'zh';

/// 全局函数 to update menu from Provider
Future<void> updateTrayMenu(bool isLocked, {String? locale}) async {
  _lastLocked = isLocked;
  if (locale != null) _lastLocale = locale;
  await refreshTrayMenu();
}

/// 显示并聚焦窗口（托盘菜单、全局快捷键、已有实例提示都用它）
Future<void> showAndFocusWindow() async {
  try {
    await windowManager.show();
    await windowManager.focus();
  } catch (e) {
    debugLog('[Window] 显示窗口失败: $e');
  }
}

/// 显示/隐藏切换（全局快捷键 Ctrl+Alt+N）
Future<void> toggleWindowVisibility() async {
  try {
    final visible = await windowManager.isVisible();
    if (visible) {
      await windowManager.hide();
    } else {
      await showAndFocusWindow();
    }
  } catch (e) {
    debugLog('[Window] 切换显示/隐藏失败: $e');
  }
  await refreshTrayMenu();
}

/// 只重建菜单，不改锁定状态（显示/隐藏、置顶切换后调用，避免菜单文案过时）
Future<void> refreshTrayMenu() async {
  try {
    final isVisible = await windowManager.isVisible();
    final isAlwaysOnTop = await windowManager.isAlwaysOnTop();

    final menu = Menu(
      items: [
        MenuItem(
          key: 'toggle_lock',
          label: AppStrings.raw(_lastLocked ? 'unlockWindow' : 'lockWindow',
              _lastLocale),
        ),
        MenuItem.separator(),
        MenuItem(
          key: 'show_hide',
          label: AppStrings.raw(
              isVisible ? 'hideWindow' : 'showWindow', _lastLocale),
        ),
        MenuItem.separator(),
        MenuItem(
          key: 'always_top',
          label: AppStrings.raw(
              isAlwaysOnTop ? 'cancelAlwaysOnTop' : 'alwaysOnTop', _lastLocale),
        ),
        MenuItem.separator(),
        MenuItem(
          key: 'reset_position',
          label: AppStrings.raw('resetWindowPosition', _lastLocale),
        ),
        MenuItem.separator(),
        MenuItem(
          key: 'exit_app',
          label: AppStrings.raw('quitApp', _lastLocale),
        ),
      ],
    );

    await trayManager.setContextMenu(menu);
  } catch (e) {
    debugLog('[Tray] 更新菜单失败: $e');
  }
}

class _MyTrayListener with TrayListener {
  @override
  void onTrayIconMouseDown() async {
    // 菜单里的"隐藏/显示窗口"要跟着变，否则下次右键看到的是旧文案
    await toggleWindowVisibility();
  }

  @override
  Future<void> onTrayIconRightMouseDown() async {
    await refreshTrayMenu();
    await trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'toggle_lock':
        // Delegate to callback
        TrayManagerHelper.onLockToggle?.call();
        break;
      case 'show_hide':
        await toggleWindowVisibility();
        break;
      case 'always_top':
        final isTop = await windowManager.isAlwaysOnTop();
        await windowManager.setAlwaysOnTop(!isTop);
        await refreshTrayMenu();
        break;
      case 'reset_position':
        await _resetWindowPosition();
        break;
      case 'exit_app':
        await _quitApp();
        break;
    }
  }
}

/// 把窗口拉回主屏中央并复位尺寸 —— 窗口跑到屏幕外时的唯一救生索
Future<void> _resetWindowPosition() async {
  try {
    final primary = await screenRetriever.getPrimaryDisplay();
    final area = (primary.visiblePosition ?? Offset.zero) &
        (primary.visibleSize ?? primary.size);
    final width = math.min(AppInfo.defaultWidth, area.width);
    final height = math.min(AppInfo.defaultHeight, area.height);
    await windowManager.setBounds(Rect.fromLTWH(
      area.left + (area.width - width) / 2,
      area.top + (area.height - height) / 2,
      width,
      height,
    ));
    await windowManager.show();
    await windowManager.focus();
  } catch (e) {
    debugLog('[Tray] 重置窗口位置失败: $e');
  }
}

/// 正常退出：先把 Hive 待写数据刷盘，再拆窗口，最后 exit。
/// 直接 `exit(0)` 会让最后一次编辑有概率丢失。
Future<void> _quitApp() async {
  try {
    await TrayManagerHelper.onBeforeQuit?.call();
  } catch (e) {
    debugLog('[Tray] 退出前刷盘失败: $e');
  }
  try {
    await trayManager.destroy();
  } catch (_) {}
  try {
    await windowManager.destroy();
  } catch (_) {}
  exit(0);
}
