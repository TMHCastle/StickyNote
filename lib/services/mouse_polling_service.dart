import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import '../utils/debug_log.dart';

/// 锁定穿透时用的"鼠标是否停在解锁按钮上"探针。
///
/// 一次性拿 `getBounds()` 而不是 `getPosition()` + `getSize()`：少一次平台往返，
/// 且两者在同一帧内不会错位。
class MousePollingService {
  Timer? _timer;
  bool _isHovering = false;
  final Function(bool) onHoverChanged;
  final Rect Function() getHotArea;

  MousePollingService({
    required this.onHoverChanged,
    required this.getHotArea,
  });

  bool get isRunning => _timer != null;

  void start() {
    if (_timer != null) return; // 已在跑，不要重置节拍
    _timer = Timer.periodic(const Duration(milliseconds: 300), (timer) async {
      await _checkMouse();
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _isHovering = false;
  }

  Future<void> _checkMouse() async {
    try {
      // 1. 鼠标在屏幕上的位置（逻辑像素）
      final mousePos = await screenRetriever.getCursorScreenPoint();

      // 2. 窗口位置与尺寸
      final bounds = await windowManager.getBounds();
      if (bounds.width <= 0 || bounds.height <= 0) return;

      // 3. 转成相对窗口的坐标
      final relativeX = mousePos.dx - bounds.left;
      final relativeY = mousePos.dy - bounds.top;

      // 4. 不在窗口内（常见情形，直接短路）
      if (relativeX < 0 ||
          relativeX > bounds.width ||
          relativeY < 0 ||
          relativeY > bounds.height) {
        _setHovering(false);
        return;
      }

      // 5. 热区 = 解锁按钮
      final hotRect = getHotArea();
      _setHovering(hotRect.width > 0 && hotRect.contains(Offset(relativeX, relativeY)));
    } catch (e) {
      debugLog('MousePollingService error: $e');
    }
  }

  void _setHovering(bool value) {
    if (_isHovering == value) return;
    _isHovering = value;
    onHoverChanged(value);
  }
}
