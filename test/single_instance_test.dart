import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:floating_log_app/services/single_instance.dart';

/// 单实例锁回归测试。
///
/// 两个实例共写同一个 Hive 文件时，后退出的一方会用内存里的旧列表覆盖
/// 另一方刚写入的内容，所以第二个实例必须抢不到锁。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('sn_lock_test');
  });

  tearDown(() async {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('同一把独占锁不能被第二个句柄拿到（底层语义）', () async {
    final path = '${root.path}${Platform.pathSeparator}instance.lock';
    final a = await File(path).open(mode: FileMode.write);
    await a.lock(FileLock.exclusive);

    final b = await File(path).open(mode: FileMode.write);
    var secondAcquired = true;
    try {
      await b.lock(FileLock.exclusive);
    } on FileSystemException {
      secondAcquired = false;
    }
    expect(secondAcquired, isFalse);

    await b.close();
    await a.close();
  });

  test('acquire：第一次成功，第二次失败，释放后可再次获得', () async {
    final first = await SingleInstanceLock.acquire('LockTest', root: root.path);
    expect(first.acquired, isTrue);

    final second = await SingleInstanceLock.acquire('LockTest', root: root.path);
    expect(second.acquired, isFalse);

    await second.release();
    await first.release();

    final third = await SingleInstanceLock.acquire('LockTest', root: root.path);
    expect(third.acquired, isTrue);
    await third.release();
  });
}
