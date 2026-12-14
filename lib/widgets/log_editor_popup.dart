import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/log_entry.dart';
import '../providers/log_provider.dart';
import '../utils/app_strings.dart';
import 'three_bar_color_picker.dart';

class LogEditorPopup extends StatefulWidget {
  final LogEntry? log; // If null, it's Add mode
  final VoidCallback onClose;

  const LogEditorPopup({super.key, this.log, required this.onClose});

  @override
  State<LogEditorPopup> createState() => _LogEditorPopupState();
}

class _LogEditorPopupState extends State<LogEditorPopup> {
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _categoryController = TextEditingController();

  String _category = '';
  Color? _color;
  Color? _bgColor;

  @override
  void initState() {
    super.initState();
    final log = widget.log;
    if (log != null) {
      _category = log.category;
      _color = log.color != null ? Color(log.color!) : null;
      _bgColor =
          log.backgroundColor != null ? Color(log.backgroundColor!) : null;
      _controller.text = log.title;
    } else {
      // 新建便签必须落在**存在**的标签上。"默认"标签允许被改名，
      // 写死 '默认' 会存出一个谁都认不出的标签。
      _category = context.read<LogProvider>().defaultCategory;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LogProvider>();
    final categories = provider.categories;

    // 标签被删/被改名后，_category 可能已不存在 —— 兜底到第一个，别让下拉框断言失败
    final fallback = categories.isEmpty ? '默认' : categories.first.name;
    final effectiveCategory =
        categories.any((c) => c.name == _category) ? _category : fallback;

    return Container(
      constraints: const BoxConstraints(minHeight: 200, maxWidth: 360),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E).withValues(alpha: 0.95), // Premium Dark
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 20,
              offset: const Offset(0, 8)),
        ],
      ),
      // 窗口被拖得很矮时，内容可滚动 —— 否则"保存"按钮会被裁掉、点不到
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Text(
                    widget.log == null
                        ? AppStrings.get(context, 'addLog')
                        : AppStrings.get(context, 'editLog'),
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16)),
                const Spacer(),
                GestureDetector(
                  onTap: widget.onClose,
                  child: Container(
                    decoration: const BoxDecoration(
                        color: Colors.white10, shape: BoxShape.circle),
                    padding: const EdgeInsets.all(4),
                    child: const Icon(Icons.close,
                        color: Colors.white70, size: 16),
                  ),
                )
              ],
            ),
            const SizedBox(height: 16),

            // Content Input
            TextField(
              controller: _controller,
              autofocus: true,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                hintText: AppStrings.get(context, 'enterContent'),
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: Colors.black26,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none),
                isDense: true,
                contentPadding: const EdgeInsets.all(12),
              ),
              maxLines: 4,
              minLines: 2,
            ),
            const SizedBox(height: 16),

            // Category & Add Button
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: effectiveCategory,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF2C2C2C),
                        icon: const Icon(Icons.expand_more,
                            color: Colors.white54, size: 20),
                        isDense: true,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 13),
                        onChanged: (val) {
                          if (val != null) setState(() => _category = val);
                        },
                        items: categories
                            .map((c) => DropdownMenuItem(
                                  value: c.name,
                                  child: Row(
                                    children: [
                                      Container(
                                          width: 8,
                                          height: 8,
                                          margin:
                                              const EdgeInsets.only(right: 8),
                                          decoration: BoxDecoration(
                                              color: Color(c.colorValue),
                                              shape: BoxShape.circle)),
                                      Flexible(
                                        child: Text(c.name,
                                            overflow: TextOverflow.ellipsis),
                                      ),
                                    ],
                                  ),
                                ))
                            .toList(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _showAddCategoryDialog(context, provider),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.blueAccent.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.add,
                        color: Colors.blueAccent, size: 20),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Colors (Always shown now)
            Row(
              children: [
                _buildColorOption(
                    AppStrings.get(context, 'textColorLabel'),
                    _color, (c) => setState(() => _color = c)),
                const SizedBox(width: 16),
                _buildColorOption(
                    AppStrings.get(context, 'bgColorLabel'),
                    _bgColor, (c) => setState(() => _bgColor = c)),
                const Spacer(),
                if (_color != null || _bgColor != null)
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _color = null;
                      _bgColor = null;
                    }),
                    icon: const Icon(Icons.format_clear,
                        size: 14, color: Colors.white54),
                    label: Text(AppStrings.get(context, 'reset'),
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white54)),
                    style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  )
              ],
            ),

            const SizedBox(height: 20),

            // Actions
            Row(
              children: [
                if (widget.log != null) ...[
                  IconButton(
                    onPressed: () => _confirmDelete(provider),
                    icon: const Icon(Icons.delete_outline,
                        color: Colors.redAccent),
                    tooltip: AppStrings.get(context, 'delete'),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        final text = _controller.text.trim();
                        if (text.isEmpty) return;

                        if (widget.log == null) {
                          provider.addLog(text,
                              category: effectiveCategory,
                              color: _color?.toARGB32(),
                              backgroundColor: _bgColor?.toARGB32());
                        } else {
                          provider.updateLog(widget.log!.copyWith(
                            title: text,
                            category: effectiveCategory,
                            color: _color?.toARGB32(),
                            backgroundColor: _bgColor?.toARGB32(),
                            // 关键：copyWith 的 `x ?? this.x` 无法把颜色清成 null，
                            // 必须显式告知"我要清空"，否则点「重置」后保存等于没点
                            clearColor: _color == null,
                            clearBackgroundColor: _bgColor == null,
                          ));
                        }
                        widget.onClose();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blueAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                        elevation: 0,
                      ),
                      child: Text(
                          widget.log == null
                              ? AppStrings.get(context, 'add')
                              : AppStrings.get(context, 'edit'),
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildColorOption(
      String label, Color? color, ValueChanged<Color> onPick) {
    return GestureDetector(
      onTap: () => _showColorPicker(context, color ?? Colors.white, onPick),
      child: Row(
        children: [
          Text('$label: ',
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
                color: color ?? Colors.transparent,
                border: Border.all(color: Colors.white30),
                borderRadius: BorderRadius.circular(4)),
            child: color == null
                ? const Center(
                    child: Icon(Icons.close, size: 12, color: Colors.white30))
                : null,
          ),
        ],
      ),
    );
  }

  void _showAddCategoryDialog(BuildContext context, LogProvider provider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: Text(AppStrings.get(context, 'addCategory'),
            style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: _categoryController,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.white24)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppStrings.get(context, 'cancel')),
          ),
          TextButton(
            onPressed: () {
              final text = _categoryController.text.trim();
              if (text.isNotEmpty) {
                final ok = provider.addCategory(text, Colors.grey.toARGB32());
                if (ok) {
                  setState(() => _category = text);
                } else {
                  _toast(context, AppStrings.get(context, 'tagExists'));
                }
              }
              _categoryController.clear();
              Navigator.pop(ctx);
            },
            child: Text(AppStrings.get(context, 'add')),
          ),
        ],
      ),
    );
  }

  /// 删除当前便签（二次确认）。上游 0.1.2.3 的功能，合并时保留。
  void _confirmDelete(LogProvider provider) {
    final log = widget.log;
    if (log == null) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: Text(AppStrings.get(context, 'delete'),
            style: const TextStyle(color: Colors.white)),
        content: Text(AppStrings.get(context, 'deleteLogConfirm'),
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(AppStrings.get(context, 'cancel'),
                style: const TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () {
              provider.removeLog(log.id);
              Navigator.of(ctx).pop();
              widget.onClose();
            },
            child: Text(AppStrings.get(context, 'confirm'),
                style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _toast(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  void _showColorPicker(
      BuildContext context, Color current, ValueChanged<Color> onPick) {
    showDialog(
      context: context,
      builder: (ctx) {
        Color temp = current == Colors.transparent ? Colors.white : current;
        return AlertDialog(
          backgroundColor: Colors.grey[900],
          content: SingleChildScrollView(
            child: ThreeBarColorPicker(color: temp, onChanged: (c) => temp = c),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(AppStrings.get(context, 'cancel'))),
            TextButton(
                onPressed: () {
                  onPick(temp);
                  Navigator.pop(ctx);
                },
                child: Text(AppStrings.get(context, 'confirm'))),
          ],
        );
      },
    );
  }
}
