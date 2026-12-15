import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:window_manager/window_manager.dart';

import '../listener/tray_manager_helper.dart'; // Import Tray Helper
import '../models/category_model.dart';
import '../models/log_entry.dart';
import '../utils/app_info.dart';
import '../utils/debug_log.dart';

class LogProvider extends ChangeNotifier {
  final Box box = Hive.box('logBox');

  final Uuid _uuid = const Uuid();

  final List<LogEntry> _logs = [];

  LogProvider() {
    _loadAll();
  }

  // ================= 日志 =================
  void _loadAll() {
    // 日志
    final stored = box.get('logs', defaultValue: const []);
    _logs
      ..clear()
      ..addAll(
        (stored as List).whereType<Map>().map(
              (e) => LogEntry.fromJson(Map<String, dynamic>.from(e)),
            ),
      );

    // 老数据/人为改坏导致 id 为空时补一个，避免列表 key 冲突
    for (var i = 0; i < _logs.length; i++) {
      if (_logs[i].id.isEmpty) {
        _logs[i] = LogEntry.fromJson({
          ..._logs[i].toJson(),
          'id': _uuid.v4(),
        });
      }
    }

    // 外观设置
    _controlOpacity = _readDouble('controlOpacity', 1.0);
    _fontSize = _readDouble('fontSize', 14.0);
    _bgOpacity = _readDouble('bgOpacity', 0.5);
    _layoutBackgroundColor =
        box.get('layoutBackgroundColor', defaultValue: Colors.black.toARGB32());
    _backgroundImage = box.get('backgroundImage');
    _useBackgroundImage =
        box.get('useBackgroundImage', defaultValue: _backgroundImage != null);
    _borderRadius = _readDouble('borderRadius', 12.0);
    _noteBgOpacity = _readDouble('noteBgOpacity', 0.5);
    _textOpacity = _readDouble('textOpacity', 1.0);
    _boardCollapsed = box.get('boardCollapsed', defaultValue: false) == true;
    _noteBgColor =
        box.get('noteBgColor', defaultValue: Colors.black.toARGB32());

    // 语言设置
    if (box.containsKey('locale')) {
      _locale = box.get('locale');
    } else {
      // 首次运行，尝试读取安装程序的语言设置 (Registry)
      _locale = _detectInstallLocale();
      box.put('locale', _locale);
    }

    // 排序设置
    _sortAscending = box.get('sortAscending', defaultValue: false);
    _isManualSort =
        box.get('isManualSort', defaultValue: false); // Load manual sort state

    // 加载分类
    _loadCategories();

    notifyListeners();
  }

  /// Hive 老版本可能把 double 存成 int，直接强转会抛类型错误
  double _readDouble(String key, double fallback) {
    final value = box.get(key);
    if (value is num) return value.toDouble();
    return fallback;
  }

  void saveLogs() {
    box.put('logs', _logs.map((e) => e.toJson()).toList());
  }

  /// 退出前把待写入的数据刷到磁盘（`box.put` 是异步的，直接 exit 可能丢最后一次修改）
  Future<void> flush() async {
    await box.flush();
  }

  LogEntry addLog(String title,
      {String? category, int? color, int? backgroundColor, DateTime? createdAt}) {
    final entry = LogEntry(
      id: _uuid.v4(),
      title: title,
      category: category ?? defaultCategory,
      color: color,
      backgroundColor: backgroundColor,
      createdAt: createdAt ?? DateTime.now(),
    );
    _logs.add(entry);
    saveLogs();
    notifyListeners();
    return entry;
  }

  void updateLog(LogEntry log) {
    final index = _logs.indexWhere((e) => e.id == log.id);
    if (index != -1) {
      _logs[index] = log;
      saveLogs();
      notifyListeners();
    }
  }

  void removeLog(String id) {
    _logs.removeWhere((e) => e.id == id);
    saveLogs();
    notifyListeners();
  }

  // ================= 全局快捷键：新建便签 =================
  int _newNoteSignal = 0;

  /// 每次请求新建便签时自增；悬浮窗监听它来打开"新增"编辑框
  int get newNoteSignal => _newNoteSignal;

  void requestNewNote() {
    _newNoteSignal++;
    notifyListeners();
  }

  // ================= 外观设置 =================
  double _controlOpacity = 1.0;
  double get controlOpacity => _controlOpacity;
  void setControlOpacity(double v) {
    _controlOpacity = v.clamp(0.1, 1.0);
    box.put('controlOpacity', _controlOpacity);
    notifyListeners();
  }

