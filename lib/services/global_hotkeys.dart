import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

import '../utils/debug_log.dart';

/// 全局快捷键（系统级，任何窗口在前台都生效）。
///
/// - `Ctrl+Alt+N`：显示 / 隐藏悬浮窗
/// - `Ctrl+Alt+M`：新建便签（同时把窗口叫到前面）
class GlobalHotkeys {
  GlobalHotkeys._();

  static const String toggleLabel = 'Ctrl+Alt+N';
  static const String newNoteLabel = 'Ctrl+Alt+M';

  static HotKey _toggleKey() => HotKey(
        identifier: 'sticky_note_toggle_window',
        key: PhysicalKeyboardKey.keyN,
        modifiers: [HotKeyModifier.control, HotKeyModifier.alt],
        scope: HotKeyScope.system,
      );

  static HotKey _newNoteKey() => HotKey(
        identifier: 'sticky_note_new_note',
        key: PhysicalKeyboardKey.keyM,
        modifiers: [HotKeyModifier.control, HotKeyModifier.alt],
        scope: HotKeyScope.system,
      );

  /// 注册两个快捷键。返回是否全部注册成功
  /// （被别的程序占用时 RegisterHotKey 会失败，不能因此让应用起不来）。
  static Future<bool> register({
    required Future<void> Function() onToggleWindow,
    required Future<void> Function() onNewNote,
  }) async {
    var ok = true;
    try {
      await hotKeyManager.unregisterAll();
    } catch (_) {}

    try {
      await hotKeyManager.register(
        _toggleKey(),
        keyDownHandler: (_) {
          onToggleWindow();
        },
      );
    } catch (e) {
      ok = false;
      debugLog('[Hotkey] 注册 $toggleLabel 失败（可能被其它程序占用）: $e');
    }

    try {
      await hotKeyManager.register(
        _newNoteKey(),
        keyDownHandler: (_) {
          onNewNote();
        },
      );
    } catch (e) {
      ok = false;
      debugLog('[Hotkey] 注册 $newNoteLabel 失败（可能被其它程序占用）: $e');
    }
    return ok;
  }

  static Future<void> unregisterAll() async {
    try {
      await hotKeyManager.unregisterAll();
    } catch (e) {
      debugLog('[Hotkey] 注销失败: $e');
    }
  }
}
