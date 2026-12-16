# Suspension Note / 悬浮笔记

一个常驻桌面最前的悬浮便签程序（Windows 10 / 11，64 位）。

<p align="center">
  <img src="docs/screenshot.png" width="300" alt="主界面" />
  <img src="docs/screenshot-quickadd.png" width="300" alt="Ctrl+Alt+M 快速新建" />
  <img src="docs/screenshot-settings.png" width="300" alt="设置面板" />
</p>

## 功能

- 无边框悬浮窗口，始终置顶，可拖动 / 缩放，位置与大小会被记住
- **📡 研投看板（双向可编辑）**：悬浮窗顶部卡片，展示「研投工作台」的**观察任务**与**定时提醒**
  - 点行直接编辑 / 删除；节标题「＋」新建观察任务或定时提醒；命中任务可「重置命中」
  - 编辑**双向同步**：优先调用研投工作台 8765 的写接口（`/api/watch_tasks/put|remove|update`、`/api/reminders/save`），
    服务未运行时按同样规则直接写 `_userdata` 文件；工作台页面里的改动 15 秒内自动刷新进来
  - **跨模块拖拽联动**：把看板的任务/提醒拖到便签区 → 复制为一条独立便签；
    把便签右上角的拖拽把手（悬停出现）拖到「观察任务 / 定时提醒」节 → 复制为任务 / 提醒（均为复制，不删原件）
  - 命中行流动高亮 +「已触发」徽标；提醒按天/小时/分钟色条着色，窗口内到点高亮，过期 1 天内灰显
  - 自动提醒（分红/解禁/披露）只读；可折叠、可手动刷新，每 15 秒自动刷新
- 鼠标穿透锁定：锁定后点击直接穿透到下层窗口，把鼠标移到左上角解锁按钮即可临时解锁
- 系统托盘：锁定 / 显示隐藏 / 置顶 / 重置窗口位置 / 退出
- **全局快捷键**：`Ctrl+Alt+N` 显示/隐藏窗口，`Ctrl+Alt+M` 新建便签（任何程序在前台都生效）
- **开机自启**：设置面板一键开关（写入 `HKCU\...\Run`，无需管理员权限）
- 便签：勾选完成、标签分类、文字颜色与背景色（可重置为默认）、删除便签
- 外观：字号、便签不透明度、文字不透明度、控件不透明度、背景不透明度、背景图片
- 中英文界面（默认跟随安装语言）
- 数据本地持久化（Hive），重启不丢；单实例保护，重复启动不会互相覆盖

## 安装 / 运行

- 安装包：从 [Releases](../../releases) 下载 `StickyNote_Setup_x.y.z.exe`
- 或直接运行 `flutter build windows --release` 后的
  `build\windows\x64\runner\Release\floating_log_app.exe`

## 快捷键

| 快捷键 | 作用 |
|---|---|
| `Ctrl+Alt+N` | 显示 / 隐藏悬浮窗 |
| `Ctrl+Alt+M` | 新建便签（窗口不在前台时先叫到前面） |

## 数据与状态文件

| 内容 | 位置 |
|---|---|
| 便签数据（Hive） | `%USERPROFILE%\Documents\logbox.hive`（OneDrive 重定向时在 `OneDrive\文档`） |
| 单实例锁 | `%LOCALAPPDATA%\StickyNote\instance.lock` |
| 开机自启项 | `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` → `StickyNote` |
| 研投看板数据（只读） | `D:\量化\apps\研投工作台\_userdata\` 下的 `watch_tasks.json`、`reminders.json`、`_reminder_auto.json` |

> 便签数据位置**没有改动**：老版本就在 `文档\logbox.hive`，改目录会让已有便签"消失"。
> 备份 / 迁移时直接复制这个文件即可。
>
> 便携用法：设置环境变量 `STICKYNOTE_DATA_DIR=<目录>` 可让数据读写落在指定目录。
>
> 研投看板的数据目录可用 `STICKYNOTE_BOARD_DIR=<目录>` 覆盖（默认即上表路径）；
> 看板读写这些文件（展示 + 编辑回写工作台），不依赖 8765 daemon 是否在跑。
> 编辑保存的通道：数据目录是默认 `_userdata` 时优先走 **8765 写接口**（未起则自动回落为按
> 工作台同样规则直接写文件）；若用 `STICKYNOTE_BOARD_DIR` 指向别处（沙盒/便携），则只改那个目录，
> 不会碰真实工作台。自动提醒来自 `_reminder_auto.json`（工作台生成），看板里只读。
> 解析规则与工作台一致（细节见 `lib/services/research_board.dart` 顶部注释）：
> 提醒粒度决定标记窗口（天=前 1 天起含当天；小时=前 6 小时 +59 分宽限；分钟=前 3 小时 +30 分宽限）、
> 过期超过 1 天隐藏、最多 8 条；观察任务按 已触发 → 异常 → 运行中 → 等待中 → 暂停 排序。

## 构建

```bash
flutter pub get
flutter build windows --release
# 产物：build\windows\x64\runner\Release\
```

### 打包安装程序（Inno Setup 6）

```bat
installer\build_installer.bat
```

它调用 `flutter build windows --release`，再用 `installer\StickyNote.iss` 编译出
`dist\StickyNote_Setup_<版本>.exe`。安装脚本应用名 `Suspension Note`，
桌面快捷方式沿用 `StickyNote`，卸载时会顺手清掉开机自启项。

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
├─ main.dart                  # 入口：单实例锁 → Hive → 窗口（含位置夹取）→ 托盘 → 全局快捷键 → runApp
├─ app.dart                   # MaterialApp（唯一路由：悬浮窗）
├─ models/
│  ├─ log_entry.dart          # 便签模型（copyWith 支持 clearColor / clearBackgroundColor）
│  └─ category_model.dart     # 标签模型
├─ pages/
│  └─ floating_overlay.dart   # 悬浮窗：列表 + 锁按钮 + 设置/编辑弹层
├─ providers/
│  └─ log_provider.dart       # 状态与持久化（便签 / 标签 / 外观 / 窗口 / 锁定 / 快捷键信号）
├─ services/
│  ├─ mouse_polling_service.dart  # 锁定穿透时的"悬停解锁"探针
│  ├─ single_instance.dart        # 跨进程单实例锁
│  ├─ auto_start.dart             # 开机自启（注册表 Run 项）
│  └─ global_hotkeys.dart         # 全局快捷键（Ctrl+Alt+N / Ctrl+Alt+M）
├─ listener/
│  ├─ save_window_listener.dart   # 窗口位置/大小保存（防抖 400ms）
│  └─ tray_manager_helper.dart    # 托盘图标与菜单、显示/隐藏窗口
├─ widgets/
│  ├─ log_item_widget.dart        # 单条便签
│  ├─ log_editor_popup.dart       # 新增 / 编辑 / 删除便签
│  ├─ settings_popup.dart         # 设置面板（基本 / 标签 / 便签设置 / 控件设置）
│  ├─ three_bar_color_picker.dart # HSV + 透明度调色板
│  └─ custom_reorderable_listener.dart  # 长按拖动排序
└─ utils/
   ├─ app_info.dart           # 产品名、窗口默认值与下限
   ├─ app_strings.dart        # 中英文文案（含托盘菜单）
   ├─ debug_log.dart          # 统一日志（release 下不输出）
   └─ window_bounds.dart      # 还原窗口时的屏幕可见区域夹取

installer/
├─ StickyNote.iss             # Inno Setup 6 安装脚本
└─ build_installer.bat        # 一键：构建 release + 编译安装包
```

## 许可证

[MIT](LICENSE)

## 版本

`0.2.0`
