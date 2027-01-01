# LumaLeaf Viewer 隐私说明

简体中文 · [English](PRIVACY.md) · [Viewer](README.zh-CN.md)

LumaLeaf Viewer 0.1.5 在你的电脑上打开并编辑图片。它不需要账户，不发起网络请求。LumaLeaf 不会从应用收到图片、缩略图、文件名、路径、使用事件或崩溃报告。应用中没有统计/遥测、分析 SDK、广告标识、远程图片获取器、更新检查器或云服务。

## 你电脑上的文件

- **打开的文件只读。** 文件在本地读入内存并解码。Viewer 从不以写入方式打开源路径。旋转、裁剪、缩放、灰度、复制、撤销与原图对比只改变当前内存中的编辑会话。`R` 的临时查看旋转、缩放与平移不会改动文件，也不写入磁盘。
- **编辑器导出的是新副本。** 只有你在对话框中选择格式与保存位置后，Viewer 才写入。它拒绝打开的原件路径；若你选择另一个已存在文件，标准 Windows 保存对话框会先确认是否替换。Viewer 先编码，必要时创建目标目录，写同目录的 `…<pid>.lumaleaf.tmp` 临时文件并刷新，再改名到目标。失败时移除临时文件；原件与内存中的编辑都不会丢弃。副本不会写回原件。
- **窗口标题。** Windows 按你的正常 Windows 配置在 Viewer 窗口标题/任务栏显示当前文件名称。Viewer 不会把它发送到任何地方。0.1.5 界面没有复制到剪贴板、上传或分享动作。

## 安装程序、快捷方式与文件关联

v0.1.5 提供两种形式。**便携 ZIP** 不写入注册表关联，也不安装快捷方式。可选的**按用户安装程序**把文件安装到 `%LOCALAPPDATA%\Programs\LumaLeaf Viewer`（或你选择的文件夹），从不请求管理员权限。

- **快捷方式与卸载程序。** 向导默认创建指向已安装 `lumaleaf_viewer.exe` 的开始菜单快捷方式，可选桌面快捷方式。Inno Setup 创建 `unins000.exe` 与标准按用户卸载信息，使 Windows 设置 → 已安装的应用可以移除程序。快捷方式与卸载程序只引用已安装的程序文件。
- **可选的“打开方式”注册。** 若选择 `openwith` 任务（交互安装中默认勾选），安装程序写入以下 HKCU 值，使受支持文档出现在 Windows 的打开方式菜单。它不写文件扩展名默认值、`Explorer\FileExts\…\UserChoice` 或其他应用的 ProgID：

  | HKCU 位置 | Viewer 写入的值 |
  |---|---|
  | `Software\Classes\LumaLeaf.Viewer.PNG` | 默认值 `PNG image`；`DefaultIcon` = `"<安装目录>\lumaleaf_viewer.exe",-103`（极光青 PNG 纸张图标）；`shell\open\command` = `"<安装目录>\lumaleaf_viewer.exe" "%1"` |
  | `Software\Classes\LumaLeaf.Viewer.JPEG` | 默认值 `JPG image`；`DefaultIcon` = `"<安装目录>\lumaleaf_viewer.exe",-104`（日光金 JPG 纸张图标）；同一打开命令 |
  | `Software\Classes\LumaLeaf.Viewer.QWIR` | 默认值 `QWIR project`；`DefaultIcon` = `"<安装目录>\lumaleaf_viewer.exe",-105`（钴蓝 QWIR 纸张图标）；同一打开命令 |
  | `Software\Classes\LumaLeaf.Viewer.QWB` | 默认值 `QWB project`；`DefaultIcon` = `"<安装目录>\lumaleaf_viewer.exe",-106`（星云紫 QWB 纸张图标）；同一打开命令 |
  | `Software\Classes\LumaLeaf.Viewer.APNG` | `APNG image`, `DefaultIcon` `-107`，打开命令相同 |
  | `Software\Classes\LumaLeaf.Viewer.GIF` | `GIF image`, `DefaultIcon` `-108`，打开命令相同 |
  | `Software\Classes\LumaLeaf.Viewer.WEBP` | `WebP image`, `DefaultIcon` `-109`，打开命令相同 |
  | `Software\Classes\LumaLeaf.Viewer.TIFF` | `TIFF image`, `DefaultIcon` `-110`，打开命令相同 |
  | `Software\Classes\LumaLeaf.Viewer.BMP` | `BMP image`, `DefaultIcon` `-111`，打开命令相同 |
  | `Software\Classes\LumaLeaf.Viewer.Image` | 为 v0.1.1 及更早版本已选的默认应用保留的旧 ProgID：默认值 `Image document`；`DefaultIcon` = `"<安装目录>\lumaleaf_viewer.exe",-102`（通用 IMG 纸张图标）；同一打开命令 |
  | `Software\Classes\.png\OpenWithProgids` | 数据为空字符串、名称为 `LumaLeaf.Viewer.PNG` 的值 |
  | `Software\Classes\.jpg\OpenWithProgids`、`.jpeg` | 数据为空字符串、名称为 `LumaLeaf.Viewer.JPEG` 的值 |
  | `Software\Classes\.qwir\OpenWithProgids` | 数据为空字符串、名称为 `LumaLeaf.Viewer.QWIR` 的值 |
  | `Software\Classes\.qwb\OpenWithProgids` | 数据为空字符串、名称为 `LumaLeaf.Viewer.QWB` 的值 |
  | `Software\Classes\.apng\OpenWithProgids` | 数据为空字符串、名称为 `LumaLeaf.Viewer.APNG` 的值 |
  | `Software\Classes\.gif\OpenWithProgids` | 数据为空字符串、名称为 `LumaLeaf.Viewer.GIF` 的值 |
  | `Software\Classes\.webp\OpenWithProgids` | 数据为空字符串、名称为 `LumaLeaf.Viewer.WEBP` 的值 |
  | `Software\Classes\.tif\OpenWithProgids` | 数据为空字符串、名称为 `LumaLeaf.Viewer.TIFF` 的值 |
  | `Software\Classes\.tiff\OpenWithProgids` | 数据为空字符串、名称为 `LumaLeaf.Viewer.TIFF` 的值 |
  | `Software\Classes\.bmp\OpenWithProgids` | 数据为空字符串、名称为 `LumaLeaf.Viewer.BMP` 的值 |
  | `Software\RegisteredApplications` | `LumaLeaf Viewer` = `Software\LumaLeaf\Viewer\Capabilities` |
  | `Software\LumaLeaf\Viewer\Capabilities` | `ApplicationName`、`ApplicationDescription`、`ApplicationIcon`、`InstallPath`，以及把 `.png` → `LumaLeaf.Viewer.PNG`、`.jpg` 与 `.jpeg` → `LumaLeaf.Viewer.JPEG`、`.apng` → `LumaLeaf.Viewer.APNG`、`.gif` → `LumaLeaf.Viewer.GIF`、`.webp` → `LumaLeaf.Viewer.WEBP`、`.tif` → `LumaLeaf.Viewer.TIFF`、`.tiff` → `LumaLeaf.Viewer.TIFF`、`.bmp` → `LumaLeaf.Viewer.BMP`、`.qwir` → `LumaLeaf.Viewer.QWIR`、`.qwb` → `LumaLeaf.Viewer.QWB` 的 `FileAssociations` |

  Windows 仍决定用哪个应用打开文件，并可能向你确认。安装程序绝不改变默认应用。完成页可选打开 `ms-settings:defaultapps` 让你手动选择；该项默认不勾选，静默安装从不运行。

  从 v0.1.1 升级时，仅当此安装仍拥有注册，安装程序才会从五个 `OpenWithProgids` 列表中移除 Viewer 自己的旧 `LumaLeaf.Viewer.Image` 值。旧 ProgID 键与仍指向它的 Explorer 默认选择都会保留，所以已有的默认设置继续可以打开文件，并保持通用 IMG 图标，直到你在 Windows 里为该格式重新选择 Viewer。
