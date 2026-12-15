import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/category_model.dart';
import '../providers/log_provider.dart';
import '../services/auto_start.dart';
import '../services/global_hotkeys.dart';
import '../utils/app_strings.dart';
import 'three_bar_color_picker.dart';

class SettingsPopup extends StatefulWidget {
  const SettingsPopup({super.key});

  @override
  State<SettingsPopup> createState() => _SettingsPopupState();
}

class _SettingsPopupState extends State<SettingsPopup> {
  bool _isAdvancedExpanded = false;
  bool _isNoteSettingsExpanded = false;

  /// 开机自启当前状态（null = 还在读取）
  bool? _autoStart;
  bool _autoStartBusy = false;

  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    AutoStart.isEnabled().then((v) {
      if (mounted) setState(() => _autoStart = v);
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _toggleAutoStart(bool value) async {
    if (_autoStartBusy) return;
    setState(() => _autoStartBusy = true);
    final ok = await AutoStart.setEnabled(value);
    if (!mounted) return;
    setState(() {
      _autoStartBusy = false;
      if (ok) _autoStart = value;
    });
    if (!ok) {
      _toast(context, AppStrings.get(context, 'autoStartFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LogProvider>();

    // 设置面板的底色是固定的深色，文字必须也是亮色 ——
    // 以前跟着"窗口背景色"走，用户把背景改成浅色时面板上就变成黑字配深底，看不清。
    const textColor = Colors.white;
    const popupBgColor = Color(0xFF1B1D21); // 完全不透明，避免底下的便签文字透上来

    return Container(
      // 宽度跟随窗口（外层 Positioned 左右各留 16），窗口拖窄也不会被裁
      constraints: const BoxConstraints(maxWidth: 340, maxHeight: 600),
      decoration: BoxDecoration(
        color: popupBgColor,
        border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 1),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 18,
              offset: const Offset(0, 6)),
        ],
      ),
      child: Scrollbar(
        controller: _scrollController,
        thumbVisibility: false,
        child: SingleChildScrollView(
          controller: _scrollController,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Basic Settings
            _buildBasicSettings(context, provider, textColor),

            const Divider(color: Colors.white12, height: 1),

            // 2. Tag Management
            _buildTagManagement(context, provider, textColor),

            const Divider(color: Colors.white12, height: 1),

            // 3. 便签设置（折叠）
            InkWell(
              onTap: () {
                setState(() {
                  _isNoteSettingsExpanded = !_isNoteSettingsExpanded;
                });
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Text(
                      AppStrings.get(context, 'noteSettings'),
                      style: TextStyle(
                          color: textColor,
                          fontSize: 14,
                          fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    Icon(
                      _isNoteSettingsExpanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      color: textColor,
                    ),
                  ],
                ),
              ),
            ),
            if (_isNoteSettingsExpanded)
              _buildNoteSettings(context, provider, textColor),

            const Divider(color: Colors.white12, height: 1),

            // 4. 控件设置（折叠）
            InkWell(
              onTap: () {
                setState(() {
                  _isAdvancedExpanded = !_isAdvancedExpanded;
                });
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Text(
                      AppStrings.get(context, 'controlSettings'),
                      style: TextStyle(
                          color: textColor,
                          fontSize: 14,
                          fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    Icon(
                      _isAdvancedExpanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      color: textColor,
                    ),
                  ],
                ),
              ),
            ),
            if (_isAdvancedExpanded)
              _buildControlSettings(context, provider, textColor),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildBasicSettings(
      BuildContext context, LogProvider provider, Color textColor) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Language
          _buildDropdownRow(
            context,
            label: AppStrings.get(context, 'language'),
            textColor: textColor,
            value: provider.locale,
            items: [
              DropdownMenuItem(
                  value: 'zh', child: Text(AppStrings.get(context, 'chinese'))),
              DropdownMenuItem(
                  value: 'en', child: Text(AppStrings.get(context, 'english'))),
            ],
            onChanged: (v) {
              if (v != null) provider.setLocale(v);
            },
          ),
          const SizedBox(height: 12),

          // Sort Order
          Row(
            children: [
              Expanded(
                child: Text(AppStrings.get(context, 'sortOrder'),
                    style: TextStyle(color: textColor, fontSize: 13),
                    overflow: TextOverflow.ellipsis),
              ),
              Tooltip(
                message: AppStrings.get(context,
                    provider.isManualSort ? 'sortTipManual' : 'sortTipDate'),
                waitDuration: const Duration(milliseconds: 600),
                child: GestureDetector(
                  onTap: provider.toggleSortOrder,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white30),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                            provider.isManualSort
                                ? Icons.drag_indicator
                                : (provider.sortAscending
                                    ? Icons.arrow_upward
                                    : Icons.arrow_downward),
                            size: 14,
                            color: textColor),
                        const SizedBox(width: 4),
                        Text(
                            provider.isManualSort
                                ? AppStrings.get(context, 'manualSort')
                                : (provider.sortAscending
                                    ? AppStrings.get(context, 'oldestFirst')
                                    : AppStrings.get(context, 'newestFirst')),
                            style: TextStyle(color: textColor, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
              )
            ],
          ),
          const SizedBox(height: 8),

          // 开机自启
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(AppStrings.get(context, 'autoStart'),
                style: TextStyle(color: textColor, fontSize: 13)),
            value: _autoStart ?? false,
            onChanged: (_autoStart == null || _autoStartBusy)
                ? null
                : _toggleAutoStart,
            activeColor: Colors.blueAccent,
          ),

          // 全局快捷键（只读展示）
          Text(AppStrings.get(context, 'hotkeys'),
              style: TextStyle(color: textColor, fontSize: 13)),
          const SizedBox(height: 6),
          _buildHotkeyRow(context, textColor, GlobalHotkeys.toggleLabel,
              AppStrings.get(context, 'hotkeyToggleWindow')),
          const SizedBox(height: 4),
          _buildHotkeyRow(context, textColor, GlobalHotkeys.newNoteLabel,
              AppStrings.get(context, 'hotkeyNewNote')),
        ],
      ),
    );
  }

  Widget _buildHotkeyRow(
      BuildContext context, Color textColor, String keys, String action) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Colors.white24),
          ),
          child: Text(keys,
              style: TextStyle(color: textColor, fontSize: 11)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(action,
              style: TextStyle(
                  color: textColor.withValues(alpha: 0.75), fontSize: 11),
              overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }

  /// 便签设置：字号、便签背景不透明度、文字不透明度（上游 0.1.2.2 的分组）
  Widget _buildNoteSettings(
      BuildContext context, LogProvider provider, Color textColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Font Size
          _buildSlider(
            label: AppStrings.get(context, 'noteFontSize'),
            valueText: '${provider.fontSize.toInt()}',
            value: provider.fontSize,
            min: 10,
            max: 30,
            onChanged: provider.setFontSize,
            textColor: textColor,
          ),

          const SizedBox(height: 12),

          // Note Opacity
          _buildSlider(
            label: AppStrings.get(context, 'noteOpacity'),
            valueText: '${(provider.noteBgOpacity * 100).round()}%',
            value: provider.noteBgOpacity,
            min: 0.0,
            max: 1.0,
            onChanged: provider.setNoteBgOpacity,
            textColor: textColor,
          ),

          const SizedBox(height: 12),

          // Text Opacity
          _buildSlider(
            label: AppStrings.get(context, 'textOpacity'),
            valueText: '${(provider.textOpacity * 100).round()}%',
            value: provider.textOpacity,
            min: 0.1,
            max: 1.0,
            onChanged: provider.setTextOpacity,
            textColor: textColor,
          ),
        ],
      ),
    );
  }

  Widget _buildTagManagement(
      BuildContext context, LogProvider provider, Color textColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(AppStrings.get(context, 'manageTags'),
                  style: TextStyle(
                      color: textColor,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.add_circle_outline, size: 20),
                color: textColor,
                tooltip: AppStrings.get(context, 'addCategory'),
                onPressed: () {
                  _showEditTagDialog(context, provider, null);
                },
              )
            ],
          ),
          const SizedBox(height: 8),

          Container(
            constraints: const BoxConstraints(maxHeight: 150),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(6),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: provider.categories.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: Colors.white10),
              itemBuilder: (context, index) {
                final cat = provider.categories[index];
                // 默认标签（列表第一项）不提供删除按钮：删空列表会让新建便签无处可去
                final isDefault = provider.isDefaultCategory(cat.name);
                return ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: GestureDetector(
                    onTap: () {
                      _showEditTagDialog(context, provider, cat);
                    },
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: Color(cat.colorValue),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white54, width: 1),
                      ),
                    ),
                  ),
                  title: Text(cat.name,
                      style: TextStyle(color: textColor, fontSize: 13),
                      overflow: TextOverflow.ellipsis),
                  trailing: isDefault
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close, size: 16),
                          color: Colors.redAccent.withValues(alpha: 0.7),
                          tooltip: AppStrings.get(context, 'delete'),
                          onPressed: () {
                            _showDeleteTagConfirm(context, provider, cat);
                          },
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 控件设置：控件不透明度、背景不透明度、背景图/背景色（上游 0.1.2.2 的分组）
  Widget _buildControlSettings(
      BuildContext context, LogProvider provider, Color textColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        children: [
          // Control Opacity
          _buildSlider(
            label: AppStrings.get(context, 'controlOpacity'),
            valueText: '${(provider.controlOpacity * 100).round()}%',
            value: provider.controlOpacity,
            min: 0.1,
            max: 1.0,
            onChanged: provider.setControlOpacity,
            textColor: textColor,
          ),
          const SizedBox(height: 12),

          // Bg Opacity
          _buildSlider(
            label: AppStrings.get(context, 'bgOpacity'),
            valueText: '${(provider.bgOpacity * 100).round()}%',
            value: provider.bgOpacity,
            min: 0.0,
            max: 1.0,
            onChanged: provider.setBgOpacity,
            textColor: textColor,
          ),
          const SizedBox(height: 12),

          // Background Image Switch
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(AppStrings.get(context, 'useBgImage'),
                style: TextStyle(color: textColor, fontSize: 13)),
            value: provider.useBackgroundImage,
            onChanged: provider.setUseBackgroundImage,
            activeColor: Colors.blueAccent,
          ),

          // Bg Color Picker
          if (!provider.useBackgroundImage || !provider.hasBackgroundImage)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(AppStrings.get(context, 'bgColor'),
                  style: TextStyle(color: textColor, fontSize: 13)),
              trailing: GestureDetector(
                onTap: () async {
                  _showColorPickerDialog(
                      context, provider.layoutBackgroundColorValue, (c) {
                    provider.setLayoutBackgroundColor(c.toARGB32());
                  });
                },
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: provider.layoutBackgroundColorValue,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white),
                  ),
                ),
              ),
            ),

          // Bg Image Picker
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(AppStrings.get(context, 'bgImage'),
                style: TextStyle(color: textColor, fontSize: 13)),
            subtitle: provider.backgroundImage != null
                ? Text(
                    provider.backgroundImage!
                        .split(Platform.pathSeparator)
                        .last,
                    style: TextStyle(
                        color: textColor.withValues(alpha: 0.6), fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : Text(AppStrings.get(context, 'noImageSet'),
                    style: TextStyle(
                        color: textColor.withValues(alpha: 0.5),
                        fontSize: 11)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.upload_file, size: 20),
                  color: textColor.withValues(alpha: 0.8),
                  tooltip: AppStrings.get(context, 'bgImage'),
                  onPressed: () async {
                    final result = await FilePicker.platform
                        .pickFiles(type: FileType.image);
                    final path = result?.files.single.path;
                    if (path != null && path.isNotEmpty) {
                      provider.setBackgroundImage(path);
                    }
                  },
                ),
                if (provider.backgroundImage != null)
                  IconButton(
                    icon: const Icon(Icons.delete, size: 20),
                    color: textColor.withValues(alpha: 0.8),
                    tooltip: AppStrings.get(context, 'delete'),
                    onPressed: provider.removeBackgroundImage,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlider({
    required String label,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
    required Color textColor,
    String? valueText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(color: textColor, fontSize: 13),
                  overflow: TextOverflow.ellipsis),
            ),
            if (valueText != null)
              Text(valueText,
                  style: TextStyle(
                      color: textColor.withValues(alpha: 0.65), fontSize: 12)),
          ],
        ),
        SizedBox(
          height: 30,
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: Colors.white,
            inactiveColor: Colors.white24,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  Widget _buildDropdownRow(
    BuildContext context, {
    required String label,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
    required Color textColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(label,
              style: TextStyle(color: textColor, fontSize: 13),
              overflow: TextOverflow.ellipsis),
        ),
        DropdownButton<String>(
          dropdownColor: Colors.grey[900],
          value: value,
          items: items,
          onChanged: onChanged,
          underline: Container(),
          iconEnabledColor: textColor,
          isDense: true,
          style: TextStyle(color: textColor, fontSize: 13),
        )
      ],
    );
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  void _showEditTagDialog(
      BuildContext context, LogProvider provider, CategoryModel? category) {
    final isNew = category == null;
    final nameCtrl = TextEditingController(text: category?.name ?? '');
    Color color = category != null ? Color(category.colorValue) : Colors.blue;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: Colors.grey[900],
          title: Text(
              isNew
                  ? AppStrings.get(context, 'addCategory')
                  : AppStrings.get(context, 'editTag'),
              style: const TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: AppStrings.get(context, 'tagName'),
                  labelStyle: const TextStyle(color: Colors.white70),
                  enabledBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white24)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text('${AppStrings.get(context, 'tagColor')}: ',
                      style: const TextStyle(color: Colors.white70)),
                  GestureDetector(
                    onTap: () {
                      _showColorPickerDialog(context, color, (c) {
                        setState(() => color = c);
                      });
                    },
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(AppStrings.get(context, 'cancel')),
            ),
            TextButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                Navigator.pop(ctx);
                if (name.isEmpty) {
                  _toast(context, AppStrings.get(context, 'tagNameEmpty'));
                  return;
                }
                final ok = isNew
                    ? provider.addCategory(name, color.toARGB32())
                    : provider.updateCategory(
                        category.name, name, color.toARGB32());
                if (!ok) {
                  _toast(context, AppStrings.get(context, 'tagExists'));
                }
              },
              child: Text(AppStrings.get(context, 'add')), // "Add/OK"
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteTagConfirm(
      BuildContext context, LogProvider provider, CategoryModel category) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: Text(AppStrings.get(context, 'deleteTagTitle'),
            style: const TextStyle(color: Colors.white)),
        content: Text(AppStrings.get(context, 'deleteTagConfirm'),
            style: const TextStyle(color: Colors.white70)),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextButton(
                onPressed: () {
                  final ok =
                      provider.removeCategory(category.name, deleteLogs: true);
                  Navigator.pop(ctx);
                  if (!ok) {
                    _toast(
                        context, AppStrings.get(context, 'cannotRemoveLastTag'));
                  }
                },
                style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                child: Text(AppStrings.get(context, 'deleteAction'),
                    style: const TextStyle(color: Colors.redAccent)),
              ),
              TextButton(
                onPressed: () {
                  final ok = provider.removeCategory(category.name,
                      deleteLogs: false);
                  Navigator.pop(ctx);
                  if (!ok) {
                    _toast(
                        context, AppStrings.get(context, 'cannotRemoveLastTag'));
                  }
                },
                style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                child: Text(AppStrings.get(context, 'dissolveAction'),
                    style: const TextStyle(color: Colors.orangeAccent)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(AppStrings.get(context, 'cancel'),
                    style: const TextStyle(color: Colors.white54)),
              ),
            ],
          )
        ],
      ),
    );
  }

  void _showColorPickerDialog(
      BuildContext context, Color current, ValueChanged<Color> onConfirm) {
    showDialog(
        context: context,
        builder: (ctx) {
          Color temp = current;
          return AlertDialog(
            backgroundColor: Colors.grey[900],
            content: SingleChildScrollView(
                child: ThreeBarColorPicker(
              color: current,
              onChanged: (c) => temp = c,
            )),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(AppStrings.get(context, 'cancel'))),
              TextButton(
                  onPressed: () {
                    onConfirm(temp);
                    Navigator.pop(ctx);
                  },
                  child: Text(AppStrings.get(context, 'confirm'))),
            ],
          );
        });
  }
}
