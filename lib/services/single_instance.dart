import 'dart:io';

import '../utils/debug_log.dart';

/// 跨进程单实例锁。
///
/// Hive 不做跨进程互斥：同时开两个实例会共写同一个 logbox.hive，
/// 后退出的一方会用自己内存里的旧列表覆盖另一方刚写入的内容。
/// 这里用 `RandomAccessFile.lock`（Windows 上落到 LockFileEx）在
/// `%LOCALAPPDATA%\StickyNote\instance.lock` 上抢独占锁，进程退出自动释放。
class SingleInstanceLock {
  SingleInstanceLock._(this._handle, {required this.acquired});

  final RandomAccessFile? _handle;

  /// true = 可以继续启动（抢到锁，或锁文件本身不可用时选择放行）。
  final bool acquired;

  /// 抢锁。**拿不到锁文件本身（权限/路径异常）时放行**，宁可多开一次，
  /// 也不要出现"双击没反应"。
  ///
  /// [root] 仅用于测试注入，默认取 `%LOCALAPPDATA%`。
  static Future<SingleInstanceLock> acquire(String name, {String? root}) async {
    File? file;
    RandomAccessFile? handle;
    try {
      final base = root ??
          Platform.environment['LOCALAPPDATA'] ??
          Platform.environment['TEMP'] ??
          Directory.systemTemp.path;
      final dir = Directory('$base${Platform.pathSeparator}$name');
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      file = File('${dir.path}${Platform.pathSeparator}instance.lock');
      handle = await file.open(mode: FileMode.write);
    } catch (e) {
      debugLog('单实例锁不可用，放行启动: $e');
      try {
        await handle?.close();
      } catch (_) {}
      return SingleInstanceLock._(null, acquired: true);
    }

    try {
      await handle.lock(FileLock.exclusive);
      return SingleInstanceLock._(handle, acquired: true);
    } catch (e) {
      // 只有"被其它进程占着"（共享冲突 32 / 锁冲突 33）才算已有实例；
      // 其它异常（文件系统不支持文件锁等）放行启动，避免程序直接打不开。
      final code = e is FileSystemException ? e.osError?.errorCode : null;
      final contended = code == 32 || code == 33;
      if (!contended) {
        debugLog('单实例锁异常，放行启动: $e');
      }
      try {
        await handle.close();
      } catch (_) {}
      return SingleInstanceLock._(null, acquired: !contended);
    }
  }

  Future<void> release() async {
    try {
      await _handle?.close();
    } catch (_) {}
  }
}
