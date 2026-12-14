/// 应用级常量：产品名、窗口默认值与下限。
///
/// 这些值同时被主窗口、托盘与设置面板引用，集中在一处避免各写一份。
class AppInfo {
  AppInfo._();

  /// 产品名（窗口标题 / 托盘提示 / 单实例提示）
  static const String appName = '悬浮笔记';
  static const String appNameEn = 'Suspension Note';

  /// 默认窗口尺寸
  static const double defaultWidth = 400;
  static const double defaultHeight = 600;

  /// 窗口最小尺寸。
  /// 宽度下限必须 ≥ 设置面板可用宽度（面板左右各留 16），否则面板会被裁掉。
  static const double minWidth = 340;
  static const double minHeight = 320;

  /// 单实例锁 / 本地状态目录名（放在 %LOCALAPPDATA% 下）
  static const String storageDirName = 'StickyNote';

  /// 默认标签名（"默认"标签允许改名，但新建便签要落在**当前**默认标签上，
  /// 见 [LogProvider.defaultCategory]）
  static const String defaultCategoryName = '默认';
}
