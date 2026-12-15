import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 颜色对比工具：不再用"亮度 > 0.5"这种拍脑袋阈值选黑/白文字，
/// 而是按 WCAG 对比度挑更清楚的那一个。
class Contrast {
  Contrast._();

  /// WCAG 相对亮度对比度（1 ~ 21）
  static double ratio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = math.max(la, lb);
    final lo = math.min(la, lb);
    return (hi + 0.05) / (lo + 0.05);
  }

  /// 在 [background] 上选一个看得清的前景色：白还是深色。
  /// 白字对比度不足 [whiteMinContrast] 时改用近黑色。
  static Color on(
    Color background, {
    double whiteMinContrast = 3.0,
    Color dark = Colors.black87,
  }) {
    return ratio(background, Colors.white) >= whiteMinContrast
        ? Colors.white
        : dark;
  }

  /// 估算窗口面板的"真实底色"：
  /// 用户设置的背景色（可能带 alpha）再乘 bgOpacity，叠在一个估算的底上。
  /// 有背景图时底色未知，按深色近似（与默认深色主题一致）。
  static Color panelColor({
    required Color layoutColor,
    required double bgOpacity,
    required bool hasImage,
  }) {
    final Color under;
    if (hasImage) {
      under = const Color(0xFF2A2A2A);
    } else {
      under = layoutColor.computeLuminance() > 0.5 ? Colors.white : Colors.black;
    }
    return Color.alphaBlend(
      layoutColor.withValues(alpha: layoutColor.a * bgOpacity),
      under,
    );
  }

  /// 半透明前景叠到不透明底上之后的实际颜色
  static Color composite(Color foreground, Color background) =>
      Color.alphaBlend(foreground, background);
}