  double _fontSize = 14.0;
  double get fontSize => _fontSize;
  void setFontSize(double v) {
    _fontSize = v;
    box.put('fontSize', v);
    notifyListeners();
  }

  double _bgOpacity = 0.5;
  double get bgOpacity => _bgOpacity;
  void setBgOpacity(double v) {
    _bgOpacity = v.clamp(0.0, 1.0);
    box.put('bgOpacity', _bgOpacity);
    notifyListeners();
  }

  int _layoutBackgroundColor = Colors.black.toARGB32();
  int get layoutBackgroundColor => _layoutBackgroundColor;

  /// 背景色可能带透明度（调色板有 alpha 滑条），保留它
  Color get layoutBackgroundColorValue => Color(_layoutBackgroundColor);

  void setLayoutBackgroundColor(int v) {
    _layoutBackgroundColor = v;
    box.put('layoutBackgroundColor', v);
    notifyListeners();
  }

  String? _backgroundImage;
  String? get backgroundImage => _backgroundImage;

  /// 背景图是否真的可用（文件被删/移动时不要让 FileImage 抛异常）
  bool get hasBackgroundImage {
    final path = _backgroundImage;
    if (path == null || path.isEmpty) return false;
    return File(path).existsSync();
  }

  void setBackgroundImage(String? path) {
    _backgroundImage = path;
    box.put('backgroundImage', path);
    _useBackgroundImage = path != null;
    box.put('useBackgroundImage', _useBackgroundImage);
    notifyListeners();
  }

  void removeBackgroundImage() {
    _backgroundImage = null;
    _useBackgroundImage = false;
    box.delete('backgroundImage');
    box.put('useBackgroundImage', false);
    notifyListeners();
  }

  bool _useBackgroundImage = true;
  bool get useBackgroundImage => _useBackgroundImage;
  void setUseBackgroundImage(bool v) {
    _useBackgroundImage = v;
    box.put('useBackgroundImage', v);
    notifyListeners();
  }

  double _borderRadius = 0;
  double get borderRadius => _borderRadius;
  void setBorderRadius(double v) {
    _borderRadius = v;
    box.put('borderRadius', v);
    notifyListeners();
  }

  double _noteBgOpacity = 0.5;
  double get noteBgOpacity => _noteBgOpacity;
  void setNoteBgOpacity(double v) {
    _noteBgOpacity = v.clamp(0.0, 1.0);
    box.put('noteBgOpacity', _noteBgOpacity);
    notifyListeners();
  }

  int _noteBgColor = Colors.black.toARGB32();
  int get noteBgColor => _noteBgColor;
  void setNoteBgColor(int v) {
    _noteBgColor = v;
    box.put('noteBgColor', v);
    notifyListeners();
  }

  /// 便签文字（含标签徽标）的不透明度
  double _textOpacity = 1.0;
  double get textOpacity => _textOpacity;
  void setTextOpacity(double v) {
    _textOpacity = v.clamp(0.0, 1.0);
    box.put('textOpacity', _textOpacity);
    notifyListeners();
  }

  /// 研投看板是否收起（默认展开）
  bool _boardCollapsed = false;
  bool get boardCollapsed => _boardCollapsed;
  void setBoardCollapsed(bool v) {
    if (_boardCollapsed == v) return;
    _boardCollapsed = v;
    box.put('boardCollapsed', v);
    notifyListeners();
  }

  // ================= 窗口状态 =================
  double _windowX = 100;
  double _windowY = 100;
  double _windowWidth = AppInfo.defaultWidth;
  double _windowHeight = AppInfo.defaultHeight;

  double get windowX => _windowX;
  double get windowY => _windowY;
  double get windowWidth => _windowWidth;
  double get windowHeight => _windowHeight;

  void setWindowPosition(double x, double y) {
    _windowX = x;
    _windowY = y;
    saveWindowState();
  }

  void setWindowSize(double width, double height) {
    _windowWidth = width;
    _windowHeight = height;
    saveWindowState();
  }

  /// 一次写入四个值，拖动/缩放时只落一次盘
  void setWindowBounds(double x, double y, double width, double height) {
    _windowX = x;
    _windowY = y;
    _windowWidth = width;
    _windowHeight = height;
    saveWindowState();
  }

