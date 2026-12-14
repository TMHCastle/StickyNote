/// release 构建下 `print` 会被编译器裁掉，但排查"装上就不对"的问题时
/// 恰恰只有 release 能复现。这里用 `assert` 包一层：debug 下照常输出，
/// release 下仍保留代码路径（不打印），不会被 tree-shaking 掉逻辑。
void debugLog(String message) {
  assert(() {
    // ignore: avoid_print
    print(message);
    return true;
  }());
}