- **带所有权的清理。** 不勾选 `openwith` 重装会撤销 Viewer 自己的注册。卸载程序先把记录的 `InstallPath` 与自己的目录比较；仅当此安装仍拥有注册时才移除 Viewer 的条目，安装在其他目录的新副本会保留其注册。清理只删除每个 `OpenWithProgids` 列表中属于 Viewer 的具名值（含各格式 ProgID 与旧 ProgID），不删除整个键，因此第三方“打开方式”项保留。卸载保留你的图片文件、偏好与已有 Windows 默认选择。若 Viewer 当前是某个默认应用，交互安装/卸载会说明 Windows 在另一应用接管前将无法使用该关联并先询问；静默安装按传入的 `/MERGETASKS` 执行且不显示提示。
- **签名。** 安装程序与安装后的 Viewer 可执行文件均未签名。Windows 可能显示发布者确认。SHA-256 只核对下载文件完整性，不是签名。

## 同目录邻居、缩略图与预取

这些功能都在本地、有边界，并且刻意保守：

- **同目录序列。** 打开一张普通栅格图片时，Viewer 先解码并提交画面。之后才考虑以非递归方式列出同一本地目录中的 PNG/JPEG/APNG/GIF/WebP/TIFF/BMP 邻居。自动扩展仅限 Windows 上安全的本地固定盘，以及通过本地访问策略的路径。UNC/网络路径、不是盘符开头的绝对本地路径、重解析点/链接、离线或“打开时召回/访问数据时召回”的占位文件，以及名称命中常见云同步目录（例如 OneDrive、Dropbox、Google Drive、iCloudDrive、Box Sync、PCloud、MEGA Sync、Creative Cloud Files）的路径不会被扩展。这些是保守的名字与属性判断；若策略检查失败或不可用，功能会拒绝扩展，而不是强行读取。QWIR/QWB 工程绝不作为自动邻居加入。被你显式选中、但策略拒绝自动扩展的当前图片本身仍可正常打开。
- **文件访问。** 浏览动画、多页文件或大图时，Viewer 可保持当前文件打开，以便继续读取。切换文件或关闭图片组后释放。页码、播放位置、视口和 SDK 统计信息不写入磁盘。
- **显式选择。** 多选多个文件时，只保留你选的那些文件与顺序，不扩展它们的目录。拖放/打开工程也不会自动加入栅格邻居。
- **缩略图条。** 缩略图条默认隐藏、按需加载。只有缩略图条展开时，才对已挂载的图块通过独立本地 worker 请求缩略图，底层仍用同一个 Quirewise SDK。收起缩略图条或切换组时，Viewer 停止该 worker；内存中的缩略图受默认 32 MiB、128 项的 LRU 限制，重置/关闭时释放。缩略图字节不落盘。
- **邻图预取。** 可选的独立 worker 最多准备安全序列中紧邻当前的前后各一张栅格图，需经过 180 ms 防抖，且只在没有更新请求占用该 worker 时进行。它使用相同的访问策略，不递归子目录，不访问网络/云路径；切换组或关闭时丢弃目标与结果。结果仅保留在内存 LRU 缓存中，不保存缩略图文件或索引。

