import 'dart:math' as math;
import 'dart:ui';

import 'package:screen_retriever/screen_retriever.dart';

import 'app_info.dart';
import 'debug_log.dart';

/// 计算"安全"的窗口还原区域。
///
/// 直接 `setBounds(上次的 x/y)` 有个经典坑：拔掉副屏、改分辨率或改缩放之后，
/// 上次保存的坐标可能落在任何显示器之外 —— 而无边框窗口一旦跑到屏幕外，
/// 用户既看不到也没有任何入口能把它拉回来。
/// 这里把尺寸夹到目标屏的可用区域内，再把左上角夹回可见范围。
Future<Rect> restoreBounds({
  required double x,
  required double y,
  required double width,
  required double height,
}) async {
  var w = math.max(width, AppInfo.minWidth);
  var h = math.max(height, AppInfo.minHeight);
  final wanted = Rect.fromLTWH(x, y, w, h);

  List<Rect> visible = const [];
  Display? primary;
  try {
    final displays = await screenRetriever.getAllDisplays();
    primary = await screenRetriever.getPrimaryDisplay();
    visible = displays.map(_visibleRect).toList();
  } catch (e) {
    debugLog('读取显示器信息失败，按原坐标还原: $e');
    return wanted;
  }

  if (visible.isEmpty) {
    return wanted;
  }

  // 与上次位置重叠面积最大的那块屏（副屏被拔掉时自然回落到主屏）
  Rect? target;
  var bestArea = 0.0;
  for (final rect in visible) {
    final overlap = wanted.intersect(rect);
    final area = overlap.width <= 0 || overlap.height <= 0
        ? 0.0
        : overlap.width * overlap.height;
    if (area > bestArea) {
      bestArea = area;
      target = rect;
    }
  }

  if (target == null) {
    // 有重叠时 target 已经确定；这里处理"上次的位置整个落在屏幕外"的情况
    final primaryRect = _visibleRect(primary);
    if (visible.any((r) => r == primaryRect)) {
      target = primaryRect;
    }
    target ??= visible.first;
  }

  w = math.min(w, target.width);
  h = math.min(h, target.height);

  final left = x.clamp(target.left, math.max(target.left, target.right - w));
  final top = y.clamp(target.top, math.max(target.top, target.bottom - h));

  return Rect.fromLTWH(left.toDouble(), top.toDouble(), w, h);
}

/// 显示器可用区域（已排除任务栏）。老版本插件可能不返回 visible*，退回整屏。
Rect _visibleRect(Display display) {
  final position = display.visiblePosition ?? Offset.zero;
  final size = display.visibleSize ?? display.size;
  if (size.width <= 0 || size.height <= 0) {
    return Rect.fromLTWH(
      position.dx,
      position.dy,
      math.max(display.size.width, AppInfo.minWidth),
      math.max(display.size.height, AppInfo.minHeight),
    );
  }
  return position & size;
}
