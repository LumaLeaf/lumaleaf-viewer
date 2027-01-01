<p align="center"><img src="assets/viewer.png" width="72" height="72" alt="LumaLeaf Viewer"></p>

<h1 align="center">LumaLeaf Viewer</h1>
<p align="center"><em>Minimal by design. Fast by nature.</em></p>
<p align="center">一款安静、本地优先的 Windows 图片查看器与轻量编辑器，使用 Flutter 与 Quirewise Image SDK 构建。</p>
<p align="center"><a href="https://github.com/LumaLeaf/lumaleaf-viewer/actions/workflows/ci.yml"><img src="https://github.com/LumaLeaf/lumaleaf-viewer/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI 状态"></a></p>
<p align="center"><a href="README.md">English</a> · <a href="docs/DESIGN.zh-CN.md">设计说明</a> · <a href="DEVELOPMENT.zh-CN.md">构建文档</a> · <a href="PRIVACY.zh-CN.md">隐私说明</a></p>

## 下载 LumaLeaf Viewer 0.1.5

**[Windows x64 安装程序](https://github.com/LumaLeaf/lumaleaf-viewer/releases/download/v0.1.5/LumaLeaf-Viewer-v0.1.5-windows-x64-setup.exe)** · [便携 ZIP](https://github.com/LumaLeaf/lumaleaf-viewer/releases/download/v0.1.5/LumaLeaf-Viewer-v0.1.5-windows-x64-portable.zip) · [发行说明与校验值](https://github.com/LumaLeaf/lumaleaf-viewer/releases/tag/v0.1.5)

安装程序无需管理员权限，提供开始菜单入口，可选桌面快捷方式和“打开方式”注册。使用便携版时，将 ZIP 完整解压到新文件夹，运行 `lumaleaf_viewer.exe`。界面为简体中文，程序尚未签名，Windows 可能提示确认。更新需手动安装。

![LumaLeaf Viewer 以单画布展示 strelitzia 示例图，顶部栏与底栏不遮挡画面](docs/images/viewer-light.png)

LumaLeaf Viewer 属于开源的 LumaLeaf 家族，沿用 [LumaLeaf Reader](https://github.com/LumaLeaf/lumaleaf-reader) 的视觉系统与安静桌面外壳，只专注一件事：把图片看清楚，需要时精确修改整幅画布，并始终让原件保持原样。

## 0.1.5 新功能

- 在「编辑 → 精细旋转」中对照网格校正 8 位图片。非直角旋转会重新采样、扩展画布并保留透明边角。受支持的静态 16 位 PNG 可按原精度直角旋转、裁剪、撤销并导出 PNG，预览为每通道 8 位。
- 在「更多 → PNG 元数据」中查看信息，另存移除 EXIF、文本和时间块的副本。仅保留像素还会移除色彩配置，外观可能变化。编辑后导出 PNG 可保留分辨率、匹配的色彩信息，并可选择保留文本和时间。Viewer 不做 ICC 转换。
- 将动画当前帧或 TIFF 当前页导出为 PNG。支持将可播放的动画转换为 APNG，也可选择同尺寸静态图片合成动画，预览并设置帧时长和播放次数。这些导出使用 8 位 RGBA。APNG 最多 512 帧，全部未压缩帧合计最多 96 MiB。
- 浏览任务使用 Quirewise Image SDK 0.5.0 的原生像素缓冲区，将像素复制到显示消息后立即释放缓冲区。

## 一张画布，中间没有多余的东西

重新设计的 Viewer **没有首页、最近文件列表、多标签页或常驻侧栏**。打开文件后直接进入已解码的图片。顶部栏保留文件名、打开、临时查看旋转、编辑入口与更多菜单；紧凑底栏显示图片事实与缩放控件。底栏可以固定，也可以在指针靠近窗口下沿时自动浮现。缩略图条按需出现，只在展开时工作。

- **先出图，再处理周围。** 单张本地图片立即开始解码；只有首帧提交后，才向本地目录询问邻居，因此缓慢或不可用的目录不会拖住画面。名称按大小写不敏感的自然顺序排列；显式多选严格保留所选文件与顺序，不扩展目录。
- **每一种显示器上含义一致的缩放。** 适应窗口不会放大过小的图片。实际 100% 把一源像素映射到一**物理显示像素**，在 Windows 不同缩放比例下都成立。缩放范围为 2%–3200%，滚轮围绕指针缩放。放大后可直接按住左键拖动；`Space` + 拖动或中键始终是备用方式。双击围绕指针在适应与实际像素之间切换。
- **翻页不抢画布。** 左右边缘箭头只在悬停对应侧时出现，指针静止片刻后淡出，整个边缘热区仍可点击。鼠标后退/前进侧键也可翻页；画布有焦点时方向键与 `Home`/`End` 同样有效。从边缘整个热区开始拖动不会误翻：适应状态忽略该拖动，放大状态执行平移。中间文件损坏会跳过并提示；最终目标失败则保留旧图，并说明无法打开哪个文件。
- **安静的外壳。** `L` 切换浅色/深色外观；`A` 切换固定底栏或自动隐藏；`B` 为透明图片循环选择棋盘格/白/黑衬底。`R` 仅顺时针旋转查看 90°，不写文件。`F11` 是 Viewer 自己的应用内专注模式（不是系统独占全屏）。`Esc` 逐层返回：先收浮层，再退出专注/编辑，最后把放大后的查看画布回到适应。`F1` 打开快捷键表。
- **只在需要时编辑。** 按 `E` 或顶栏“编辑”才进入编辑模式；普通查看不会打开原生编辑工程。进入后第二行工具栏才出现，只提供 SDK 真正具备的能力：直角与精细旋转、通过矩形或八个手柄裁剪、有理数最近邻缩放、对选中实例灰度化、向右复制实例并共享像素资源、撤销与原图对比。`C` 进入裁剪，`Enter` 应用，`Esc` 先取消裁剪，再次返回才退出编辑。`Ctrl+Z` 撤销。
- **有意识地另存副本。** `Ctrl+S` 导出 PNG（支持任意透明度）、JPEG（仅当所有像素不透明）或自包含的 QWIR/QWB 工程。透明画布下 JPEG 在对话框中禁用。Viewer 拒绝写到打开的原件路径，先写同目录临时文件再改名，原件始终不变。另存成功后回到原图；带着未导出的编辑退出或关闭窗口会先询问，取消则保留会话；保存失败也保留编辑，可换位置重试。
- **本地优先不是口号。** 没有账户、统计、遥测、崩溃上传、远程图片、更新检查或网络请求，也没有浏览历史或最近文件数据库。唯一的偏好文件只记录外观、底栏模式与透明衬底。目录解析、缩略图与邻图预取都是有边界的本地读取，并受保守策略限制，详见[隐私说明](PRIVACY.zh-CN.md)。

按 `F1` 打开应用内快捷键表。单键快捷键在文本框输入、菜单、对话框或滑块正在处理输入时不会触发；滑块聚焦时方向键用于细调缩放。

### 快捷键

| 动作 | 快捷键 |
|---|---|
| 打开图片 | `Ctrl+O` |
| 关闭当前浏览组 | `Ctrl+W` |
| 上一张 / 下一张，首张 / 末张 | `←` / `→`，`Home` / `End` |
| 适应窗口 / 实际物理像素 | `Ctrl+0` / `Ctrl+1` |
| 放大 / 缩小 | `Ctrl++` / `Ctrl+-`（小键盘同理） |
| 围绕指针缩放 / 放大后平移 | 滚轮；左键拖动；`Space` + 拖动或中键 |
| 围绕指针切换适应 / 100% | 双击 |
| 边缘热区翻页 / 鼠标侧键 | 悬停边缘后点击整条热区；后退/前进 |
| 缩略图条 | `T`，或序列存在时点击底栏计数 |
| 临时只读旋转 90° | `R` |
| 固定 / 自动隐藏底栏 | `A` |
| 浅色 / 深色外观 | `L` |
| 透明衬底：棋盘格 / 白 / 黑 | `B` |
| 专注模式 / 快捷键帮助 | `F11` / `F1` |
| 逐层返回 / 查看画布回到适应 | `Esc` |
| 进入编辑 / 裁剪 / 应用裁剪 / 取消裁剪 | `E`、`C`、`Enter`、`Esc` |
| 编辑模式内撤销 | `Ctrl+Z` |
| 另存副本… | 编辑模式内 `Ctrl+S` |

![LumaLeaf Viewer 深色外观展示同一张示例图](docs/images/viewer-dark.png)

透明内容只在图片自己的矩形内使用棋盘衬底；编辑是拥有独立工具栏的另一种模式。衬底与编辑都不会写回打开的文件。

![透明 alpha-bloom 示例图显示在本地棋盘衬底上](docs/images/viewer-transparent.png)

![真实顺时针旋转 90° 后的编辑模式：显示未导出编辑警告与另存副本动作](docs/images/viewer-edit.png)

## 当前能力边界

Viewer 使用 [Quirewise Image SDK 0.5.0](https://github.com/Quirewise/quirewise-image-sdk/releases/tag/v0.5.0)（ABI 1）。

| 区域 | 0.1.5 已提供 | 尚未提供 |
|---|---|---|
| 打开 | 按内容识别 PNG、JPEG、BMP、APNG、GIF、无损动画 WebP、TIFF/BigTIFF、QWIR、QWB | HEIC、AVIF、RAW、ICC 转换及部分编码变体 |
| 浏览 | 一个活动画面；安全本地固定盘上同目录栅格序列；按需缩略图条；独立 worker 中可选的前后各一张预取 | 递归图库、资料库/目录树、自动扩展到云盘或 UNC、把 QWIR/QWB 邻居自动加入序列、多标签、首页、持久最近记录 |
| 查看 | 适应窗口、DPI 正确的物理 100%、2%–3200% 缩放、指针锚定、平移、临时只读 90° 旋转、浅/深外观、透明衬底、应用内专注 | 任意角度查看旋转、自动应用 EXIF 方向、系统独占全屏、把每张文件的缩放持久写入磁盘 |
| 编辑 | 整幅画布裁剪、直角与精细旋转、有理数最近邻缩放、对选中实例灰度化与向右复制、撤销 | 翻转/镜像、单实例变换、平滑插值、混合模式、重做、取消已进入原生调用的操作 |
| JPEG | 导入；以引擎内置质量进行确定性的不透明专用导出 | 质量选项、色度选项、保留元数据或 EXIF、把透明内容导出为 JPEG |
| 元数据 | PNG 信息清理与选择性保留，提供来源、有损来源、元数据丢弃、原始 EXIF 方向与不透明度的诊断；属性对话框解释为何忽略 EXIF 方向 | 自动应用 EXIF 方向、逐项修改 EXIF/ICC/XMP、色彩配置管理 |
| 工程 | 自包含 QWIR 文本与 QWB 二进制保存/重开；工程有多图层时显示实例菜单；复制共享所选资源 | 云端工程、协作、版本历史、重做分支 |
| 限制 | 输入最多 128 MiB。编辑时每边最多 8,192 像素、共 16,777,216 像素，默认可撤销 32 步。解码方式与预算允许时，更大的图片可只读浏览。 | 不限内存的整图解码、32 位系统、代码签名、自动更新 |

切换文件或移动视口时，Viewer 请求取消过期的浏览任务并丢弃迟到的结果。WebP 在帧间检查取消请求。部分图片需要整帧解码，可能超出内存预算。若细节加载失败，画布会保留预览。

视觉与交互模型见[设计说明](docs/DESIGN.zh-CN.md)。浅色、深色与透明预览使用 [docs/samples](docs/samples) 中的公开素材；编辑预览使用合成演示图。它们都不来自用户文件。

## 从源码构建

环境要求：Windows x64、Flutter 3.41.8 stable 与 Dart 3.11.5、Visual Studio 2022（安装“使用 C++ 的桌面开发”工作负载）。已验证的 SDK DLL 已随仓库位于 `third_party/quirewise/quirewise_image_sdk.dll`；校验值与上游修订见 [third_party/quirewise/UPSTREAM.md](third_party/quirewise/UPSTREAM.md)。

```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build windows --release
```

Release 程序位于 `build\windows\x64\runner\Release\lumaleaf_viewer.exe`。请保留同目录的 `data` 文件夹及其他 DLL。构建脚本会把 `quirewise_image_sdk.dll` 复制到 `data\`；架构、测试与重建原生引擎见 [DEVELOPMENT.zh-CN.md](DEVELOPMENT.zh-CN.md)。

## 使用 Quirewise Image SDK 构建

Viewer 使用 [Quirewise Image SDK](https://github.com/Quirewise/quirewise-image-sdk) 的 Dart FFI 绑定 `quirewise_image`，并遵循其 [Dart 示例](https://github.com/Quirewise/quirewise-image-sdk/tree/main/examples/dart)展示的做法：

- 显式传入原生库路径；绑定校验身份、ABI 与布局，不做自动搜索回退；
- 按内容识别图片与 QWIR/QWB 工程，普通图片使用只读视图和缩略图接口；
- 保持已打开的不可变快照，用于原图对比；
- 按顺序关闭快照、工程与运行时，把原生失败转成结构化诊断；
- 把复制实例放到当前画布右侧（与 `qwi_editor.dart` 同一规则）。

`examples/dart` 是命令行程序，因此 Viewer 额外实现了 worker isolate、latest-wins 请求处理、有界缓存、原子帧替换、高 DPI 画布控制器、按需编辑会话、导出保护与 Windows 外壳集成。不会把上游示例说成安装程序或图形界面。

界面复用 [LumaLeaf Design](https://github.com/LumaLeaf/lumaleaf-design) 的 token、折叶标识、基础控件与外壳几何规范；Viewer 另有 aurora-teal 身份色，使 Reader 与 Viewer 在任务栏和文档中保持区分。

## 隐私、许可与致谢

Viewer 读取本地文件，只写入你选择的导出路径，不发起网络请求。偏好仅是本地一个 `preferences.json`；旧 `state.json` 只在尚无新偏好时读取一次 `dark` 作为回退，之后逐字节保持不动。磁盘上具体保存什么见 [PRIVACY.zh-CN.md](PRIVACY.zh-CN.md)。

源代码采用 [Apache-2.0](LICENSE)。源码树中的 Quirewise Image SDK 与原生依赖采用 Apache-2.0，并保留早期 MIT 授权。声明与完整许可证文本位于 [third_party/quirewise](third_party/quirewise)，构建时复制到 `data\licenses\quirewise\`。Flutter 构建还会把 Dart 包声明写到 `data\flutter_assets\NOTICES.Z`。

[English](README.md) · [设计说明](docs/DESIGN.zh-CN.md) · [构建文档](DEVELOPMENT.zh-CN.md) · [隐私说明](PRIVACY.zh-CN.md) · [GitHub 上的 LumaLeaf](https://github.com/LumaLeaf)
