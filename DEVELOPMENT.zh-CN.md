# 构建与扩展 LumaLeaf Viewer

简体中文 · [English](DEVELOPMENT.md) · [Viewer](README.zh-CN.md)

本文描述单画布这一代 LumaLeaf Viewer。设计理由与面向用户的边界见[设计说明](docs/DESIGN.zh-CN.md)与 [README](README.zh-CN.md)。

## 快速开始

环境：Windows x64、Flutter 3.41.8 stable（Dart 3.11.5）、Visual Studio 2022（安装“使用 C++ 的桌面开发”工作负载），以及仓库中位于 `third_party/quirewise/quirewise_image_sdk.dll` 的 SDK DLL。

```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build windows --release
```

输出位于 `build\windows\x64\runner\Release\lumaleaf_viewer.exe`；分发/复制时请带上整个 Release 目录（`data` 文件夹和 exe 旁全部 DLL）。构建不会下载原生代码；runner 会把随附的 Quirewise DLL 复制到 `data\`。Flutter 命令需要联网解析包，但构建后的应用不使用网络。

可以把一个或多个本地路径传给可执行文件来测试直接打开；不带参数则显示极简空态。用户偏好来自隔离的 Windows 用户配置（`%APPDATA%\LumaLeaf\Viewer`）；如果你不想动自己的偏好，做启动冒烟时请把 `APPDATA` 指向临时目录。

## 仓库导览

| 路径 | 职责 |
|---|---|
| `lib/main.dart` | 初始化绑定；读取初始偏好/CLI 路径；在 `runApp` 前启动 `IsolateBrowserEngine`；配置 `window_manager` 隐藏标题栏、1280 × 820 初始 / 900 × 600 最小窗口并显示/聚焦。 |
| `lib/src/app.dart` | 根 `StatefulWidget`；持有偏好存储快照、主题选择，把浏览/编辑/提供器依赖与选择器回调传给 `ViewerScreen`。 |
| `lib/src/persistence.dart` | `ViewerPreferences`、`PreferencesStore`、`FilePreferencesStore`、`MemoryPreferencesStore`；串行最新修订的原子保存；旧 `state.json` 仅首次 `dark` 回退。 |
| `lib/src/browser/viewer_sequence.dart` | 不可变图片序列：单路径可选目录范围、显式多选固定顺序、工程/固定范围、保留当前索引。 |
| `lib/src/browser/directory_scope.dart` | 大小写不敏感自然文件名/路径排序；栅格候选后缀判断；`DirectoryAccessPolicy` / `LocalOnlyDirectoryPolicy`；`LocalDirectoryNeighborSource` 同目录列表与预取资格。 |
| `lib/src/browser/browser_session.dart` | 当前图 + 序列 + 有界解码图片缓存 + 可选预取协调；待定索引、已提交帧/索引/元数据、最新请求令牌、跳过/重试提示、worker 生命周期与资源释放。 |
| `lib/src/browser/image_cache.dart` | `BrowserImageRecord`（路径、`ui.Image`、快照、字节估计）与同时受字节预算/项数限制的 LRU；通过 `ImmutableBuffer` / `ImageDescriptor.raw` 把 RGBA 解码为 `ui.Image`。 |
| `lib/src/browser/thumbnail_controller.dart` | `ThumbnailProvider` 适配；惰性注册已挂载图块；当前优先的微任务合批；默认 32 MiB / 128 项 LRU；区分收起停止 worker 与重置/释放。 |
| `lib/src/engine/browser_engine.dart` | worker 协议 wire 类型（`BrowserFrameData`、帧解码辅助）、`BrowserEngine` 与预取监听接口。 |
| `lib/src/engine/browser_service.dart` / `browser_worker.dart` | Isolate 客户端与原生 worker。一个可复用 runtime；每张图解码后立即关闭工程/快照；latest-wins 请求；显式路径/SDK 错误；关闭/终止超时。 |
| `lib/src/engine/thumbnail_provider.dart` | 使用真实 SDK 的本地缩略图 worker；缩小到指定最大边；返回紧凑 RGBA/不透明度元数据；显式关闭。 |
| `lib/src/engine/viewer_worker.dart` / `real_engine.dart` | 独立编辑会话原生 worker 与 FFI 后端（`IsolateViewerBackend`、`ViewerDocument` 操作）。同一个真实 SDK，与浏览隔离。 |
| `lib/src/state/canvas_controller.dart` | 物理像素缩放与视口状态：适应/不放大、DPI 感知的实际 100%、逻辑视图、归一化中心、指针锚定缩放、平移限制、四分之一转、保存视图、对数滑块映射。 |
| `lib/src/state/edit_session.dart` | 按需 `EditSession.pending`：原生文档生命周期、`ViewerDocument` 操作、显示的 `ui.Image`、原图对比缓存、脏深度、导出安全（`exportTo`）。 |
| `lib/src/state/crop_geometry.dart` | 裁剪矩形初始内缩、手柄/命中测试、限制与编辑覆盖层用到的视口到源坐标映射。 |
| `lib/src/ui/viewer_screen.dart` | 协调：浏览会话监听、键盘/焦点/Esc 层、固定/自动/专注/缩略图布局、外壳回调、对话框、提示、编辑模式/确认/导出流程、原生窗口动作与关闭。 |
| `lib/src/ui/viewer_chrome.dart` | 顶部栏、底栏、编辑工具栏、空态画布、拖放覆盖层、提示；导出控件与 `ViewerChromeMode`。 |
| `lib/src/ui/image_canvas.dart` | 指针/手势状态机（平移、滚轮、双击、边缘热区、裁剪手柄拖动），底板/衬底/棋盘/图片/裁剪辅助线绘制，并裁剪在画布内；布局后同步视口/DPI。 |
| `lib/src/ui/thumbnail_strip.dart` | 惰性横向缩略图条；图块注册/注销；当前项可见；透明缩略图局部棋盘。 |
| `lib/src/ui/dialogs.dart` | 导出格式、尺寸输入/校验、自定义缩放、设置、属性、快捷键表、未导出编辑确认；对话框外壳与输入装饰。 |
| `lib/src/ui/viewer_theme.dart` / `viewer_widgets.dart` | Ink/aurora token、浅/深主题、焦点/按下基础控件、对话框外壳辅助。 |
| `lib/src/perf_trace.dart` | 可选本地发布验证计时日志，只有设置 `LUMALEAF_VIEWER_PERF_LOG` 才启用。没有遥测。 |
| `windows/installer/` | Inno Setup 脚本 `viewer.iss`、固定校验的编译器引导 `build.ps1`、静态契约 `verify_template.py`、隔离关联测试 `test-association.ps1`、生命周期测试 `test.ps1` 与安装标记。 |
| `windows/runner/resources/` / `docs/brand/` | 内嵌应用图标（`app_icon.ico`）；通用 IMG 回退与四枚按格式区分的文档图标（`image_document*.ico`/`.svg`）；应用身份矢量源（`viewer-icon.svg`）；渲染母版与深浅底尺寸对照表。 |
| `tools/make_icon.py` / `tools/package_windows.ps1` | 开发者图标渲染/导出工具（Pillow 加 ImageMagick 或 Chromium 内核浏览器）与共用的便携 ZIP、安装器、校验值打包脚本。 |
| `test/` | 真实 SDK 集成测试与确定性的 fake worker widget/单元测试。见[测试](#测试与验证范围)。 |

旧首页、标签控制器、常驻编辑侧栏与 `chrome.dart` 已随重构删除。这一代没有最近文件或标签恢复的状态/UI 路径，也不迁移或显示旧最近记录。

## 一张图片如何到达屏幕

1. `ViewerScreen` 用注入的 `BrowserEngine`、邻居来源、可选预取工厂与图片预算创建 `BrowserSession`。初始路径在 `initState` 打开；空启动只显示空态。
2. `BrowserSession.openPaths` 立即调用 `engine.decodeLatest`。返回帧含有真实 worker 的元数据、诊断与 RGBA 字节；`decodeRgbaToImage` 通过 Flutter 原始图像描述符把它转为 `ui.Image`。只有首帧解码、提交并挂到画布之后，会话才对**单张普通栅格**启动可选本地邻居列表。显式选择保持不变；工程不自动扩展。
3. 屏幕监听器是消费已提交帧的唯一位置：它恢复该组内存中的 `StoredView`/临时四分之一转，否则适应，调用 `ImageCanvas` 控制器，并一起更新标题/尺寸/序号。它绝不显示中间帧或未提交目标的数量。
4. `ImageCanvas` 布局后把逻辑尺寸与 `MediaQuery.devicePixelRatio` 告诉控制器。控制器以物理显示像素每源像素保存 zoom；`imageRect` 吸附到物理像素。绘制器先画中性底板，再只在透明图片矩形内画棋盘/衬底，再按四分之一转归一化与合适的最近/平滑采样绘制图片。绘制器包在 `ClipRect` 中，外层 `Stack` 也硬边裁剪，所以放大图片绝不会画到顶部栏、底栏或缩略图条上。
5. 导航请求更新待定索引与令牌。`IsolateBrowserEngine.decodeLatest` 会以 `null` 完成旧的客户端等待；worker 请求邮箱只保留最新的排队解码。过时结果不提交，其工程/快照在 `finally` 关闭。已在执行的原生解码可以完成，结果之后可能被丢弃。生产浏览 worker 不接收预取任务。
6. 可选预取 worker（`BrowserSession.spawnPrefetchEngine` 提供的另一个 `IsolateBrowserEngine`）在 180 ms 防抖后最多接收紧邻的前后各一张安全栅格目标。返回的 RGBA 在主 isolate 转为 `ui.Image` 并放入同一有界 LRU。切换组/请求代次会发送空目标并忽略迟到结果。这是性能取舍，不是正确性的前提；没有注入工厂时 `prefetchEnabled` 默认 false。
7. 释放/关闭时使待定令牌失效，释放当前与缓存 `ui.Image`，清空排队目标，并在超时内等待/终止 worker。`BrowserSession` 不保留打开的原生工程；可复用 runtime 只是优化。

### 画布几何与交互

`ZoomCanvasController` 除 `dart:ui` 尺寸外不依赖界面框架。适应不超过 100%，没有人为 padding。`zoom` 是物理显示像素比例；`logicalScale = zoom / dpr`；`actualSize` 设物理 1.0。`viewportToImage`/源坐标用归一化视口中心单位保存，所以大小变化或跨 DPI 时会在合适情形保留指针下源点。放大后平移受边界约束，使图片能覆盖视口；适应画布不平移。`ImageCanvas` 持有指针跟踪，并通过 `canvas.imageRect.size / sourceSize` 把裁剪位移映射到源像素，因此裁剪跟随显示图片，而不是固定逻辑百分比。

键盘处理在 `ViewerScreen` 且优先级明确：文本输入忽略单键快捷键；聚焦的滑块保留方向键/Home/End 用于缩放，Esc 才释放；菜单/对话框拥有输入；之后应用查看快捷键。`Esc` 分层：取消裁剪 → 退出原图对比 → 收浮层/退出专注/隐藏边缘提示 → 回到适应；在适合的时候再退出编辑或弹出未保存确认。滑块拖动只在手势来自指针时吸附 100%，键盘步进不会意外吸附。

### 查看与编辑分离

查看 worker 只解码/渲染 RGBA 与元数据。进入编辑才创建 `EditSession.pending`，其原生后端按需打开独立 `ViewerDocument`。只有编辑首帧解码后才挂上编辑显示 `ui.Image`；加载中保留上一张查看图片并显示小状态提示。每次编辑读取当前文档/快照、调用真实 SDK 操作、解码返回帧，只有成功时才替换显示图片并增加编辑深度。失败会抛给工具栏包装层显示提示并保留旧画面。

`EditSession` 持有撤销/脏深度与原图对比缓存。`toggleOriginal` 解码一次不可变原图，按原像素尺寸展示，同时保留编辑文档；离开对比或编辑会恢复编辑帧。工程图层 UI 来自真实快照实例的绘制顺序；复制按 SDK 共享资源语义追加到右侧，灰度只作用于选中实例。旧的常驻侧栏刻意移除。

`exportTo(format, target)` 先通过 SDK 编码。它用 `isSameFilePath` 拒绝与打开源相同的目标，必要时创建父目录，并使用 `File('${target.path}.$pid.lumaleaf.tmp')`、`writeAsBytes(..., flush: true)` 再 `rename`。成功后记录已保存深度并返回规范化路径；失败时尽可能移除自己的临时文件、记录错误并重新抛出，不丢弃内存文档。屏幕把成功视为“已另存副本”，提示并回到未修改原件的查看画面；取消/失败留在编辑。带未保存工作的关闭/丢弃由确认对话框守护；`close()`/`dispose()` 幂等地释放原生文档与 `ui.Image`。原生调用无法中断，忙碌控件等待而不是假装取消。

### 原生编辑 worker

编辑 worker 一次只对一份文档句柄接受操作：open/close、rotate、crop、scale、grayscale、duplicate、undo、原始 RGBA、encode 与诊断。错误以稳定的 kind/code/detail/operation/message 编码并转成 `ViewerException`；FFI 布局/ABI 身份由上游绑定检查，始终使用显式库路径。`ViewerDocument` 快照是 SDK 的不可变视图；查看或另存副本都不改原件。`IsolateViewerBackend` 暴露 open 与 dispose；`BrowserEngine`/`ThumbnailProvider` 各自有显式关闭的 worker。不要把浏览与编辑文档合并为一个长期句柄：按需创建编辑、隔离生命周期是刻意设计。

## 本地状态

正常偏好只写 `%APPDATA%\LumaLeaf\Viewer\preferences.json`。`FilePreferencesStore` 使用串行“最新修订胜出”的保存队列与同目录临时文件改名。字段是 `version`、`dark`、`bottomBar`（`pinned`/`auto`）与 `backdrop`（`checker`/`white`/`black`）。不保存文件路径、最近条目、尺寸或缩略图。存储支持同步读取、`save` 与测试内存注入。

当新偏好文件不存在时，存储可能只读取旧 `state.json` 的 `dark` 作为首次运行回退；它从不写入、删除或迁移旧文件，不把 `recents` 读进 UI 状态，新偏好文件存在后不再读取旧文件。偏好缺失或损坏会回退默认值（浅色、固定底栏、棋盘格）。widget 测试使用 `MemoryPreferencesStore`。用户可在关闭 Viewer 后删除偏好文件来重置；旧记录由用户自行删除，不影响图片。

## 测试与验证范围

所有测试通过 `flutter test` 运行，不需要联网。真实引擎测试通过 `LUMALEAF_VIEWER_QWI_LIBRARY` 或默认 `third_party/quirewise/quirewise_image_sdk.dll` 路径加载随附 DLL。fake worker 只在 UI/单元测试的 isolate 边界替代，仍产生真实 RGBA 并由 Flutter 解成实际 `ui.Image`；生产没有另一套解码器。

| 测试区域/文件 | 覆盖内容 |
|---|---|
| `test/canvas_controller_test.dart` | 适应/不放大、物理缩放/DPI 几何、指针锚定缩放与限制、平移边界、四分之一转、保存视图恢复、对数滑块/吸附。 |
| `test/hidpi_pixel_test.dart` | DPR 1、1.25、1.5、1.75、2 的端到端 RepaintBoundary 像素验证：实际像素到物理像素一一对应；DPR1.5 下临时 90° 旋转的像素映射。 |
| `test/persistence_test.dart` | 默认值、无 recents 的字段往返、串行最新胜出保存、旧 `state.json` 字节不动、损坏回退、内存 store。 |
| `test/canvas_interaction_test.dart` | 真实指针/滚轮事件：滚轮锚点、左键/Space/中键平移、双击实际/适应；边缘箭头依赖悬停/超时、整条热区点击、拖动不误翻；侧键；**放大图片被裁剪在画布内、顶栏/底栏保持外壳颜色的像素回归**。 |
| `test/ui_shell_test.dart` / `ui_zoom_test.dart` | 单画布空/查看流程、首帧后才解析目录、显式顺序、惰性缩略图条与选中导航、坏目标保留/跳过、自动隐藏/专注/Esc 层、偏好/主题/衬底、900 × 600、快捷键表、适应/实际/缩放预设/自定义/校验、滑块键盘焦点。 |
| `test/ui_edit_test.dart` / `widget_smoke_test.dart` | 查看不创建编辑工程；显式进入后的真实旋转/撤销/对比/脏确认；裁剪拖动精确整数应用/取消/Esc；尺寸对话框校验与有理数应用；工程图层选择/复制共享/灰度；透明 JPEG 禁用；另存取消/冲突/成功原子路径；编辑打开失败恢复；最小宽度下空态/初始/失败状态。 |
| `test/browser_session_test.dart` / `thumbnail_controller_test.dart` | 立即首帧、固定选择、latest-wins、失败遍历、旧帧保留/重试、LRU 命中不重解码、释放/dispose、独立预取引擎、缩略图合批/淘汰/重载/worker 关闭。 |
| `test/directory_scope_test.dart` | 自然排序、栅格候选规则、云目录/UNC 拒绝与真实临时目录、工程不扩展、序列不变量。 |
| `test/crop_geometry_test.dart` / `models_test.dart` | 裁剪手柄/限制/映射；尺寸、缩放/字节格式化、路径/快照/诊断 wire 映射、异常消息。 |
| `test/real_engine_test.dart` | **真实 DLL + worker：** ABI1/版本0.2.0/SHA/19 能力；透明 PNG、灰度重绑定、撤销、JPEG 透明度拒绝、EXIF 只诊断不应用、旋转/缩放/裁剪/撤销、PNG/JPEG/QWIR/QWB 往返、复制共享资源保存、不支持动画/16 位输入、关闭语义。 |
| `test/real_browser_test.dart` | **真实浏览/缩略图 worker：** 样张元数据、真实临时目录自然序列与按需邻居、无效目标保留旧帧、QWIR 显式工程、EXIF 报告但不应用、有界缩略图 RGBA + 解码 `ui.Image`、真实编辑旋转与源字节保持。 |
| `test/support/` | 确定性 fake 引擎/文档/邻居/缩略图提供器与 widget harness。Fake 只供测试；harness 用 `tester.runAsync` 推进真实异步片段，挂根 RepaintBoundary 供像素断言，不写用户偏好。 |

添加需要真实 codec/文件工作的 widget 测试时请记住 `testWidgets` 使用 fake async：`RepaintBoundary.toImage`/真实 IO 放进 `tester.runAsync`，或使用同步临时目录清理；适当时用 `createTempSync`。不要在 fake async 测试体中 `await File.exists()` 只为了断言输出；导出已用真实异步推进后再用 `existsSync`/`lengthSync`。持久计时器（提示、边缘隐藏、预取防抖）必须由 widget/会话生命周期取消。

## Windows 外壳说明

- `main.dart` 用 `window_manager` 的 `TitleBarStyle.hidden`；`ViewerTopBar` 自绘应用窗口控件并调用原生窗口动作。标题背景处理拖动、双击最大化/还原与弹出系统菜单，上方按钮不抢这些手势。客户区内薄薄一圈 `_ResizeHandle` 叠层调用原生边缘缩放；原生边框也保留正常 Windows 缩放。
- `windows/runner/main.cpp` 以“LumaLeaf Viewer”创建 1280 × 820 原生窗口。Flutter 侧配置同样初始尺寸、900 × 600 最小、居中、隐藏标题栏及匹配外壳的背景色。`ViewerScreen` 是 `WindowListener`；`setPreventClose(true)` 把关闭请求交给未导出确认，允许关闭后再释放阻止标志。最大化/取消最大化/还原事件更新窗口按钮字形。
- F11 是**应用内专注**（Flutter 外壳自己隐藏/覆盖控件），不切换系统独占全屏窗口样式。自动隐藏底栏在指针接近下沿或键盘遍历时作为叠层出现，不改变画布大小。
- 主窗口使用设计的 aurora-teal Viewer 图标与来自 `windows/runner/Runner.rc` 的产品元数据；`IDI_APP_ICON` 为 101，`IDI_IMAGE_DOCUMENT` 为通用旧版 IMG 回退 102，`IDI_IMAGE_DOCUMENT_PNG`/`_JPG`/`_QWIR`/`_QWB` 为 103–106（各格式 ProgID 的 `DefaultIcon` 选用对应内嵌图标）。版本值来自 `pubspec.yaml`（`0.1.2`）。原生引擎由 CMake/安装步骤随附；见下一节。目前只配置 Windows；Dart 状态/画布单元可在其他宿主测试，但外壳、选择器、拖放、安装器与打包按 Windows 接线。

## 原生引擎与 DLL

随附的 `third_party/quirewise/quirewise_image_sdk.dll` 是自包含 Windows x64 DLL（SHA-256 `899bc5a42026c41ad1cf22369bb615d515fc2967b11f1d8cb6c10b05199c986d`，仅导入 `KERNEL32.dll` 与 `msvcrt.dll`）。`QuirewiseImageRuntime.load` 校验 SHA-256 并在属性对话框显示它；测试断言 ABI 1、版本 0.2.0 与 19 项能力。准确的上游固定修订、构建工具链、CMake 选项与注意事项在 [third_party/quirewise/UPSTREAM.md](third_party/quirewise/UPSTREAM.md)。

要在 Windows 上使用 PATH 中的 MinGW-w64、CMake、Ninja 与 Git 从源码重建：

```powershell
./tools/build_engine.ps1
```

脚本把固定 Quirewise 提交取到 `%TEMP%` 下的临时目录，构建 AV1/HEVC/HEIF provider 包，以源码内超级构建方式构建含 Image、Pixel、IR 与 codec 的共享 SDK 目标，安装后把 DLL 复制到 `third_party\quirewise\`。可用 `-WorkDir`、`-OutputDir`、`-Jobs` 与 `-Force`；不修改上游源码。Release 构建使用随附 DLL，不下载也不编译原生代码。

在 `quirewise-image-sdk` 克隆中，上游 CLI 与示例可针对同一 DLL 运行：

```powershell
dart pub get
# 在 examples/dart 中，使用 Viewer 随附 DLL 路径：
dart run bin/qwi_editor.dart --lib "C:\path\to\lumaleaf-viewer\third_party\quirewise\quirewise_image_sdk.dll" capabilities
dart run bin/qwi_editor.dart --lib "C:\path\to\lumaleaf-viewer\third_party\quirewise\quirewise_image_sdk.dll" demo
```

SDK 的 `examples/dart` 是 CLI，不提供 Viewer 的 worker 生命周期、DPI 几何、惰性缩略图/预取或编辑会话 UI；这些由本仓库实现并见上文。

## 发布验证与可选计时日志

本地性能验证可在启动 Release 前把 `LUMALEAF_VIEWER_PERF_LOG` 设为可写文件。`PerfTrace` 每个生命周期事件追加一条 JSON（main 进入、引擎就绪、screen 初始化、首帧/后续提交、首次实际绘制、编辑打开/就绪/退出、组关闭、导航请求）。帧记录包含 basename、尺寸、编码字节数及是否首帧；记录只在本地，绝不上传。普通运行不设置该变量即可。可选本地追踪也见[隐私说明](PRIVACY.zh-CN.md)。

视觉验证应使用实际 Release 客户区，在关心的尺寸/缩放下检查窗口内容，并结合高 DPI 像素测试；旧首页/标签/侧栏一代的预览图不是新布局的有效证据。README 截图是使用公开样张的有意审阅 demo 截图，更新时应与相应文档修改一起人工核对，不应由测试直接写入仓库。仅用于重新生成公开演示素材的 `tools/make_demo_images.py`（Pillow/NumPy）仍是开发者工具；它不证明界面行为也不写用户数据。测试只引用 `test/fixtures` 与 `docs/samples` 下的样张。

## Windows x64 发行打包

`flutter build windows --release` 在 `build\windows\x64\runner\Release\` 生成完整便携应用。自 v0.1.1 起，发行页从同一载荷发布两种资产：按用户安装程序与便携 ZIP。便携 ZIP 的顶层文件夹原样包含 Release 内容（exe、含 AOT `app.so`、Flutter 资产、`NOTICE`、`LICENSE`、Quirewise DLL 与 `data\licenses\quirewise\` 的 `data\`，以及 exe 旁的插件/运行时 DLL）。`SHA256SUMS.txt` 覆盖两个下载文件；校验值只用于完整性核对，不等于代码签名。二进制尚未签名，也没有自动更新器。便携用户升级时替换解压后的程序文件夹；安装版用户在新版上再次运行安装程序。用户图片与 `%APPDATA%` 偏好都不在上述位置内。

`tools/package_windows.ps1` 实现该约定，供本地打包、CI 与发行草稿工作流共用。自 v0.1.1 起还需传入已构建安装器，使两个文件都进入归档集与 `SHA256SUMS.txt`：

```powershell
flutter build windows --release
./windows/installer/build.ps1 -Version v0.1.2 -SourceDir 'build\windows\x64\runner\Release' -OutputDir 'dist'
./tools/package_windows.ps1 -PayloadDir 'build\windows\x64\runner\Release' -OutputDir 'dist' -InstallerPath 'dist\LumaLeaf-Viewer-v0.1.2-windows-x64-setup.exe'
```

它从 `pubspec.yaml` 读取版本，拒绝缺少 exe、AOT `app.so`、Quirewise DLL、SDK 许可或 Flutter 声明的载荷，也拒绝 `.pdb`、`.log`、`.zip`、本地状态、安装标记或 `.agent` 文件；生成 `dist\LumaLeaf-Viewer-v<version>-windows-x64-portable.zip`，校验可选安装器文件名并把两个 SHA-256 行写入 `dist\SHA256SUMS.txt`，存在 `GITHUB_OUTPUT` 时输出步骤结果。

### 按用户安装器与图片文件关联

`windows/installer/viewer.iss` 沿用 Reader 的安装器模式：用固定并经校验的编译器编译 Inno Setup 6.7.4；`PrivilegesRequired=lowest`、x64 兼容、Windows 10+、默认安装到 `%LOCALAPPDATA%\Programs\LumaLeaf Viewer`、英文与简体中文提示、开始菜单快捷方式、可选桌面快捷方式以及默认勾选的 `openwith` 任务。构建命令：

```powershell
./windows/installer/build.ps1 -Version v0.1.2 -SourceDir 'build\windows\x64\runner\Release' -OutputDir 'dist'
```

安装 EXE、安装后的 Viewer exe、卸载程序与程序图标尚未签名；测试安装使用同一二进制契约而不改动真实默认应用。编译器在构建前校验 Release exe 的 `ProductVersion` 等于请求的数字版本。生成的安装器为 `dist\LumaLeaf-Viewer-v<version>-windows-x64-setup.exe`；`-TestBuild -TestAppId ... -TestTag ...` 生成不带快捷方式/启动入口、使用自定义 AppId 与临时注册根目录的测试安装器。

可选的 `openwith` 任务为 `lib/src/browser/directory_scope.dart` 中 `isSupportedOpenExtension` 所列五个扩展（`.png`、`.jpg`、`.jpeg`、`.qwir`、`.qwb`）各注册一个按格式区分的 ProgID：`.png` → `LumaLeaf.Viewer.PNG`（`-103`），`.jpg`/`.jpeg` → `LumaLeaf.Viewer.JPEG`（`-104`），`.qwir` → `LumaLeaf.Viewer.QWIR`（`-105`），`.qwb` → `LumaLeaf.Viewer.QWB`（`-106`）。每个 ProgID 都有带引号的 `"%1"` 打开命令、友好类型名称和各自的内嵌文档图标；同一映射写入每个扩展的 `HKCU\Software\Classes\<ext>\OpenWithProgids`，以及 `RegisteredApplications\LumaLeaf Viewer` → `Software\LumaLeaf\Viewer\Capabilities` 的 `FileAssociations`。旧的 `LumaLeaf.Viewer.Image` ProgID 继续以 `-102` 通用 IMG 图标注册，使 v0.1.1 下已选的默认应用继续可用；仅当此安装仍拥有注册时，升级会从五个 `OpenWithProgids` 列表中移除旧值，不再把它作为候选提供。它从不写扩展名默认值、`Explorer\FileExts\…\UserChoice` 或其他应用的 ProgID。完成页的 `ms-settings:defaultapps` 链接默认不勾选，只在安装后显示，静默安装跳过。卸载或取消任务重装时，只有 `Capabilities\InstallPath` 仍等于自身安装目录才移除 Viewer 自己的注册；位于别处的新副本与第三方“打开方式”值会保留。完整注册表表见[隐私说明](PRIVACY.zh-CN.md)。

打包前验证：

```powershell
python windows/installer/verify_template.py
./windows/installer/test-association.ps1 -SourceDir 'build\windows\x64\runner\Release' -Version 0.1.2
./windows/installer/test.ps1 -OldSourceDir '<older release payload>' -NewSourceDir 'build\windows\x64\runner\Release'
```

`verify_template.py` 检查隔离/生产注册根、逐格式的精确注册契约（友好名称、带引号的命令、互不相同的图标资源、OpenWithProgids 与 FileAssociations 映射）、旧 ProgID 保留但不再作为候选、每个 ICO 的帧尺寸与已批准的辅助色渐变、可选且静默安全的完成页链接、所有权感知清理与拒绝降级。`test-association.ps1` 在一次性 `HKCU\Software\LumaLeaf\ViewerIsolatedTest` 根目录下安装隔离测试构建，验证接管预置的 v0.1.1 注册（移除旧候选、保留旧 ProgID 与第三方值）、全新逐格式注册、升级所有权交接、旧副本卸载、撤销注册、恢复、全新安装与卸载，并保留第三方值与真实关联状态。`test.ps1` 验证安装、静默升级（例如已发布的 v0.1.1 → v0.1.2）、修复、拒绝降级（退出码 7）与卸载保留无关文件。这些测试都不写真实默认应用选择，也不启动已安装应用。`-TestBuild` 日志留在被忽略的 `build/installer-qa/`。

### Viewer 图标与文档图标

Viewer 的身份仍是设计的 aurora-teal 圆角方形与托着阳光山脊的 LumaLeaf 折叶（`docs/brand/viewer-icon.svg`）。`windows/runner/resources/` 下的五枚文档母版在同一折叶与白色折角纸基础上分支：`image_document.svg`/`.ico` 是通用旧版 IMG 回退（资源 102），`image_document_png.svg`、`image_document_jpg.svg`、`image_document_qwir.svg`、`image_document_qwb.svg` 是嵌入为资源 103–106 的按格式图标。它们保留共同的纸张与折叶造型，各自带格式字母与辅助色带：PNG 极光青 `#0E9C84` → `#06685E`（折面 `#B4F3E4`）、JPG 日光金 `#B26A10` → `#8A4E08`（`#FFE2A6`）、QWIR 钴蓝 `#2562DA` → `#1B47A8`（`#BFD9FF`）、QWB 星云紫 `#6A4FD0` → `#4E33A8`（`#D8CCFF`）。Windows 安装器以 `app_icon.ico` 作为安装图标，并为每个 ProgID 的 `DefaultIcon` 选用对应格式资源。

