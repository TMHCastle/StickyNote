import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/category_model.dart';
import '../models/log_entry.dart';
import '../providers/log_provider.dart';
import '../utils/app_strings.dart';
import '../utils/contrast.dart';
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
        Contrast.on(tagBgColor, whiteMinContrast: 3.0, dark: Colors.black);

    final baseColor =
        log.backgroundColor != null ? Color(log.backgroundColor!) : Colors.white;

    // 便签自身是半透明的（保留毛玻璃质感），但选文字黑/白要看"合成后的真实底色"
    final panel = Contrast.panelColor(
      layoutColor: provider.layoutBackgroundColorValue,
      bgOpacity: provider.bgOpacity,
      hasImage: provider.useBackgroundImage && provider.hasBackgroundImage,
    );
    final rowComposite = Contrast.composite(
      baseColor.withValues(alpha: baseColor.a * noteOpacity),
      panel,
    );
    final isLightBg = Contrast.ratio(rowComposite, Colors.white) < 3.0;

    final textColor = log.color != null
        ? Color(log.color!)
        : Contrast.on(rowComposite, whiteMinContrast: 3.0, dark: Colors.black87);
    // 行描边/悬停描边跟着行本身的深浅走（浅色便签用白边是看不见的）
    final rowEdge = Contrast.on(rowComposite,
        whiteMinContrast: 3.0, dark: Colors.black);

    return HoverBuilder(
      cursor: SystemMouseCursors.basic,
      builder: (ctx, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          // 保持半透明（毛玻璃），对比度判断用的是上面合成出来的 rowComposite
          color: baseColor.withValues(alpha: baseColor.a * noteOpacity),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: hovered ? 0.18 : 0.05),
                blurRadius: hovered ? 6 : 4,
                offset: const Offset(0, 2)),
          ],
          border: Border.all(
              color: rowEdge.withValues(alpha: hovered ? 0.34 : 0.10),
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
