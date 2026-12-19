# 构建与扩展 LumaLeaf Viewer

[English](DEVELOPMENT.md) · 简体中文 · [Viewer](README.zh-CN.md)

LumaLeaf Viewer 是基于 Flutter 的 Windows 桌面应用，内置真实的 C11 图片引擎。界面运行在 Flutter 3.41.8 上；图片解码、编辑与编码通过 Quirewise Image SDK 的 Dart FFI 绑定，在“每个文档一个”的 Dart 隔离线程中执行。

## 快速开始

Windows x64 环境要求：

- Flutter 3.41.8 stable（Dart 3.11），并启用 Windows 桌面支持；
- Visual Studio 2022 与“使用 C++ 的桌面开发”工作负载（Flutter 构建通过 CMake 使用已安装的 MSVC 工具链）；
- 运行时不要求账户、外部服务或网络访问。

```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build windows --release
```

Release 目录位于 `build\windows\x64\runner\Release\`。请整体分发或运行该目录：`lumaleaf_viewer.exe`、`flutter_windows.dll`、插件 DLL 以及 `data\`。`windows/CMakeLists.txt` 中的规则会把 `data\quirewise_image_sdk.dll` 从 `third_party\quirewise\` 复制过去，这个文件不可省略。可直接用样张运行 Release 应用：

```powershell
.\build\windows\x64\runner\Release\lumaleaf_viewer.exe .\docs\samples\strelitzia.png
```

首次运行时，Windows 可能显示标准的未签名应用提示。0.1.0 不包含安装器、文件关联或自动更新机制。

## 仓库导览

| 路径 | 职责 |
|---|---|
| `lib/main.dart` | Windows 窗口设置（隐藏标题栏、1280 × 820、最小 900 × 600）、参数解析、存储与后端创建 |
| `lib/src/app.dart` | `ViewerApp`、主题，以及供测试注入的入口 |
| `lib/src/models.dart` | 不可变快照、帧、诊断、实例、格式与路径辅助函数 |
| `lib/src/persistence.dart` | 最近记录与深色偏好，提供内存与文件存储 |
| `lib/src/engine/viewer_engine.dart` | 界面使用的 `ViewerBackend` / `ViewerDocument` 接口 |
| `lib/src/engine/real_engine.dart` | 隔离线程客户端；显式 DLL 路径；可转移 RGBA 缓冲 |
| `lib/src/engine/viewer_worker.dart` | 隔离线程入口；持有真实 SDK 运行时、工程与不可变初始快照 |
| `lib/src/state/viewer_tab.dart` | 每个标签的界面状态、`ui.Image` 解码、原子替换、撤销深度、导出保护 |
| `lib/src/state/canvas_controller.dart` | 适应窗口、指针锚定缩放、平移边界、2%–3200% 范围 |
| `lib/src/state/crop_geometry.dart` | 裁剪矩形、手柄、命中测试、整数转换 |
| `lib/src/ui/viewer_screen.dart` | 外壳状态、标签、快捷键、对话框、最近记录、窗口关闭保护 |
| `lib/src/ui/home_view.dart` | 主页历史、搜索、拖放卡片、错误条 |
| `lib/src/ui/chrome.dart` | 标题栏、标签条、工具栏、状态栏 |
| `lib/src/ui/image_canvas.dart` | 棋盘格、图片绘制、指针处理、裁剪叠加层 |
| `lib/src/ui/editor_sidebar.dart` | 图层列表、编辑操作、裁剪摘要 |
| `lib/src/ui/dialogs.dart` | 导出、缩放、快捷键、设置、属性、未保存关闭对话框 |
| `lib/src/ui/viewer_theme.dart` | 极光青 `InkColors` 与 Material 主题 |
| `third_party/quirewise/` | 已验证的 DLL、上游声明、许可文本、来源记录 |
| `tools/` | 原生引擎重建、图标与演示图生成、图标渲染测试 |
| `test/` | 单元测试、真实引擎集成测试、界面流程测试、截图测试 |

## 一张图片如何到达屏幕

1. **打开请求。** `ViewerScreen` 创建 `ViewerTab.pending` 并插入加载中的标签。标签调用 `IsolateViewerBackend.open(path)`。
2. **工作隔离线程。** `IsolateViewerDocument` 用路径和显式库路径启动 `viewerWorkerMain`。工作线程调用 `QuirewiseImageRuntime.load(libraryPath: ...)`；绑定会校验 DLL 身份、ABI 1、符号集与结构布局。不搜索路径，也不回退到其他库。
3. **按内容识别。** 工作线程读取字节（超过 128 MiB 的输入在解码前拒绝），检查 PNG 签名或 JPEG SOI；随后检查 `qwir` 文本前缀以识别 QWIR，其余视为 QWB。扩展名不参与判断。
4. **不可变原图。** `openBytes` / `openIr` 创建 `ImageProject`；工作线程捕获 `_initial = await project.snapshot()` 并保持其打开。它渲染当前快照，并读取 `diagnostics()` 与 `instanceDetails`。
5. **跨线程传递。** RGBA 字节和编码输出以 `TransferableTypedData` 穿过隔离线程边界；元数据以普通映射传递。响应按请求 id 配对，并转换为携带 SDK 失败码、细节标记与原生消息的 `ViewerException`。
6. **原子替换画面。** 界面通过 `ui.ImmutableBuffer.fromUint8List` 与原始 RGBA `ImageDescriptor` 解码。工作线程与解码器运行期间，旧的 `ui.Image` 持续显示；只有新图生成后，`ViewerTab` 才替换并释放旧图。
7. **仅限视口。** 缩放、平移、适应、棋盘格与裁剪叠加层由 `ImageCanvas` 绘制，绝不修改源字节。适应窗口封顶 100%，保留 28 px 留白。缩放锚定指针，并限制平移，使至少 44 px 的图片仍在视口内。

### 工作线程命令

每个打开的标签独占一个工作隔离线程与一个原生上下文。请求按顺序处理；原生调用在工作线程上同步执行，因此界面线程可以继续绘制与响应动画。代码只使用 `quirewise_image` 导出的公开值 API。

| 命令 | 原生调用 | 返回界面 |
|---|---|---|
| `open` | `load`、`openBytes`/`openIr`、`snapshot`、`render`、`diagnostics` | 初始帧、文件大小、引擎版本/ABI/SHA-256/能力列表 |
| `duplicate` | 读取当前画布宽度，`project.duplicate(selected.id, x: width, y: 0)` | 新帧；新实例共享资源并被选中 |
| `grayscale` | `project.apply(selected.id, ImageOperation.grayscale)` | 新帧；只改变该实例的资源绑定 |
| `crop` | `project.crop(x:y:width:height:)` | 新帧或结构化错误 |
| `rotate` | `project.rotate(quarterTurns: 1 或 3)` | 新帧；直角旋转后交换宽高 |
| `scale` | `project.scale(numerator: percent, denominator: 100)` | 新帧；最近邻采样 |
| `undo` | `project.undo()` | 恢复后的帧；历史为空时返回 `undo.empty` |
| `original` | 渲染不可变初始快照 | 打开时图片的 RGBA |
| `encode` | `snapshot.encode(png/jpeg)` 或 `snapshot.saveIr(text/binary)` | 编码后的字节 |
| `close` | 依次关闭 snapshot → project → runtime，再关闭工作端口 | 工作线程退出；重复关闭是幂等的 |

`ImageSdkException` 映射为 `ViewerException(kind: engine, code, detail, operation, message)`。文件错误使用 `kind: file/write`。`lib/src/viewer_exception.dart` 中的 `friendlyMessage` 是唯一把稳定标记（如 `encode.jpeg.alpha_not_opaque`、`png.animated`、`crop.out_of_bounds`、`undo.empty`、`limit.*`）转换为中文提示的地方。属性对话框仍会显示引擎版本、ABI、能力数量、库路径与哈希。

## Viewer 从 `examples/dart` 沿用的内容

上游 [Dart 示例](https://github.com/Quirewise/quirewise-image-sdk/tree/main/examples/dart) 是纯 Dart 命令行程序（`bin/qwi_editor.dart`）与六个可运行课程，不是 Flutter 包，也没有发布到 pub.dev。因此 Viewer 直接依赖同一 SDK 仓库中的 `quirewise_image` 包，并沿用其中真正重要的模式：

| 上游做法 | 在 Viewer 中的位置 |
|---|---|
| `QuirewiseImageRuntime.load(libraryPath: '--lib')`，无回退 | `resolveNativeLibraryPath`、`viewerWorkerMain`；发行路径为 `<exe dir>/data/quirewise_image_sdk.dll` |
| `_openContent`：PNG 签名、JPEG SOI、QWIR 文本前缀，其余为 IR 二进制 | `_NativeWorker._openContent` |
| 捕获不可变快照并在编辑期间保持打开 | `_NativeWorker._open` 与 `original` 命令 |
| `duplicate('first', x: raster.width, y: 0)` | `_NativeWorker._duplicate`，推广到当前选中的实例 |
| 固定的变换顺序与显式枚举 | `ImageOperation.grayscale`、`ImageOutput.png/jpeg`、`IrEncoding.text/binary`；界面每次请求只应用一种操作 |
| 用 `try/finally` 关闭 snapshot、project、runtime | 每条工作线程命令与 `_NativeWorker._close` |
| 诊断与确定性的“仅不透明 JPEG”策略 | `_frameOf`、导出对话框、测试替身与真实引擎测试 |
| CLI 的 `--lib` / `QWI_LIBRARY` | Viewer 使用应用旁的 DLL；开发时可用 `LUMALEAF_VIEWER_QWI_LIBRARY` 指向显式路径 |

差异是有意为之：Viewer 在独立隔离线程上运行每个原生工程，保留初始快照用于原图对比，把帧转换为 Flutter `ui.Image`，用编辑深度保护未保存工作，并且不向应用添加命令行开关。

## 导出安全

`ViewerTab.exportTo` 是唯一的写入路径：

1. 导出对话框选择格式并说明有损/无损与元数据行为。`diagnostics.opaque` 为 false 时不能选择 JPEG。
2. Windows 保存对话框返回路径。缺少规范扩展名时由 `withExtension` 补全。
3. `isSameFilePath` 比较规范化并转为小写的路径。已打开的源文件路径会在编码前被拒绝。
4. `document.encode(format)` 只在 SDK 成功后返回字节。若失败（`fidelityLoss`、超限等），不会写入任何内容。
5. 字节先写入目标目录中的 `<target>.<pid>.lumaleaf.tmp`，再重命名到位；失败时清理临时文件。
6. `_savedDepth` 设为当前 `_editDepth`，清除“未保存”状态。原始文件从未以写入方式打开。

用户关闭有未保存更改的标签时，会出现取消 / 放弃 / 导出对话框。窗口关闭时若有未保存标签，由 `WindowListener.onWindowClose` 与 `windowManager.setPreventClose` 拦截；用户必须先导出，或确认放弃。

## 本地状态

`FileViewerStore` 写入 `%APPDATA%\LumaLeaf\Viewer\state.json`（仅在缺少 `APPDATA` 时回退到 `LOCALAPPDATA` 或当前目录）。写入串行化并使用临时文件。状态文件缺失或格式错误时按空默认处理；保存失败不会阻止查看。

```json
{
  "version": 1,
  "dark": false,
  "recents": [
    {
      "path": "C:\\Pictures\\strelitzia.png",
      "title": "strelitzia.png",
      "width": 1600,
      "height": 1000,
      "source": "png",
      "updatedAt": "2026-12-19T10:00:00.000Z"
    }
  ]
}
```

最近记录最多保留 40 条，最新的在前。导出或应用编辑会更新源条目的尺寸与时间。移除单条或清空列表只改变这个状态文件。界面测试与截图生成使用 `MemoryViewerStore`。

## 原生引擎与 DLL

随仓库提供的 `third_party/quirewise/quirewise_image_sdk.dll` 是自包含的 Windows x64 DLL（SHA-256 `899bc5a42026c41ad1cf22369bb615d515fc2967b11f1d8cb6c10b05199c986d`，仅导入 `KERNEL32.dll` 与 `msvcrt.dll`）。`QuirewiseImageRuntime.load` 会校验并显示其哈希；测试断言 ABI 1、版本 0.2.0 与 19 项能力。

精确的上游修订、构建工具链、CMake 选项与注意事项见 [third_party/quirewise/UPSTREAM.md](third_party/quirewise/UPSTREAM.md)。在 PATH 中有 MinGW-w64、CMake、Ninja 与 Git 的 Windows 上，可以这样重新构建：

```powershell
./tools/build_engine.ps1
```

脚本会在 `%TEMP%` 下的临时目录拉取固定的 Quirewise 提交，先构建 AV1/HEVC/HEIF 提供者包，再以源码内超级构建方式构建包含 Image、Pixel、IR 与编解码包在内的共享 SDK 目标，安装并把 DLL 复制到 `third_party\quirewise\`。可用参数为 `-WorkDir`、`-OutputDir`、`-Jobs`、`-Force`。脚本不修改上游源码。

Release 构建使用随仓库提供的 DLL，不会下载或编译原生代码。上游 CLI 与课程可以使用同一个 DLL：

```powershell
# 在 quirewise-image-sdk 的克隆目录中
dart pub get
# 在 examples/dart 中，将 --lib 指向 Viewer 随附的 DLL：
dart run bin/qwi_editor.dart --lib "C:\path\to\lumaleaf-viewer\third_party\quirewise\quirewise_image_sdk.dll" capabilities
dart run bin/qwi_editor.dart --lib "C:\path\to\lumaleaf-viewer\third_party\quirewise\quirewise_image_sdk.dll" demo
```

## 测试与验证范围

使用 `flutter test` 运行全部测试，不需要网络。真实引擎测试通过 `LUMALEAF_VIEWER_QWI_LIBRARY` 或 `third_party/quirewise/quirewise_image_sdk.dll` 显式加载随附的 Windows DLL。

| 文件 | 覆盖内容 |
|---|---|
| `test/models_test.dart` | 尺寸/缩放/字节格式化、路径规范化、四舍五入的缩放尺寸、快照与诊断的传输映射、异常映射 |
| `test/canvas_controller_test.dart` | 适应窗口与不放大规则、指针锚定缩放、边界限制、平移范围、图片变化后的手动缩放保持 |
| `test/crop_geometry_test.dart` | 初始内缩、移动/调整限制、整数转换、8 个手柄按容差命中、视口映射 |
| `test/canvas_interaction_test.dart` | 真实指针与滚轮手势：滚轮围绕指针缩放、按住空格拖动按位移平移、拖动裁剪角点更新整数裁剪预览 |
| `test/persistence_test.dart` | 缺失/损坏状态、串行原子写入、无效最近条目、内存存储 |
| `test/real_engine_test.dart` | **真实 DLL 与工作隔离线程：** ABI/版本/SHA/能力；透明 PNG；灰度重绑；撤销；JPEG 透明导出拒绝；EXIF 诊断但不自动应用；旋转/缩放/裁剪/撤销；不透明 JPEG 导出并重开；PNG 往返；QWIR 复制/灰度共享、QWIR/QWB 保存重开与 PNG 扁平化；动画/16 位拒绝；幂等关闭与已关闭句柄错误 |
| `test/support/fakes.dart` | 仅供界面测试与主页截图使用的确定性引擎替身 |
| `test/widget_smoke_test.dart` | 主页外壳、选择文件→编辑外壳、失败后主页仍可用 |
| `test/viewer_flow_test.dart` | 旋转/撤销/原图/导出 PNG；缩放对话框校验与应用；裁剪 Esc 与申请；复制/灰度选择；缩放快捷键、F11 专注模式、快捷键对话框；设置与深色偏好；标签循环、未保存关闭取消/放弃、Ctrl+Shift+T 重开、源文件不变；最近记录搜索/打开；拒绝覆盖原件；透明画布禁用 JPEG；900 × 600 布局 |
| `test/screenshots_test.dart` | 用真实引擎打开 `docs/samples/strelitzia.png`，把四张公开预览写入 `docs/images/`；需要 Windows 字体 |

部分界面测试需要真实的异步引擎工作（`ImmutableBuffer.fromUint8List`、文件 IO）。`test/support/widget_harness.dart` 在帧之间通过 `tester.runAsync` 推进真实异步时间；添加图片或导出测试时请留意这一点。测试接缝都是普通构造参数（`ViewerBackend`、`ViewerStore`、选择器回调、`now`、`enableDrop`、`nativeWindow`）。

在 Windows 上重新生成文档素材：

```powershell
python tools/make_demo_images.py             # Pillow + NumPy，仅开发期辅助工具
flutter test tools/icon/render_icon_test.dart
python tools/make_icon.py                    # 写入 app_icon.ico、assets/viewer.png 与尺寸检查图
flutter test test/screenshots_test.dart      # 通过真实 SDK 重写 docs/images/*.png
```

## Windows 外壳说明

- `main.dart` 使用 `window_manager` 的 `TitleBarStyle.hidden`；Flutter 标题栏绘制自己的按钮，并在非按钮区域的指针按下后调用 `windowManager.startDragging`。
- `windows/runner/main.cpp` 创建标题为 “LumaLeaf Viewer”、尺寸为 1280 × 820 的原生窗口；Flutter 侧设置相同默认值以及 900 × 600 的最小尺寸。
- `windows/runner/Runner.rc` 使用 Viewer 图标与产品元数据 “LumaLeaf Viewer” / “LumaLeaf”；版本值来自 `pubspec.yaml`。
- 只有存在未保存标签时才开启 `windowManager.setPreventClose`。关闭监听要么放行干净窗口，要么打开未保存关闭流程。
- 0.1.0 只配置了 Windows。Dart 状态与画布逻辑不依赖平台，但窗口外壳、选择器拦截与打包都面向 Windows。

## 相关文档

[设计说明](docs/DESIGN.zh-CN.md) · [隐私](PRIVACY.zh-CN.md) · [上游来源](third_party/quirewise/UPSTREAM.md) · [上游 SDK](https://github.com/Quirewise/quirewise-image-sdk) · [Dart 示例](https://github.com/Quirewise/quirewise-image-sdk/tree/main/examples/dart)
