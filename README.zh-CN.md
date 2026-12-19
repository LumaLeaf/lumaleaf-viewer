<p align="center"><img src="assets/viewer.png" width="72" height="72" alt="LumaLeaf Viewer"></p>

<h1 align="center">LumaLeaf Viewer</h1>
<p align="center"><em>Minimal by design. Fast by nature.</em></p>
<p align="center">为 Windows 打造的本地图片查看器与轻量编辑器，使用 Flutter 与 Quirewise Image SDK。</p>
<p align="center"><a href="README.md">English</a> · <a href="docs/DESIGN.zh-CN.md">设计说明</a> · <a href="DEVELOPMENT.zh-CN.md">构建</a> · <a href="PRIVACY.zh-CN.md">隐私</a></p>

![LumaLeaf Viewer 正在显示生成的 strelitzia.png 演示插画，左侧为编辑侧栏](docs/images/viewer-editor.png)

## 预览版 0.1.0

本仓库是 LumaLeaf Viewer 的源码预览。应用界面为简体中文。目前尚未发布签名安装包、便携 ZIP 或自动更新器；请按下文[从源码构建](#从源码构建)。Windows 构建目前未签名。

LumaLeaf Viewer 是开源 LumaLeaf 系列的一员。它延续 [LumaLeaf Reader](https://github.com/LumaLeaf/lumaleaf-reader) 的视觉体系与安静的桌面外壳，同时专注于图片：把画面看清楚，在需要时做精确的整图编辑，并保持源文件不变。

## 已实现的功能

- **本地打开。** 按文件内容（而不是扩展名）打开静态 8 位 PNG、8 位 JPEG 以及自包含的 QWIR/QWB 工程。可以把文件拖进窗口、一次选择多个文件，或从本地最近记录继续。每个文件位于独立标签中。
- **仔细查看。** 滚动滚轮以指针为中心缩放；按住 `Space` 拖动或使用鼠标中键平移；`H` 切换抓手工具；`Ctrl+0` 适应窗口，`Ctrl+1` 查看实际像素；`F11` 让图片占满整个窗口并只保留一个小型浮动读数，`Esc` 返回。
- **精确编辑。** 向左或向右旋转 90°；拖动裁剪选区或八个手柄进行裁剪；按有理数比例进行最近邻缩放；把选中的一个实例转为灰度；把实例向右复制，并继续共享同一像素资源。撤销可逐步回退已应用的编辑；`O` 可在当前结果与原图之间切换。
- **明确导出。** 可将当前画布另存为无损 PNG（支持任意透明度）、JPEG（仅当全部像素不透明时）或自包含的 QWIR/QWB 工程。“另存为”会写入新路径，并拒绝覆盖已打开的文件。画布含透明像素时，界面会禁用 JPEG 导出。
- **保持本地。** 无需账户，不收集使用统计，不发起网络请求。最近记录与浅色/深色偏好保存在 `%APPDATA%\LumaLeaf\Viewer\state.json`。

按 `F1` 查看快捷键表。`Ctrl+O` 打开，`Ctrl+S` 导出，`Ctrl+W` 关闭标签，`Ctrl+Shift+T` 重新打开上次关闭的文件，`Ctrl+Z` 撤销，`Ctrl+Tab` / `Ctrl+Shift+Tab` 切换标签。标签或窗口存在未导出的更改时，关闭前会询问，并提供导出入口。

界面支持浅色与深色主题，使用 Viewer 的极光青识别色。可查看[设计说明](docs/DESIGN.zh-CN.md)，以及生成的首屏[主页](docs/images/viewer-home.png)、[裁剪](docs/images/viewer-crop.png)和[深色](docs/images/viewer-dark.png)预览图。

## 当前能力边界

真实能力边界由 Quirewise Image SDK ABI 1 / 0.2.0 决定。LumaLeaf Viewer 不会模拟引擎尚未提供的能力：

| 方面 | 0.1.0 提供 | 暂不提供 |
|---|---|---|
| 打开 | 支持 `tRNS` 的静态 8 位 PNG 色彩类型 0/2/3/4/6；8 位 JPEG（解码器接受时支持基线与渐进式）；QWIR/QWB | 动画或多帧 PNG、16 位 PNG、GIF、WebP、HEIC、AVIF、TIFF、RAW、色彩管理 |
| 编辑 | 整图裁剪、90/180/270° 旋转、有理数最近邻缩放、对选中的一个实例应用灰度或复制、撤销 | 任意角度旋转、翻转/镜像、按实例变换、平滑插值、混合、重做、取消正在执行的编辑 |
| JPEG | 导入；仅对全不透明画布使用引擎内置质量做确定性导出 | 质量参数、色度选项、保留元数据或 EXIF、自动应用 EXIF 方向、将透明图像导出为 JPEG |
| 元数据 | 来源、是否有损来源、被丢弃的元数据、原始 EXIF 方向与不透明度的诊断 | 应用 EXIF 方向、写入 EXIF/ICC/XMP、读取色彩配置文件 |
| 工程 | 自包含的 QWIR 文本与 QWB 二进制保存/重新打开 | 云端工程、协作、版本历史、重做分支 |
| 限制 | 每边最多 8,192 px，总计最多 16,777,216 像素，编码数据最多 128 MiB，32 步撤销（引擎默认值） | 更大的画布、32 位主机、后台取消、安装器、文件关联、自动更新 |

编辑只存在于当前标签的会话中，直到导出。关闭标签前会确认，确认后本次会话的编辑丢弃。导出不会写入已打开的文件。超出限制或被拒绝的操作以中文说明，并在属性对话框中保留 SDK 的稳定细节标记。

## 从源码构建

环境要求：Windows x64、Flutter 3.41.8 stable 与 Dart 3.11，以及安装了“使用 C++ 的桌面开发”工作负载的 Visual Studio 2022。已验证的 SDK DLL 已随仓库放在 `third_party/quirewise/quirewise_image_sdk.dll`；其校验值与上游修订记录在 [third_party/quirewise/UPSTREAM.md](third_party/quirewise/UPSTREAM.md)。

```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build windows --release
```

Release 应用位于 `build\windows\x64\runner\Release\lumaleaf_viewer.exe`。请将 `data` 文件夹和其他 DLL 与可执行文件放在一起。Runner 会把 `quirewise_image_sdk.dll` 复制到 `data\`；架构、测试与重新构建原生引擎的方法见 [DEVELOPMENT.zh-CN.md](DEVELOPMENT.zh-CN.md)。

## 使用 Quirewise Image SDK 构建

Viewer 通过 [Quirewise Image SDK](https://github.com/Quirewise/quirewise-image-sdk) 的 Dart FFI 绑定 `quirewise_image` 调用图片引擎，并沿用其 [Dart 示例](https://github.com/Quirewise/quirewise-image-sdk/tree/main/examples/dart) 中的做法：

- 显式传入原生库路径；绑定会校验身份、ABI 与结构布局，不会搜索或回退到其他库；
- 按字节而非文件名识别 PNG、JPEG 与 QWIR/QWB；
- 保存打开时不可变的快照，用于“原图”对比；
- 按顺序关闭快照、工程和运行库，把原生失败转换为结构化诊断；
- 复制实例时放在当前画布右侧（与 `qwi_editor.dart` 的规则一致）。

`examples/dart` 是命令行程序，因此 Viewer 在其基础上增加了“每个打开的工程独占一个工作隔离线程”、界面中的整帧原子替换、裁剪手柄、可编辑的会话状态、导出保护以及 Windows 外壳集成。上游示例本身并未被包装成安装器或图形界面。

界面复用 [LumaLeaf Design](https://github.com/LumaLeaf/lumaleaf-design) 的令牌、折叶标识、基础组件与外壳度量。Viewer 另外确定了极光青识别色，使 Reader 与 Viewer 在任务栏和文档中保持可辨认的区别。

## 隐私、许可与致谢

Viewer 读取本地文件，只写入你选择的导出路径，不发起网络请求。磁盘上具体保存了哪些数据，请阅读 [PRIVACY.zh-CN.md](PRIVACY.zh-CN.md)。

源代码使用 [Apache-2.0](LICENSE)。随应用分发的 Quirewise Image SDK 及其原生依赖使用 MIT 许可；声明与完整许可文本位于 [third_party/quirewise](third_party/quirewise)，构建时会复制到 `data\licenses\quirewise\`。Flutter 构建也会将 Dart 包的许可声明写入 `data\flutter_assets\NOTICES.Z`。

[English](README.md) · [设计说明](docs/DESIGN.zh-CN.md) · [构建](DEVELOPMENT.zh-CN.md) · [隐私](PRIVACY.zh-CN.md) · [LumaLeaf GitHub 组织](https://github.com/LumaLeaf)
