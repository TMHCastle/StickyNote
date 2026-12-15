import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'listener/save_window_listener.dart';
import 'listener/tray_manager_helper.dart';
import 'providers/log_provider.dart';
import 'services/global_hotkeys.dart';
import 'services/single_instance.dart';
import 'utils/app_info.dart';
import 'utils/debug_log.dart';
import 'utils/window_bounds.dart';

/// 单实例锁必须活到进程结束，这里保留引用防止被回收。
SingleInstanceLock? _instanceLock;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 0. 单实例：两个进程共写一个 Hive 文件会互相覆盖
  _instanceLock = await SingleInstanceLock.acquire(AppInfo.storageDirName);
  if (!_instanceLock!.acquired) {
    // 只弹一个说明小窗，不要抢眼的全尺寸窗口
    try {
      await windowManager.ensureInitialized();
      await windowManager.waitUntilReadyToShow(
        const WindowOptions(
          size: Size(360, 170),
          center: true,
          title: AppInfo.appName,
          minimumSize: Size(320, 150),
        ),
        () async {
          await windowManager.setTitle(AppInfo.appName);
          await windowManager.show();
          await windowManager.focus();
        },
      );
    } catch (e) {
      debugLog('提示窗口初始化失败: $e');
    }
    runApp(const AlreadyRunningApp());
    return;
  }

  try {
    // 1. Hive 初始化（数据位置保持不变，避免丢用户已有便签）
    //    设置 STICKYNOTE_DATA_DIR 可指向自定义目录（便携版 / 测试沙盒用）
    final dataDir = Platform.environment['STICKYNOTE_DATA_DIR']?.trim();
    if (dataDir != null && dataDir.isNotEmpty) {
      final dir = Directory(dataDir);
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      Hive.init(dataDir);
    } else {
      await Hive.initFlutter();
    }
    await Hive.openBox('logBox');

    // Create the Single Instance of LogProvider
    final logProvider = LogProvider();
    logProvider.loadWindowState(); // 加载上次位置

    // 2. WindowManager 初始化
    await windowManager.ensureInitialized();

    // 上次的位置可能已经不在任何屏幕上（拔副屏 / 改分辨率 / 改缩放）
    final bounds = await restoreBounds(
      x: logProvider.windowX,
      y: logProvider.windowY,
      width: logProvider.windowWidth,
      height: logProvider.windowHeight,
    );

    // 设置窗口参数
    final windowOptions = WindowOptions(
      size: bounds.size,
      backgroundColor: Colors.transparent,
      title: AppInfo.appName,
      titleBarStyle: TitleBarStyle.hidden,
      alwaysOnTop: true,
      skipTaskbar: false,
      minimumSize: const Size(AppInfo.minWidth, AppInfo.minHeight),
    );

    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.setBounds(bounds);
      await windowManager.setTitle(AppInfo.appName);
      await windowManager.show();
      await windowManager.focus();
      await windowManager.setIgnoreMouseEvents(false); // 默认不穿透

      windowManager.addListener(SaveWindowListener(logProvider));
    });

    // 3. 托盘初始化（传入回调）
    await TrayManagerHelper.init(
      onToggle: () {
        // On Toggle Lock from Tray
        logProvider.toggleLocked();
      },
      onBeforeQuit: logProvider.flush,
    );

    // Initial sync of tray menu
    await updateTrayMenu(logProvider.locked, locale: logProvider.locale);

    // 全局快捷键：Ctrl+Alt+N 显示/隐藏；Ctrl+Alt+M 新建便签
    await GlobalHotkeys.register(
      onToggleWindow: toggleWindowVisibility,
      onNewNote: () async {
        await showAndFocusWindow();
        logProvider.requestNewNote();
      },
    );

    // 4. 启动 Flutter App
    runApp(
      ChangeNotifierProvider.value(
        value: logProvider, // Use the existing instance
        child: const MyApp(),
      ),
    );
  } catch (e, stack) {
    // 错误处理
    debugLog('初始化失败: $e\n$stack');
    // 走到这里时窗口可能还没显示出来 —— 先把提示窗弹出来，别让用户以为"双击没反应"
    try {
      await windowManager.ensureInitialized();
      await windowManager.waitUntilReadyToShow(
        const WindowOptions(
          size: Size(480, 260),
          center: true,
          title: AppInfo.appName,
          backgroundColor: Color(0xFF121417),
        ),
        () async {
          await windowManager.setTitle(AppInfo.appName);
          await windowManager.show();
        },
      );
    } catch (e2) {
      debugLog('显示错误提示窗口失败: $e2');
    }
    runApp(InitFailureApp(error: '$e'));
  }
}

/// 已经有一个实例在跑：给一句人话，而不是"双击没反应"。
class AlreadyRunningApp extends StatelessWidget {
  const AlreadyRunningApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: AppInfo.appName,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.info_outline, size: 40),
                const SizedBox(height: 12),
                Text('${AppInfo.appName}已经在运行'),
                const SizedBox(height: 8),
                const Text(
                  '请在系统托盘或任务栏中找到它。',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => exit(0),
                  child: const Text('关闭'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 初始化失败时不要把用户丢在空白窗口里。
class InitFailureApp extends StatelessWidget {
  const InitFailureApp({super.key, required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: AppInfo.appName,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 40),
                const SizedBox(height: 12),
                const Text('应用初始化失败'),
                const SizedBox(height: 8),
                SelectableText(
                  error,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
