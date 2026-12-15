import 'package:flutter/material.dart';

/// 小工具：把"鼠标悬停状态"暴露给 builder，用来自绘 hover 反馈。
/// 桌面端没有 Material 的 InkWell 水波纹也没关系，hover 变色就够清晰了。
class HoverBuilder extends StatefulWidget {
  const HoverBuilder({
    super.key,
    required this.builder,
    this.onTap,
    this.cursor = SystemMouseCursors.click,
    this.tooltip,
  });

  final Widget Function(BuildContext context, bool hovered) builder;
  final VoidCallback? onTap;
  final MouseCursor cursor;
  final String? tooltip;

  @override
  State<HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<HoverBuilder> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    Widget child = MouseRegion(
      cursor: widget.cursor,
      onEnter: (_) {
        if (mounted && !_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (mounted && _hovered) setState(() => _hovered = false);
      },
      child: widget.builder(context, _hovered),
    );
    if (widget.onTap != null) {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: child,
      );
    }
    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      child = Tooltip(
        message: widget.tooltip!,
        waitDuration: const Duration(milliseconds: 600),
        child: child,
      );
    }
    return child;
  }
}