目录列表只针对图片的直接本地目录；Viewer 不扫描磁盘、不爬取图库、不建立目录索引、不在后台监视文件夹，也不重建历史。如果你通过系统打开对话框显式选择不支持/远程位置的文件，只会正常读取所选的这个文件，不会自动列出其邻居。

## 本地记录

正常使用时，Viewer 只保存一个偏好文件：

`%APPDATA%\LumaLeaf\Viewer\preferences.json`

| 字段 | 保存原因 |
|---|---|
| `version` | 偏好格式版本（`1`）。 |
| `dark` | 记住浅色或深色外观，默认浅色。 |
| `bottomBar` | 记住 `pinned`（固定）或 `auto`（自动隐藏）底栏模式。 |
| `backdrop` | 记住透明图片的衬底：`checker`、`white` 或 `black`。 |

该文件在本地先写同目录临时文件再改名，只保留最新排队保存，不包含文件名、路径、浏览历史、图片尺寸、缩略图或最近条目。能访问你的 Windows 用户配置的人都可以读取它。

通过安装 EXE 安装还会写入程序文件、快捷方式、卸载信息，以及仅在选择上述可选任务时写入前面列出的 HKCU 关联值。这些安装记录保留到卸载或取消任务。偏好文件与图片文件不会放进安装目录，也不会被卸载程序移除。

**旧 `state.json`。** 早期预览把 `recents` 与 `dark` 保存在 `%APPDATA%\LumaLeaf\Viewer\state.json`。当 `preferences.json` 尚不存在时，本版本可能只读取旧 `dark` 作为首次运行外观回退。它**不会**加载、显示、迁移、复制或改写旧最近列表。Viewer 从不修改或删除已有的 `state.json`；新偏好文件存在后，不再读取旧文件。你可以在 Viewer 关闭时自行删除 `state.json` 以移除旧本地记录；这不会删除任何图片或导出副本。Viewer 的偏好与 LumaLeaf Reader 设置相互独立。

## 本地可选诊断

仅用于发布验证：若开发者在启动前显式把环境变量 `LUMALEAF_VIEWER_PERF_LOG` 设为可写文件路径，应用可能向该文件追加本地计时记录（事件名称、经过毫秒数、进程号；帧事件还包含文件 basename、像素尺寸与字节数）。未由启动者显式设置时该选项关闭。它没有界面，不上传任何内容，普通快捷键或安装过程不会启用。

## 网络访问与更新

应用不使用网络：不检查更新、不加载远程图片、不发送遥测、不联系 GitHub。从源码构建以及运行 `flutter pub get` / `flutter build` 需要联网获取 Dart 包与固定 Git 依赖；那是开发行为，不是构建后应用的行为。未来版本若加入任何在线功能，必须在发布前更新本说明。

## 第三方组件

Flutter、LumaLeaf Design 以及插件 `window_manager`、`file_selector`、`desktop_drop`（及其本地平台辅助组件）和 `ffi` 在本应用中只在本地工作。它们不会在 Viewer 的配置中加入账户或远程服务。原生文件对话框与 Windows 窗口管理由操作系统提供。Quirewise Image SDK 在内存中执行解码、编辑与编码；加载器只打开显式 DLL 路径，从不下载库。许可与来源见 [third_party/quirewise](third_party/quirewise) 以及构建后的 `data\licenses\quirewise\`；Flutter 包声明见 `data\flutter_assets\NOTICES.Z`。

## 变更

本说明适用于 LumaLeaf Viewer 0.1.5。若后续变更影响保存的数据、网络行为或分享，必须在同一变更中更新本文档与英文对应版本。

## 图片信息与动画副本

「更多」中的导出只写入新文件。PNG 清理可删除 EXIF、文本与时间块，无法保证清除未知扩展块或画面中的个人信息。编辑器默认仅导出像素。选择保留文本和时间时，副本可能含个人信息。动画预览只留在内存中。
