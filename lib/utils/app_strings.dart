import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/log_provider.dart';

class AppStrings {
  static const Map<String, Map<String, String>> _localizedValues = {
    'title': {
      'zh': '悬浮笔记',
      'en': 'Suspension Note',
    },
    'addLog': {
      'zh': '新增日志',
      'en': 'Add Log',
    },
    'editLog': {
      'zh': '编辑日志',
      'en': 'Edit Log',
    },
    'settings': {
      'zh': '设置',
      'en': 'Settings',
    },
    'language': {
      'zh': '语言 / Language',
      'en': 'Language',
    },
    'noteFontSize': {
      'zh': '便签字号',
      'en': 'Font Size',
    },
    'noteOpacity': {
      'zh': '便签不透明度',
      'en': 'Note Opacity',
    },
    'controlOpacity': {
      'zh': '控件不透明度',
      'en': 'Control Opacity',
    },
    'bgOpacity': {
      'zh': '背景不透明度',
      'en': 'Details Opacity',
    },

    'controlSettings': {
      'zh': '控件设置',
      'en': 'Control Settings',
    },
    'noteSettings': {
      'zh': '便签设置',
      'en': 'Note Settings',
    },
    'textOpacity': {
      'zh': '文字不透明度',
      'en': 'Text Opacity',
    },
    'bgColor': {
      'zh': '背景颜色',
      'en': 'Background Color',
    },
    'bgImage': {
      'zh': '背景图片',
      'en': 'Background Image',
    },
    'useBgImage': {
      'zh': '使用背景图片',
      'en': 'Use Image',
    },
    'noImageSet': {
      'zh': '未设置',
      'en': 'None',
    },
    'manageTags': {
      'zh': '标签管理',
      'en': 'Manage Tags',
    },
    'tagName': {
      'zh': '标签名称',
      'en': 'Tag Name',
    },
    'tagColor': {
      'zh': '标签颜色',
      'en': 'Color',
    },
    'enterContent': {
      'zh': '输入内容...',
      'en': 'Enter content...',
    },
    'confirm': {
      'zh': '确认',
      'en': 'Confirm',
    },
    'cancel': {
      'zh': '取消',
      'en': 'Cancel',
    },
    'delete': {
      'zh': '删除',
      'en': 'Delete',
    },
    'add': {
      'zh': '添加',
      'en': 'Add',
    },
    'edit': {
      'zh': '修改',
      'en': 'Edit',
    },
    'addCategory': {
      'zh': '添加标签',
      'en': 'Add Tag',
    },
    'deleteTagTitle': {
      'zh': '删除标签',
      'en': 'Delete Tag',
    },
    'deleteTagConfirm': {
      'zh': '您确定要删除此标签吗？',
      'en': 'Delete this tag?',
    },
    'deleteLogConfirm': {
      'zh': '确定要删除这条日志吗？',
      'en': 'Are you sure you want to delete this log?',
    },
    'deleteAction': {
      'zh': '删除标签及日志',
      'en': 'Delete Tag & Logs',
    },
    'dissolveAction': {
      'zh': '仅移除标签',
      'en': 'Remove Tag Only',
    },
    'advancedSettings': {
      'zh': '高级设置',
      'en': 'Advanced',
    },
    // Simplified Lock Text
    'clickToLock': {
      'zh': '点击锁定', // Or simply '锁定'
      'en': 'Lock',
    },
    'unlockInTray': {
      'zh': '点击解锁', // Simplified from '去托盘解锁'
      'en': 'Unlock',
    },
    'sortOrder': {
      'zh': '排序方式',
      'en': 'Sort Order',
    },
    'oldestFirst': {
      'zh': '最早在前',
      'en': 'Oldest First',
    },
    'newestFirst': {
      'zh': '最新在前',
      'en': 'Newest First',
    },
    'chinese': {
      'zh': '中文',
      'en': 'Chinese',
    },
    'english': {
      'zh': '英文',
      'en': 'English',
    },
    'default': {
      'zh': '默认',
      'en': 'Default',
    },
    'editTag': {
      'zh': '编辑标签',
      'en': 'Edit Tag',
    },
    'hue': {
      'zh': '色相',
      'en': 'Hue',
    },
    'saturation': {
      'zh': '饱和度',
      'en': 'Saturation',
    },
    'transparency': {
      'zh': '透明度',
      'en': 'Transparency',
    },
    'reset': {
      'zh': '重置',
      'en': 'Reset',
    },
    'textColorLabel': {
      'zh': '文字',
      'en': 'Text',
    },
    'bgColorLabel': {
      'zh': '背景',
      'en': 'Bg',
    },
    'hexLabel': {
      'zh': 'HEX',
      'en': 'HEX',
    },
    'alphaLabel': {
      'zh': 'Alpha', // Or 透明度
      'en': 'Alpha',
    },
    // ===== 托盘菜单 =====
    'lockWindow': {
      'zh': '🔒 锁定窗口',
      'en': '🔒 Lock Window',
    },
    'unlockWindow': {
      'zh': '🔓 解锁窗口',
      'en': '🔓 Unlock Window',
    },
    'hideWindow': {
      'zh': '👁️ 隐藏窗口',
      'en': '👁️ Hide Window',
    },
    'showWindow': {
      'zh': '👁️ 显示窗口',
      'en': '👁️ Show Window',
    },
    'alwaysOnTop': {
      'zh': '📌 置顶窗口',
      'en': '📌 Always on Top',
    },
    'cancelAlwaysOnTop': {
      'zh': '📌 取消置顶',
      'en': '📌 Cancel Always on Top',
    },
    'resetWindowPosition': {
      'zh': '🎯 重置窗口位置',
      'en': '🎯 Reset Window Position',
    },
    'quitApp': {
      'zh': '❌ 退出程序',
      'en': '❌ Quit',
    },
    // ===== 标签/对话框提示 =====
    'tagExists': {
      'zh': '标签名已存在',
      'en': 'Tag already exists',
    },
    'tagNameEmpty': {
      'zh': '标签名不能为空',
      'en': 'Tag name cannot be empty',
    },
    'cannotRemoveLastTag': {
      'zh': '至少要保留一个标签',
      'en': 'Keep at least one tag',
    },
    'close': {
      'zh': '关闭',
      'en': 'Close',
    },
    'alreadyRunning': {
      'zh': '已经在运行',
      'en': 'Already running',
    },
    // ===== 开机自启 / 全局快捷键 =====
    'autoStart': {
      'zh': '开机自启',
      'en': 'Start on Login',
    },
    'autoStartFailed': {
      'zh': '设置开机自启失败',
      'en': 'Failed to update auto-start',
    },
    'hotkeys': {
      'zh': '全局快捷键',
      'en': 'Global Hotkeys',
    },
    'hotkeyToggleWindow': {
      'zh': '显示 / 隐藏窗口',
      'en': 'Show / Hide Window',
    },
    'hotkeyNewNote': {
      'zh': '新建便签',
      'en': 'New Note',
    },
    // ===== 界面提示 =====
    'emptyTitle': {
      'zh': '还没有便签',
      'en': 'No notes yet',
    },
    'emptySubtitle': {
      'zh': '点击下方「新增日志」，或按 Ctrl+Alt+M 记一条',
      'en': 'Tap Add Log below, or press Ctrl+Alt+M',
    },
    'lockTip': {
      'zh': '锁定后点击穿透窗口，悬停此按钮可临时解锁',
      'en': 'Lock: clicks pass through the window. Hover this button to unlock temporarily.',
    },
    'unlockTip': {
      'zh': '点击解锁',
      'en': 'Click to unlock',
    },
    'manualSort': {
      'zh': '手动排序',
      'en': 'Manual',
    },
    'sortTipManual': {
      'zh': '当前为拖动排序 · 点击恢复按日期排序',
      'en': 'Manual order · click to restore date order',
    },
    'sortTipDate': {
      'zh': '点击切换升序 / 降序',
      'en': 'Click to toggle ascending / descending',
    },
    // ===== 研投看板（观察任务 + 定时提醒） =====
    'boardTitle': {
      'zh': '研投看板',
      'en': 'Research Board',
    },
    'boardWatch': {
      'zh': '观察任务',
      'en': 'Watch Tasks',
    },
    'boardReminders': {
      'zh': '定时提醒',
      'en': 'Reminders',
    },
    'boardDirMissing': {
      'zh': '未找到研投工作台数据目录',
      'en': 'Workbench data folder not found',
    },
    'boardLoading': {
      'zh': '读取中…',
      'en': 'Loading…',
    },
    'boardEmpty': {
      'zh': '暂无任务 / 提醒',
      'en': 'No tasks or reminders',
    },
    'boardNoneDue': {
      'zh': '无到期 / 命中',
      'en': 'Nothing due',
    },
    'boardHitUnit': {
      'zh': '命中',
      'en': 'hit',
    },
    'boardRemindUnit': {
      'zh': '提醒到点',
      'en': 'due',
    },
    'boardRefresh': {
      'zh': '立即刷新',
      'en': 'Refresh now',
    },
    'boardCollapse': {
      'zh': '收起',
      'en': 'Collapse',
    },
    'boardExpand': {
      'zh': '展开',
      'en': 'Expand',
    },
    // ===== 看板编辑对话框 =====
    'save': {'zh': '保存', 'en': 'Save'},
    'newTask': {'zh': '新建观察任务', 'en': 'New Watch Task'},
    'editTask': {'zh': '编辑观察任务', 'en': 'Edit Watch Task'},
    'newReminder': {'zh': '新建定时提醒', 'en': 'New Reminder'},
    'editReminder': {'zh': '编辑定时提醒', 'en': 'Edit Reminder'},
    'resetHit': {'zh': '重置命中', 'en': 'Reset Hit'},
    'resetHitConfirm': {
      'zh': '重置后该任务不再高亮（到期类记为已确认），确定？',
      'en': 'Reset this hit? It will stop highlighting until the condition triggers again.',
    },
    'fieldTitle': {'zh': '标题', 'en': 'Title'},
    'fieldNote': {'zh': '备注', 'en': 'Note'},
    'fieldDue': {'zh': '到期日（可选，YYYY-MM-DD）', 'en': 'Due date (optional, YYYY-MM-DD)'},
    'fieldCondition': {'zh': '判定条件', 'en': 'Condition'},
    'fieldTarget': {'zh': '目标值', 'en': 'Target'},
    'fieldUnit': {'zh': '单位', 'en': 'Unit'},
    'fieldKind': {'zh': '类型', 'en': 'Kind'},
    'fieldWhen': {
      'zh': '时间（YYYY-MM-DD [HH[:MM]] 或 MM-DD）',
      'en': 'When (YYYY-MM-DD [HH[:MM]] or MM-DD)'
    },
    'fieldGranularity': {'zh': '粒度', 'en': 'Granularity'},
    'granAuto': {'zh': '自动', 'en': 'Auto'},
    'kindManual': {'zh': '手动（到期日）', 'en': 'Manual (due date)'},
    'kindValue': {'zh': '数值（阈值）', 'en': 'Value (threshold)'},
    'opLe': {'zh': '≤ 小于等于', 'en': '≤ less or equal'},
    'opGe': {'zh': '≥ 大于等于', 'en': '≥ greater or equal'},
    'opBetween': {'zh': '区间内', 'en': 'Between'},
    'opOutside': {'zh': '区间外', 'en': 'Outside'},
    'targetPairHint': {'zh': '区间写 lo,hi（如 68,72）', 'en': 'lo,hi (e.g. 68,72)'},
    'autoReadonly': {
      'zh': '自动提醒（由工作台生成，只读）',
      'en': 'Auto reminder (generated by workbench, read-only)'
    },
    'dropToCopyNote': {'zh': '松开 → 复制为便签', 'en': 'Drop to copy as a note'},
    'dropToTask': {'zh': '松开 → 复制为观察任务', 'en': 'Drop to copy as watch task'},
    'dropToReminder': {'zh': '松开 → 复制为定时提醒', 'en': 'Drop to copy as reminder'},
    'deleted': {'zh': '已删除', 'en': 'Deleted'},
    'saved': {'zh': '已保存，工作台已同步', 'en': 'Saved and synced'},
    'boardSaveFailed': {'zh': '保存失败', 'en': 'Save failed'},
    'invalidInput': {'zh': '输入不合法', 'en': 'Invalid input'},
    'fieldValue': {'zh': '当前值（可选）', 'en': 'Current value (optional)'},
    'confirmDeleteTitle': {'zh': '确认删除', 'en': 'Confirm delete'},
    'confirmDeleteMsg': {
      'zh': '确定删除这条内容吗？会同步到研投工作台，且不可恢复。',
      'en': 'Delete this item? It will be removed from the workbench too.'
    },
  };

  static String get(BuildContext context, String key) {
    try {
      final locale = context.read<LogProvider>().locale;
      return raw(key, locale);
    } catch (_) {
      return raw(key, 'zh');
    }
  }

  /// 不依赖 BuildContext 的取词（托盘菜单在 widget 树之外构建）
  static String raw(String key, String locale) {
    return _localizedValues[key]?[locale] ??
        _localizedValues[key]?['zh'] ??
        key;
  }
}
