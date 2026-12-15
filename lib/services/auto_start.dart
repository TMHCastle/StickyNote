import 'dart:io';

import '../utils/debug_log.dart';

/// 开机自启（Windows 登录时自动启动）。
///
/// 直接读写 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`：
/// 不需要管理员权限、不需要第三方依赖，卸载/关闭时删除同一个值即可。
class AutoStart {
  AutoStart._();

  static const String _runKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const String _valueName = 'StickyNote';

  /// 当前可执行文件路径（自启项永远指向"正在运行的这个 exe"）
  static String get executablePath => Platform.resolvedExecutable;

  /// 是否已经开启（值存在**且**指向当前 exe）。
  static Future<bool> isEnabled() async {
    if (!Platform.isWindows) return false;
    try {
      final r = await Process.run('reg', ['query', _runKey, '/v', _valueName]);
      if (r.exitCode != 0) return false;
      final out = r.stdout.toString().toLowerCase();
      // reg query 输出形如:  StickyNote    REG_SZ    "D:\...\floating_log_app.exe"
      return out.contains(executablePath.toLowerCase());
    } catch (e) {
      debugLog('[AutoStart] 读取失败: $e');
      return false;
    }
  }

  /// 开启/关闭。返回是否成功（失败时调用方负责提示用户）。
  static Future<bool> setEnabled(bool enabled) async {
    if (!Platform.isWindows) return false;
    try {
      final ProcessResult r;
      if (enabled) {
        // 值里带引号，路径含空格时 Windows 也能正确解析
        r = await Process.run('reg', [
          'add',
          _runKey,
          '/v',
          _valueName,
          '/t',
          'REG_SZ',
          '/d',
          '"$executablePath"',
          '/f',
        ]);
      } else {
        r = await Process.run('reg', [
          'delete',
          _runKey,
          '/v',
          _valueName,
          '/f',
        ]);
        if (r.exitCode != 0) {
          // 删除失败可能只是"值本来就不存在"（例如被手动清掉了）——
          // 查一下确认，确实没有就算关闭成功，别误报失败。
          final q = await Process.run('reg', ['query', _runKey, '/v', _valueName]);
          return q.exitCode != 0;
        }
      }
      return r.exitCode == 0;
    } catch (e) {
      debugLog('[AutoStart] 写入失败: $e');
      return false;
    }
  }
}
