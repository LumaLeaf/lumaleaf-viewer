# Bundled Quirewise Image SDK

`quirewise_image_sdk.dll` is a self-contained Windows x64 shared library built from unmodified Quirewise source at the commits below. LumaLeaf Viewer loads it explicitly from `data\quirewise_image_sdk.dll` (or an explicit `LUMALEAF_VIEWER_QWI_LIBRARY` path during development).

## Artifact

| Property | Value |
|---|---|
| File | `quirewise_image_sdk.dll` |
| Size | 2,266,112 bytes |
| SHA-256 | `d0e732b98aeaa557d2af00ade0fb60607b1d45fe0309954553cea6c31f552c47` |
| ABI | 1 |
| Product version | 0.5.0 |
| Capabilities | 52, including read-only input, thumbnails, views, budgets and timelines |
| Exported functions | 116 |
| Direct DLL imports | `KERNEL32.dll`, `msvcrt.dll` |

## Pinned upstream revisions

All repositories are under `https://github.com/Quirewise/` and resolve as `quirewise-<name>` except the SDK (`quirewise-image-sdk`).

| Repository | Commit |
|---|---|
| `quirewise-geometry` | `5fa0afc64da35072c60a266c7cf2b6d6d5777432` |
| `quirewise-vision` | `173cf2df7ffce39729b5f3c1a3ef82e2cd180252` |
| `quirewise-imgproc` | `62658fb2f362f56a8aaf674deebf98e0bd508571` |
| `quirewise-color` | `e8277acf920c2d9338c2bcaac8fbfaa813d040fe` |
| `quirewise-image-sdk` | `e218d6950cf6551d696a6e626fe2b0dc529287fc` |
| `quirewise-image` | `3fc80a2418b4e5a4a2591a1056153390cd0dad4a` |
| `quirewise-pixel` | `11d467f44d102b20f173fac3689c90570ce5b5ab` |
| `quirewise-ir` | `b78748641a7a33cbb0f5fff334f1e35a8b4ac0e8` |
| `quirewise-core` | `8c26df73182608c0a1e4e1cf36b75c4819587a27` |
| `quirewise-types` | `1fd6726668754c5a03e19951185e716d090515b3` |
| `quirewise-deflate` | `711ac74311866914bbfe80c667f421b30d36fc0c` |
| `quirewise-lzma` | `6d30198d0d6ef0b09c6a2ba1737c71b3a88035ee` |
| `quirewise-ccitt` | `a25deed2dd5d49a154c0942189903a04f174b924` |
| `quirewise-bzip2` | `59a8f22baeabee1391f3284d36cf09a44d2c2ec8` |
| `quirewise-png` | `7a82d9737ec37ebb27eb7990773ee4b77c71a79d` |
| `quirewise-jpeg` | `f8fa709c33dd989625fb6bb03c3c204e7758ddc6` |
| `quirewise-jp2` | `220e2027cda1aeb3881426b8589644ee28095d02` |
| `quirewise-tiff` | `00dfdbdeb75c53e54f3d9eb5a9dd275d01685b26` |
| `quirewise-webp` | `d86589098ffbd2f8dc97039a0ebdeb8c031239f2` |
| `quirewise-jxl` | `275c23174d788eb7af81e020b6efca4dbef49166` |
| `quirewise-av1` | `a8aa9709cbc240e3db41f1b8f69bcdeb378a119d` |
| `quirewise-hevc` | `db93472a762d7b093832b3555a1fe4857c72b8b4` |
| `quirewise-heif` | `47370dbe1733620dabb00cda9144ad5e95a6a5e8` |

The Dart binding in the app's `pubspec.yaml` / `pubspec.lock` is pinned to the same `quirewise-image-sdk` commit. `lumaleaf_design` is pinned to `d229d5e279a748c2f7f5d07a48d3d5c818802bc7`.

## Reproduction and verification

The [v0.5.0 Windows x64 ZIP](https://github.com/Quirewise/quirewise-image-sdk/releases/tag/v0.5.0) has SHA-256 `7e14a8284fddf1797b3e2de99be1c707453689591e647206b051b61bfd65fcde`. Viewer links its `static/lib` archives into one DLL. The release's `shared/bin` DLL supplies the export list and requires additional runtime libraries. Its digest in `image-sdk-abi.json` applies only to that upstream DLL.

Run the following from the Viewer root with MSYS2 MinGW-w64 GCC 15.2.0 and GNU Binutils 2.45.1 on PATH. The script verifies the ZIP, links the static libraries and checks the exported SDK names. Compare the resulting SHA-256 with the table above.

```powershell
./tools/link_sdk.ps1 -Archive ./quirewise-image-sdk-0.5.0-windows-x64.zip -OutputDir ./build/sdk
```

`tools/build_engine.ps1` provides a separate source build using MinGW-w64, CMake and Ninja. Pass an empty work directory and a separate output directory. Local toolchains and linker timestamps can change the binary digest. To exercise a rebuild, set `LUMALEAF_VIEWER_QWI_LIBRARY` to its absolute path and run the real-engine and real-browser Flutter tests.

The sequence fixtures and reference pixels in `test/fixtures` come from the release kit's `tests/fixtures/m61` and `tests/fixtures/m64refs`. They cover composed animations, a separate APNG cover, independent TIFF pages and truncated input. Viewer uses the SDK's read-only views for browsing and a separate project for editing. Large still images and pages use scaled overviews and visible regions. The SDK streams supported inputs and can fall back to full decoding for others. `stream-10000x2000.png` is a synthetic grayscale test image with a lighter lower-right quadrant. ICC conversion and exact associated-alpha TIFF output are unavailable.

## Licensing

The release SDK and the components above use Apache-2.0. Their current license texts are identical apart from whitespace and are reproduced in `LICENSE`. The SDK's `NOTICE` accompanies it. The individual `licenses/*-LICENSE.txt` files retain the earlier MIT grants supplied in each upstream `LICENSES/MIT.txt`. Additional dependency and third-party notices are in `licenses/`.
