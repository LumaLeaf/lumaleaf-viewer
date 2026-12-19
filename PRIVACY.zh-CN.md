# LumaLeaf Viewer 隐私说明

[English](PRIVACY.md) · 简体中文 · [Viewer](README.zh-CN.md)

LumaLeaf Viewer 0.1.0 在你的电脑上打开并编辑图片。它不需要账户，也不会发起网络请求。LumaLeaf 不会从应用收到图片、缩略图、文件名、路径、使用事件或崩溃报告。

## 你电脑上的文件

- **打开的文件**会被读入内存并在本地解码。Viewer 不会以写入方式打开源文件。旋转、裁剪、缩放、灰度、复制与撤销只改变当前标签的内存会话。
- **导出文件**只会在你于 Windows 保存对话框中选择格式和保存位置后写入。已打开的源文件路径会被拒绝。若选择了其他已存在的文件，标准 Windows 对话框会先询问是否替换。导出时的临时文件位于目标文件旁，编码或写入失败时会被删除。
- **窗口与剪贴板。** 文件名会显示在标签页和 Windows 窗口标题栏中，这是由你的 Windows 配置提供的；Viewer 不会将其发送到任何地方。0.1.0 界面不提供复制到剪贴板或分享操作。

## 本地记录

Viewer 只保存一个 JSON 文件：

`%APPDATA%\LumaLeaf\Viewer\state.json`

| 字段 | 保存原因 |
|---|---|
| `dark` | 记住浅色/深色选择。默认浅色。 |
| `recents[].path` | 让最近条目可以重新打开本地文件。 |
| `recents[].title` | 不打开文件即可显示文件名。 |
| `recents[].width`、`recents[].height` | 显示上次已知的像素尺寸。 |
| `recents[].source` | 显示格式徽标（`png`、`jpeg`、`qwir`、`qwb`）。 |
| `recents[].updatedAt` | 排序条目并显示相对时间。 |
| `version` | 此状态文件的格式版本（`1`）。 |

最多保留 40 条最近记录。文件可能包含会透露文件夹名称的路径，任何能访问你的 Windows 配置的人都可以读取它。Viewer 不会扫描文件夹或磁盘来重建列表。

如需移除数据：

- 在主页点击条目上的关闭按钮移除单条，或使用“最近查看”旁的菜单 →“清除最近记录”；
- 在 Viewer 关闭时删除 `%APPDATA%\LumaLeaf\Viewer\state.json`，可同时重置最近记录与外观偏好。

清除最近记录或状态文件不会删除图片文件或已导出的副本。此文件不与 LumaLeaf Reader 共享；Reader 的设置保存在 `%APPDATA%\LumaLeaf` 下的其他位置。

## 网络访问与更新

应用不使用网络：不检查更新，不加载远程图片，不发送遥测，也不联系 GitHub。从源码构建以及运行 `flutter pub get` / `flutter build` 需要联网获取 Dart 包与固定版本的 Git 依赖；这属于开发操作，不是已构建应用的运行行为。如果未来某个版本增加任何在线功能，必须在发布前先更新本说明。

## 第三方组件

Flutter、LumaLeaf Design 以及插件 `window_manager`、`file_selector`、`desktop_drop` 在本应用中只在本地工作，不会在 Viewer 的配置下增加账户或远程服务。Quirewise Image SDK 在内存中完成解码、编辑与编码；加载器只打开显式指定的 DLL 路径，绝不会下载库文件。许可与来源细节见 [third_party/quirewise](third_party/quirewise) 以及构建产物中的 `data\licenses\quirewise\` 文件夹。Flutter 的包声明位于 `data\flutter_assets\NOTICES.Z`。

## 变更

本说明适用于 LumaLeaf Viewer 0.1.0 源码预览。若后续更改影响保存的数据、联网行为或分享方式，必须在同一次更改中同步更新本文与英文版本。
