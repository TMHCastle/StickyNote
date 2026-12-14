import 'dart:async';

import 'package:window_manager/window_manager.dart';

import '../providers/log_provider.dart';
import '../utils/debug_log.dart';

/// 监听窗口移动/缩放，保存位置和大小。
///
/// 拖动过程中 `onWindowMove` 每秒会触发几十次，每次都 `box.put` 四个键属于
/// 无谓的磁盘写（Hive 每写一次都要落盘）。这里合并成"停止移动 400ms 后写一次"，
/// 同时保留 `onWindowMoved/onWindowResized`（拖动结束）作为即时兜底。
class SaveWindowListener extends WindowListener {
  SaveWindowListener(this.provider);

  final LogProvider provider;

  static const Duration _debounce = Duration(milliseconds: 400);

  Timer? _timer;

  @override
  void onWindowMove() => _schedule();

  @override
  void onWindowResize() => _schedule();

  @override
  void onWindowMoved() => _flush();

  @override
  void onWindowResized() => _flush();

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(_debounce, _flush);
  }

  Future<void> _flush() async {
    _timer?.cancel();
    _timer = null;
    try {
      final bounds = await windowManager.getBounds();
      provider.setWindowBounds(
        bounds.left,
        bounds.top,
        bounds.width,
        bounds.height,
      );
    } catch (e) {
      debugLog('保存窗口位置失败: $e');
    }
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
