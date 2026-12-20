# Release notes

Each official Viewer release has a bilingual note at `docs/releases/v<version>.md`, where `<version>` matches `version:` in `pubspec.yaml`. English is the base section; Simplified Chinese follows in the same file. Both sections must describe the same platform, changes, upgrade path, signing status, limitations and source of the Windows x64 portable download.

The manual `Release draft` workflow checks out the existing tag, requires this file, builds and tests the tag, builds the per-user installer with `windows/installer/build.ps1`, verifies its template and isolated associations, packages the installer and portable ZIP with `tools/package_windows.ps1`, and creates a **draft** GitHub Release. It appends a generated asset section containing the exact installer and ZIP filenames, byte sizes and SHA-256s, plus the `SHA256SUMS.txt` filename. Do not hardcode future digests in the note; hashes depend on the built files. `docs/releases/v0.1.0.md` archives the published first release, whose asset was prepared locally before this workflow existed; from v0.1.1 the release has both a setup EXE and a portable ZIP.

To prepare a release:

1. Update the version in `pubspec.yaml` (and lockfile resolution if needed), review the changes, and add `docs/releases/v<version>.md` describing the installer, associations, icon or other user-visible changes, signing status and limitations.
2. Run `flutter analyze --no-fatal-infos`, `flutter test`, and `flutter build windows --release` locally; keep the source/packaging changes in the reviewed commit.
3. Commit and tag `v<version>` on that tested commit; push only the named branch and release tag.
4. Run the **Release draft** workflow manually with the tag and `dry_run: false`. Default `dry_run: true` verifies build/test/package without creating a release.
5. Review both language sections, the generated setup EXE, portable ZIP and `SHA256SUMS.txt`, signing status and limitations in the draft. Publish manually, then download both published assets and recompute their SHA-256s before announcing them. Never silently replace a published asset; use a new patch version instead.

The workflow never code-signs, never publishes a draft automatically, and refuses to modify an already published release. Signing status and manual publication approval remain human responsibilities. The reusable packaging/draft workflow cannot run non-dry for historical tags that predate the workflow; create the first draftable release from a tag that includes it.

---

# 发行说明

每个正式版都在 `docs/releases/v<version>.md` 保存中英文说明，其中 `<version>` 与 `pubspec.yaml` 的 `version:` 一致。同一文件中英文为基础、简体中文紧随其后；两种语言必须对平台、变更、升级路径、签名状态、限制和 Windows x64 便携版下载来源作一致说明。

手动触发的 `Release draft` 工作流检出已有标签、要求存在该说明文件、在该标签上构建并测试，用 `windows/installer/build.ps1` 生成按用户安装器，验证模板与隔离关联，再用 `tools/package_windows.ps1` 打包安装器与便携 ZIP，并创建 GitHub **草稿**发行。它会追加自动生成的资产段落，列出确切的安装器与 ZIP 文件名、字节数、SHA-256 以及 `SHA256SUMS.txt` 文件名。不要在未来的说明中硬编码摘要，哈希取决于构建出的文件。`docs/releases/v0.1.0.md` 归档已发布的首个正式版，其资产在该工作流存在前于本地准备；自 v0.1.1 起发行同时包含安装 EXE 与便携 ZIP。

准备新版本的步骤：

1. 更新 `pubspec.yaml` 版本（必要时重新解析锁定文件），复核变更，并添加 `docs/releases/v<version>.md`。
2. 本地运行 `flutter analyze --no-fatal-infos`、`flutter test` 与 `flutter build windows --release`；把源码与打包改动保留在已审阅的提交中。
3. 在该已测试提交上创建 `v<version>` 标签并提交、推送；只推明确命名的分支与发行标签。
4. 手动运行 **Release draft** 工作流，填写该标签并令 `dry_run: false`。默认 `dry_run: true` 只验证构建/测试/打包，不创建发行。
5. 在草稿中复核两种语言、生成的安装 EXE、便携 ZIP 与 `SHA256SUMS.txt`、签名状态和限制。手动发布后，下载两个公开资产并重新计算 SHA-256，再对外宣布。绝不要静默替换已发布资产；需要修正时使用新的补丁版本。

工作流不进行代码签名、不自动发布草稿，并拒绝修改已发布版本。签名状态与发布批准仍是人工责任。对于早于该工作流的历史标签，可复用工作流不能执行非 dry-run；首个可用草稿发行应来自包含该工作流的标签。
