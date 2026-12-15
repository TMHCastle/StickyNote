import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/category_model.dart';
import '../models/log_entry.dart';
import '../providers/log_provider.dart';
import '../utils/app_strings.dart';
import 'hover_builder.dart';

class LogItemWidget extends StatelessWidget {
  final LogEntry log;
  final double noteOpacity;
  final double fontSize;
  final double textOpacity;
  final double controlOpacity;
  final Function(LogEntry) onEdit;

  const LogItemWidget({
    super.key,
    required this.log,
    this.noteOpacity = 1.0,
    this.fontSize = 14.0,
    this.textOpacity = 1.0,
    this.controlOpacity = 1.0,
    required this.onEdit,
  });

  /// 把半透明便签色叠到面板背景上，得到"真实看到的"底色。
  /// 文字黑/白必须按这个合成结果的亮度选，否则把 noteOpacity 调低后
  /// （白底变深灰）文字会黑对黑、看不见。
  Color _effectiveRowColor(LogProvider provider, Color base) {
    final layout = provider.layoutBackgroundColorValue;
    final Color panel;
    if (provider.useBackgroundImage && provider.hasBackgroundImage) {
      // 背景图亮度未知，按深色主题近似
      panel = Color.alphaBlend(
        layout.withValues(alpha: layout.a * provider.bgOpacity),
        const Color(0xFF2A2A2A),
      );
    } else {
      final under = layout.computeLuminance() > 0.5 ? Colors.white : Colors.black;
      panel = Color.alphaBlend(
        layout.withValues(alpha: layout.a * provider.bgOpacity),
        under,
      );
    }
    return Color.alphaBlend(
      base.withValues(alpha: base.a * noteOpacity),
      panel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.read<LogProvider>();

    // Find CategoryModel
    final categoryName = log.category;
    final categoryModel = provider.categoryOf(categoryName) ??
        CategoryModel(name: categoryName, colorValue: Colors.grey.toARGB32());

    // 默认标签不显示徽标（"默认"标签允许改名，所以按"当前默认标签"判断，而不是写死 '默认'）
    final showTag = categoryName.isNotEmpty &&
        !provider.isDefaultCategory(categoryName);

    // Compute text color
    final tagBgColor = Color(categoryModel.colorValue);
    final tagTextColor =
        tagBgColor.computeLuminance() > 0.5 ? Colors.black : Colors.white;

    final baseColor =
        log.backgroundColor != null ? Color(log.backgroundColor!) : Colors.white;
    final rowColor = _effectiveRowColor(provider, baseColor);
    // 0.18 ≈ 黑白文字对比度相等的分界亮度
    final isLightBg = rowColor.computeLuminance() > 0.18;

    final textColor = log.color != null
        ? Color(log.color!)
        : (isLightBg ? Colors.black87 : Colors.white);

    return HoverBuilder(
      cursor: SystemMouseCursors.basic,
      builder: (ctx, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: rowColor,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: hovered ? 0.18 : 0.05),
                blurRadius: hovered ? 6 : 4,
                offset: const Offset(0, 2)),
          ],
          border: Border.all(
              color: Colors.white.withValues(alpha: hovered ? 0.38 : 0.10),
              width: 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center, // Main row centered
          children: [
            // 1. Confirm Checkbox
            SizedBox(
              width: 24,
              height: 24,
              child: Transform.scale(
                scale: 0.9,
                child: Checkbox(
                  value: log.done,
                  onChanged: (val) {
                    if (val == null) return;
                    provider.updateLog(log.copyWith(done: val));
                  },
                  side: BorderSide(
                      color: isLightBg ? Colors.black45 : Colors.white60,
                      width: 1.5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4)),
                  activeColor: Colors.blueAccent,
                ),
              ),
            ),
            const SizedBox(width: 10),

            // 2. Main Content & Tag
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onEdit(log),
                  child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (showTag)
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: tagBgColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          categoryName,
                          style: TextStyle(
                              fontSize: 10,
                              color: tagTextColor.withValues(
                                  alpha: tagTextColor.a * textOpacity),
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                    Expanded(
                      child: Text(
                        log.title,
                        style: TextStyle(
                          decoration:
                              log.done ? TextDecoration.lineThrough : null,
                          color: textColor.withValues(
                              alpha: textColor.a * textOpacity),
                          fontSize: fontSize,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                ),
              ),
            ),

            // 3. Edit Button（热区 28×28，hover 提亮）
            const SizedBox(width: 4),
            HoverBuilder(
              onTap: () => onEdit(log),
              tooltip: AppStrings.get(context, 'edit'),
              builder: (ctx, hovered) => SizedBox(
                width: 28,
                height: 28,
                child: Icon(
                  Icons.edit,
                  size: 16,
                  color: (isLightBg ? Colors.black : Colors.white).withValues(
                      alpha: hovered
                          ? 0.95
                          : (controlOpacity * 0.55).clamp(0.25, 0.75)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