  void saveWindowState() {
    box.put('windowX', _windowX);
    box.put('windowY', _windowY);
    box.put('windowWidth', _windowWidth);
    box.put('windowHeight', _windowHeight);
  }

  void loadWindowState() {
    _windowX = _readDouble('windowX', 100.0);
    _windowY = _readDouble('windowY', 100.0);
    _windowWidth = _readDouble('windowWidth', AppInfo.defaultWidth);
    _windowHeight = _readDouble('windowHeight', AppInfo.defaultHeight);
  }

  /// 日志拖动排序
  void reorderLogs(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _logs.length) return;

    // The UI gives indices based on the VISIBLE list (getter logs).
    // 若当前是"按日期排序"，先把 _logs 排成屏幕上看到的样子，再应用这次移动，
    // 否则拖动结果会和肉眼看到的对不上；同时隐式切换到手动排序。
    if (!_isManualSort) {
      _isManualSort = true;
      box.put('isManualSort', true);
      _logs.sort((a, b) {
        final dateA = a.createdAt;
        final dateB = b.createdAt;
        return _sortAscending ? dateA.compareTo(dateB) : dateB.compareTo(dateA);
      });
    }

    if (newIndex > _logs.length) newIndex = _logs.length;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0) newIndex = 0;

    final item = _logs.removeAt(oldIndex);
    _logs.insert(newIndex, item);

    saveLogs();
    notifyListeners();
  }

  // ================= 分类 =================
  List<CategoryModel> _categories = [];
  List<CategoryModel> get categories => _categories;

  /// 当前"默认"标签 = 列表第一项。允许改名，但新便签必须落在**存在**的标签上，
  /// 否则会存出一个谁都不认识的标签（历史上改名"默认"就会这样）。
  String get defaultCategory =>
      _categories.isEmpty ? AppInfo.defaultCategoryName : _categories.first.name;

  CategoryModel? categoryOf(String name) {
    for (final c in _categories) {
      if (c.name == name) return c;
    }
    return null;
  }

  bool isDefaultCategory(String name) =>
      _categories.isNotEmpty && _categories.first.name == name;

  void _initCategories() {
    if (_categories.isEmpty) {
      _categories = [
        CategoryModel(
            name: AppInfo.defaultCategoryName,
            colorValue: Colors.grey.toARGB32()),
        CategoryModel(name: '工作', colorValue: Colors.blue.toARGB32()),
        CategoryModel(name: '生活', colorValue: Colors.green.toARGB32()),
        CategoryModel(name: '重要', colorValue: Colors.red.toARGB32()),
      ];
      saveCategories();
    }
  }

  /// 返回 false = 名字为空或重名，调用方负责提示
  bool addCategory(String name, int colorValue) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    if (_categories.any((c) => c.name == trimmed)) return false;
    _categories.add(CategoryModel(name: trimmed, colorValue: colorValue));
    saveCategories();
    notifyListeners();
    return true;
  }

  /// 返回 false = 名字为空或与其它标签重名（重名会让下拉框出现两个同值项，
  /// debug 下 Flutter 直接断言失败）
  bool updateCategory(String oldName, String newName, int newColorValue) {
    final index = _categories.indexWhere((c) => c.name == oldName);
    if (index == -1) return false;

    final trimmed = newName.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed != oldName && _categories.any((c) => c.name == trimmed)) {
      return false;
    }

    _categories[index] =
        CategoryModel(name: trimmed, colorValue: newColorValue);
    saveCategories();

    if (trimmed != oldName) {
      var logsChanged = false;
      for (var i = 0; i < _logs.length; i++) {
        if (_logs[i].category == oldName) {
          _logs[i] = _logs[i].copyWith(category: trimmed);
          logsChanged = true;
        }
      }
      if (logsChanged) {
        saveLogs();
      }
    }
    notifyListeners();
    return true;
  }

  /// 返回 false = 这是最后一个标签（删掉会让"新建便签"无处可去）
  bool removeCategory(String name, {bool deleteLogs = false}) {
    if (_categories.length <= 1) return false;
    final index = _categories.indexWhere((c) => c.name == name);
    if (index == -1) return false;

    final fallback = _categories
        .firstWhere((c) => c.name != name, orElse: () => _categories.first)
        .name;

    _categories.removeAt(index);
    saveCategories();

    if (deleteLogs) {
      _logs.removeWhere((log) => log.category == name);
    } else {
      for (var i = 0; i < _logs.length; i++) {
        if (_logs[i].category == name) {
          _logs[i] = _logs[i].copyWith(category: fallback);
        }
      }
    }
    _initCategories(); // 兜底：哪怕上面逻辑出错也不留空列表
    saveLogs();
    notifyListeners();
    return true;
  }

  void saveCategories() {
    box.put('categories_v2', _categories.map((e) => e.toJson()).toList());
  }

  void _loadCategories() {
    final stored = box.get('categories_v2');
    if (stored is List) {
      _categories = stored
          .whereType<Map>()
          .map((e) => CategoryModel.fromJson(Map<String, dynamic>.from(e)))
          .where((c) => c.name.isNotEmpty)
          .toList();
    } else {
      final oldCategories = box.get('categories');
      if (oldCategories is List) {
        _categories = oldCategories.map((name) {
          int color = Colors.grey.toARGB32();
          if (name.toString().contains('工作')) color = Colors.blue.toARGB32();
          if (name.toString().contains('生活')) color = Colors.green.toARGB32();
          if (name.toString().contains('重要')) color = Colors.red.toARGB32();
          return CategoryModel(name: name.toString(), colorValue: color);
        }).toList();
      }
    }
    _initCategories();
  }

  // ================= 排序 =================
  bool _sortAscending = false;
  bool get sortAscending => _sortAscending;

  bool _isManualSort = false;
  bool get isManualSort => _isManualSort;

  void toggleSortOrder() {
    // Toggling sort order re-enables Date sorting and disables Manual sort
    _isManualSort = false;
    box.put('isManualSort', false);

    _sortAscending = !_sortAscending;
    box.put('sortAscending', _sortAscending);
    notifyListeners();
  }

  List<LogEntry> get logs {
    if (_isManualSort) {
      return List.unmodifiable(_logs);
    }
    // Else return sorted copy
    final sortedList = List<LogEntry>.from(_logs);
    sortedList.sort((a, b) {
      final dateA = a.createdAt;
      final dateB = b.createdAt;
      return _sortAscending ? dateA.compareTo(dateB) : dateB.compareTo(dateA);
    });
    return sortedList;
  }

  // ================= 锁定状态 =================
  bool _locked = false;
  bool get locked => _locked;

  Future<void> setLocked(bool value) async {
    if (_locked == value) return;
    _locked = value;
    await _applyMouseIgnoring();
    // Update Tray
    await updateTrayMenu(_locked, locale: _locale);
    notifyListeners();
  }

  Future<void> toggleLocked() async {
    await setLocked(!_locked);
  }

  // ================= 智能穿透 =================
  bool _tempUnlocked = false;
  bool get tempUnlocked => _tempUnlocked;

  Future<void> setTempUnlock(bool unlock) async {
    if (_tempUnlocked == unlock) return;
    _tempUnlocked = unlock;
    if (_locked) {
      await _applyMouseIgnoring();
    }
    notifyListeners();
  }

  /// 穿透状态由 `locked && !tempUnlocked` 单点决定，避免两处各写一次
  /// `setIgnoreMouseEvents` 造成状态漂移。
  Future<void> _applyMouseIgnoring() async {
    final ignore = _locked && !_tempUnlocked;
    try {
      await windowManager.setIgnoreMouseEvents(ignore, forward: ignore);
    } catch (e) {
      debugLog('切换鼠标穿透失败: $e');
    }
  }

  // ================= 语言设置 =================
  String _locale = 'zh';
  String get locale => _locale;
  void setLocale(String v) {
    if (_locale != v) {
      _locale = v;
      box.put('locale', v);
      // 托盘菜单是 widget 树之外构建的，语言变了要主动刷一次
      updateTrayMenu(_locked, locale: v);
      notifyListeners();
    }
  }

  String _detectInstallLocale() {
    if (Platform.isWindows) {
      try {
        // Query Registry: HKCU\Software\SuspensionNote -> InstallLanguage
        final result = Process.runSync('reg', [
          'query',
          r'HKCU\Software\SuspensionNote',
          '/v',
          'InstallLanguage'
        ]);
        final output = result.stdout.toString().toLowerCase();

        if (output.contains('english')) {
          return 'en';
        } else if (output.contains('chinesesimp')) {
          return 'zh';
        }
      } catch (e) {
        debugLog('读取安装语言失败: $e');
      }
    }
    return 'zh'; // Default to Chinese if detection fails
  }
}