从 SVG 母版重新生成派生栅格/ICO 资产（开发者工具；需要 Pillow，以及带 RSVG 的 ImageMagick 7 或本机 Chrome/Edge，另需 Segoe UI 显示文档字母）：

```powershell
python tools/make_icon.py
python tools/make_icon.py --documents-only
```

脚本渲染 `docs/brand/viewer-icon-1024.png` 与文档母版（通用回退为 `viewer-document-1024.png`，按格式为 `viewer-document-{png,jpg,qwir,qwb}-1024.png`），写出多尺寸 `app_icon.ico`/`image_document*.ico`、`assets/viewer.png`（README/应用标识）以及深浅底对照表 `viewer-icon-sizes.png`、`image-document-sizes.png`、`image-document-{png,jpg,qwir,qwb}-sizes.png`。`--documents-only` 不改动应用图标输出。请在深、浅底上检查 16/20/24/32/40/48/64/96/128/256 px。旧的 `tools/icon/render_icon_test.dart` 折叶渲染器已移除，避免覆盖新设计身份。应用构建/CI 不需要 ImageMagick 或浏览器。

## GitHub Actions CI/CD

- **CI — `.github/workflows/ci.yml`。** 在推送到 `main`、面向 `main` 的拉取请求与手动触发时运行。在 `windows-latest` 上不保留凭据地检出仓库，执行本地 `.github/actions/build-windows` 复合 action（固定 Flutter 3.41.8 stable、`pub get`、`analyze --no-fatal-infos`、全部真实 SDK/单元/widget 测试、Release 构建、安装器构建、静态模板与隔离关联检查、共用打包脚本），再将便携 ZIP、安装器与 `SHA256SUMS.txt` 作为保留 14 天的 workflow 产物上传。它只有 `contents: read`，不使用仓库密钥、签名证书或发布权限。README 的 CI 徽章指向此工作流。CI 尚未自动化需要下载旧载荷的旧版安装/升级生命周期测试；发布前请在本地运行 `windows/installer/test.ps1`，并在 CI 中保留 `test-association.ps1`。
- **发行草稿 — `.github/workflows/release-draft.yml`。** 手动派发并填写已存在标签（如 `v0.1.2`），例如 `gh workflow run release-draft.yml --ref main -f tag=v0.1.2 -f dry_run=false`。`dry_run` 默认 `true`：使用工作流所在修订，验证远端标签存在且与 `pubspec.yaml` 版本一致，再执行同一构建/测试/打包 action，不接触 GitHub Releases。设为 `dry_run: false` 时改为检出该不可变标签，要求 `docs/releases/<tag>.md` 已有中英文审阅说明，并使用工作流短期 `GITHUB_TOKEN` 创建或刷新带 ZIP、安装程序与校验文件的**草稿**发行；拒绝修改已发布版本。自动追加的资产段落列出每个生成文件的名字、字节数和 SHA-256。维护者复核两种语言、资产、签名状态与校验值后，在 GitHub Releases 手动发布草稿；这保留人工批准门禁，也避免静默替换已发布文件。准备后续正式版时，更新 `pubspec.yaml` 版本、编写 `docs/releases/v<version>.md`、给已测试提交打标签，再派发工作流。
- **依赖 — `.github/dependabot.yml`。** 每周创建 GitHub Actions 更新 PR，并把 action pin 更新合组。第三方 action 固定到完整提交 SHA 并注明版本（`actions/checkout`、`subosito/flutter-action`、`actions/upload-artifact`）；第一方复合 action 与打包脚本取自当前检出的提交。Dependabot PR 仍须通过 CI 与审阅。它不改动 Dart Git 依赖，后者的精确修订仍由 `pubspec.yaml`/`pubspec.lock` 管理。
- **产物与发行说明归档。** `docs/releases/v0.1.0.md` 归档首个正式版；`docs/releases/v0.1.1.md` 覆盖安装器、文件关联与新图标身份；`docs/releases/v0.1.2.md` 覆盖四枚按格式区分的文档图标、逐格式 ProgID 注册与 v0.1.1 升级路径。`docs/releases/README.md` 规定双语说明约定。新发行说明应写明变化、升级方法、限制与签名状态，不硬编码摘要；工作流会生成确切的 ZIP/安装器校验段落。未来资产由 GitHub 托管 runner 构建，应核对该次发行附带的摘要，而不是假定等于本地构建。
- **自动化边界。** CI 验证构建、测试与打包；它不做代码签名、不发布正式版、不启动原生桌面交互会话，也不能替代 Windows 外壳人工审阅。本仓库不含签名证书或密钥。工作流创建的发行草稿在维护者批准前保持未发布；没有仅在推送标签时自动运行的工作流。

## 相关文档

[设计说明](docs/DESIGN.zh-CN.md) · [隐私说明](PRIVACY.zh-CN.md) · [来源](third_party/quirewise/UPSTREAM.md) · [上游 SDK](https://github.com/Quirewise/quirewise-image-sdk) · [Dart 示例](https://github.com/Quirewise/quirewise-image-sdk/tree/main/examples/dart)
