# Bundled Quirewise Image SDK

`quirewise_image_sdk.dll` is a self-contained Windows x64 shared library built from unmodified Quirewise source at the commits below. LumaLeaf Viewer loads it explicitly from `data\quirewise_image_sdk.dll` (or an explicit `LUMALEAF_VIEWER_QWI_LIBRARY` path during development).

## Artifact

| Property | Value |
|---|---|
| File | `quirewise_image_sdk.dll` |
| Size | 2,531,736 bytes |
| SHA-256 | `5a18e2d904c9535f2705d18ab5d64621a8cb36a62c6033b73cbb283f2fd71e24` |
| ABI | 1 |
| Product version | 0.4.0 |
| Capabilities | 45, including read-only input, thumbnails, views, budgets and timelines |
| Exported functions | 91 |
| Direct DLL imports | `KERNEL32.dll`, `msvcrt.dll` |

## Pinned upstream revisions

All repositories are under `https://github.com/Quirewise/` and resolve as `quirewise-<name>` except the SDK (`quirewise-image-sdk`).

| Repository | Commit |
|---|---|
| `quirewise-image-sdk` | `b34905d94a5a38f36429516c8a6f565f62548381` |
| `quirewise-image` | `a6347592f4a5be14c5e089dfc5fe14c188eccce9` |
| `quirewise-pixel` | `274942c3ab05286fa34221a8edb858bc4926be64` |
| `quirewise-ir` | `b78748641a7a33cbb0f5fff334f1e35a8b4ac0e8` |
| `quirewise-core` | `8c26df73182608c0a1e4e1cf36b75c4819587a27` |
| `quirewise-types` | `1fd6726668754c5a03e19951185e716d090515b3` |
| `quirewise-deflate` | `711ac74311866914bbfe80c667f421b30d36fc0c` |
| `quirewise-lzma` | `6d30198d0d6ef0b09c6a2ba1737c71b3a88035ee` |
| `quirewise-ccitt` | `a25deed2dd5d49a154c0942189903a04f174b924` |
| `quirewise-bzip2` | `59a8f22baeabee1391f3284d36cf09a44d2c2ec8` |
| `quirewise-png` | `fe50792b04ae8328ea3763b3ceaff9db87a3e87f` |
| `quirewise-jpeg` | `28c40817f139e55fffbaa07276955b82a4ffe13b` |
| `quirewise-jp2` | `220e2027cda1aeb3881426b8589644ee28095d02` |
| `quirewise-tiff` | `6644d704968cd304ca4285177e8c009846a8af2c` |
| `quirewise-webp` | `6c8610cc0d168d83449285807c518b726917316b` |
| `quirewise-jxl` | `275c23174d788eb7af81e020b6efca4dbef49166` |
| `quirewise-av1` | `a8aa9709cbc240e3db41f1b8f69bcdeb378a119d` |
| `quirewise-hevc` | `db93472a762d7b093832b3555a1fe4857c72b8b4` |
| `quirewise-heif` | `47370dbe1733620dabb00cda9144ad5e95a6a5e8` |

The Dart binding in the app's `pubspec.yaml` / `pubspec.lock` is pinned to the same `quirewise-image-sdk` commit. `lumaleaf_design` is pinned to `d229d5e279a748c2f7f5d07a48d3d5c818802bc7`.

## Reproduction and verification

The bundled DLL comes from `shared/bin` in the [v0.4.0 Windows x64 release](https://github.com/Quirewise/quirewise-image-sdk/releases/tag/v0.4.0). The archive SHA-256 is `470815eb6150a5ae6dc58df785c32ce35ab5e02fbea4fd98df74a411ce1d8ff6`. Compare the ZIP with `SHA256SUMS`, its DLL with `image-sdk-abi.json`, and the commits above with `artifact-manifest.json`.

`tools/build_engine.ps1` provides a separate source build using MinGW-w64, CMake and Ninja. Pass an empty work directory and a separate output directory. Local toolchains and linker timestamps can change the binary digest. To exercise a rebuild, set `LUMALEAF_VIEWER_QWI_LIBRARY` to its absolute path and run the real-engine and real-browser Flutter tests.

The sequence fixtures and reference pixels in `test/fixtures` come from the release kit's `tests/fixtures/m61` and `tests/fixtures/m64refs`. They cover composed animations, a separate APNG cover, independent TIFF pages and truncated input. Viewer uses the SDK's read-only views for browsing and a separate project for editing. Large still images and pages use scaled overviews and visible regions. The SDK streams supported inputs and can fall back to full decoding for others. `stream-10000x2000.png` is a synthetic grayscale test image with a lighter lower-right quadrant. ICC conversion and exact associated-alpha TIFF output are unavailable.

## Licensing

The release SDK and the components above use Apache-2.0. Their current license texts are identical apart from whitespace and are reproduced in `LICENSE`. The SDK's `NOTICE` accompanies it. The individual `licenses/*-LICENSE.txt` files retain the earlier MIT grants supplied in each upstream `LICENSES/MIT.txt`. Additional dependency and third-party notices are in `licenses/`.
