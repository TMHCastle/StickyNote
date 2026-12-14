# Suspension Note / 悬浮笔记

一个常驻桌面最前的便签程序（Windows 10 / 11，64 位）。

## 功能

- 无边框悬浮窗口，始终置顶，可拖动 / 缩放，位置与大小会被记住
- 鼠标穿透锁定：锁定后点击直接穿透到下层窗口，把鼠标移到左上角解锁按钮即可临时解锁
- 系统托盘：锁定 / 显示隐藏 / 置顶 / 重置窗口位置 / 退出
- 便签：勾选完成、标签分类、文字颜色与背景色（可重置为默认）
- 外观：字号、背景不透明度、背景图片、控件不透明度、标签颜色
- 中英文界面（默认跟随安装语言）
- 数据本地持久化（Hive），重启不丢

## 运行环境

Windows 10 / 11（64 位）

## 数据与状态文件

| 内容 | 位置 |
|---|---|
| 便签数据（Hive） | `%USERPROFILE%\Documents\logbox.hive`（OneDrive 重定向时在 `OneDrive\文档`） |
| 单实例锁 | `%LOCALAPPDATA%\StickyNote\instance.lock` |

> 便签数据位置**没有改动**：老版本就在 `文档\logbox.hive`，改目录会让已有便签"消失"。
> 备份 / 迁移时直接复制这个文件即可。

## 构建

```bash
flutter pub get
flutter build windows --release
# 产物：build\windows\x64\runner\Release\
```

### 本机（D: 是 exFAT）的三个已知环境坑

1. **插件符号链接**：Flutter 构建 Windows 时要在 `windows\flutter\ephemeral\.plugin_symlinks`
   建符号链接，而 exFAT 不支持、非管理员也没有符号链接权限 → 构建直接报
   `Building with plugins requires symlink support`。
   临时办法：在 NTFS 盘上（例如 `%TEMP%`）复制一份工程构建，产物可以直接拿回来用。
2. **`flutter.bat` 的 GBK 报错**：`bin\internal\shared.bat` 每次都会跑
   `Unblock-File <ps1>`，本机该调用会输出一条 GBK 中文报错；
   而 `packages\flutter_tools\bin\tool_backend.dart` 用 `utf8.decoder` 解码子进程输出，
   遇到 GBK 字节直接抛 `FormatException: Missing extension byte`，构建以 255 退出。
   SDK 已就地改成 `const Utf8Decoder(allowMalformed: true)`（备份在
   `tool_backend.dart.bak.20261214`）—— **`flutter upgrade` 会覆盖这个修改，升级后需重新处理**。
3. 工程里 `android/ ios/ linux/ macos/ web/` 是脚手架残留，本机没有对应环境；
   Linux/macOS 目录还会额外触发上面第 1 条的符号链接失败。
   只做 Windows 版时可以删掉它们。

## 目录结构

```
lib/
├─ main.dart                  # 入口：单实例锁 → Hive → 窗口（含位置夹取）→ 托盘 → runApp
├─ app.dart                   # MaterialApp（唯一路由：悬浮窗）
├─ models/
│  ├─ log_entry.dart          # 便签模型（copyWith 支持 clearColor / clearBackgroundColor）
│  └─ category_model.dart     # 标签模型
├─ pages/
│  └─ floating_overlay.dart   # 悬浮窗：列表 + 锁按钮 + 设置/编辑弹层
├─ providers/
│  └─ log_provider.dart       # 状态与持久化（便签 / 标签 / 外观 / 窗口 / 锁定）
├─ services/
│  ├─ mouse_polling_service.dart  # 锁定穿透时的"悬停解锁"探针
│  └─ single_instance.dart        # 跨进程单实例锁
├─ listener/
│  ├─ save_window_listener.dart   # 窗口位置/大小保存（防抖 400ms）
│  └─ tray_manager_helper.dart    # 托盘图标与菜单
├─ widgets/
│  ├─ log_item_widget.dart        # 单条便签
│  ├─ log_editor_popup.dart       # 新增 / 编辑便签
│  ├─ settings_popup.dart         # 设置面板（外观 / 标签 / 高级）
│  ├─ three_bar_color_picker.dart # HSV + 透明度调色板
│  └─ custom_reorderable_listener.dart  # 长按拖动排序
└─ utils/
   ├─ app_info.dart           # 产品名、窗口默认值与下限
   ├─ app_strings.dart        # 中英文文案（含托盘菜单）
   ├─ debug_log.dart          # 统一日志（release 下不输出）
   └─ window_bounds.dart      # 还原窗口时的屏幕可见区域夹取
```

## 版本

`0.1.2`
