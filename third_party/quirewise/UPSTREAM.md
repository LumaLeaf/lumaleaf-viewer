# Bundled Quirewise Image SDK

`quirewise_image_sdk.dll` is a self-contained Windows x64 shared library built from unmodified Quirewise source at the commits below. LumaLeaf Viewer loads it explicitly from `data\quirewise_image_sdk.dll` (or an explicit `LUMALEAF_VIEWER_QWI_LIBRARY` path during development).

## Artifact

| Property | Value |
|---|---|
| File | `quirewise_image_sdk.dll` |
| Size | 2,216,589 bytes |
| SHA-256 | `899bc5a42026c41ad1cf22369bb615d515fc2967b11f1d8cb6c10b05199c986d` |
| ABI | 1 |
| Product version | 0.2.0 (M3 slice) |
| Capabilities | 19 (`open.*`, `edit.*`, `snapshot.immutable`, `render.rgba8`, `encode.*`, `save.ir.*`, `diagnostics.*`) |
| Direct DLL imports | `KERNEL32.dll`, `msvcrt.dll` |

## Pinned upstream revisions

All repositories are under `https://github.com/Quirewise/` and resolve as `quirewise-<name>` except the SDK (`quirewise-image-sdk`).

| Repository | Commit |
|---|---|
| `quirewise-image-sdk` | `9fca67619174ed94f624aad463fa885c9d9cd879` |
| `quirewise-image` | `65e11a4e754a86e58dd9e202c06c789a1f2da366` |
| `quirewise-pixel` | `572794d86df03cb363a5341090468a2329de6402` |
| `quirewise-ir` | `7d16b1da12b2d6447624787eef590e53a4c90a1d` |
| `quirewise-core` | `232e725797d0fdc0d810b8c09fb674855014ba51` |
| `quirewise-types` | `380fe81511b4aad8e77e5c7d6029c181fa32c3a6` |
| `quirewise-deflate` | `53abba8e0a78ddf522d8b591f72ffc6e26ebab71` |
| `quirewise-lzma` | `40b2fead02b48cc5b50c37073c58b2f6f15a18c5` |
| `quirewise-ccitt` | `1beac9862ef47df238d4ac79b6a9610036357fb1` |
| `quirewise-bzip2` | `cac872bd7b1e982efea889b930c40acd9d45b10b` |
| `quirewise-png` | `7a8d513f80557603cf3e8530e37f603a9aeac025` |
| `quirewise-jpeg` | `1aa43574c968a9a89c46f073d5398a9dae0a625c` |
| `quirewise-jp2` | `7d34e8552bcc17deb0c9ecfade8ac631db3e7f4e` |
| `quirewise-tiff` | `36b6b8e15773e4cf1336db43f18aafacd61d408d` |
| `quirewise-webp` | `c81d51dd1c76c5a907baeef3023af45cfccdde1f` |
| `quirewise-jxl` | `741ff934aa109d04056ea4f015b9cc02b695573b` |
| `quirewise-av1` | `fae12ff8716797de5b024bcd715b3dabef49ab73` |
| `quirewise-hevc` | `97faf627edc9cd47e96421f4ead6c30275267f8d` |
| `quirewise-heif` | `7882eb361d8f95ab430b6c13d1a6fed3d6845c0c` |

The Dart binding in the app's `pubspec.yaml` / `pubspec.lock` is pinned to the same `quirewise-image-sdk` commit. `lumaleaf_design` is pinned to `d229d5e279a748c2f7f5d07a48d3d5c818802bc7`.

## Build recipe

The recorded build used Windows x64, MSYS2 MinGW-w64 GCC 15.2.0 (g++ for C++-capable CMake configure), CMake 3.29.2 and Ninja 1.12.0. `tools/build_engine.ps1` automates this recipe; dependencies are cloned into a scratch work directory and are not committed to this repository. The script was run end-to-end from fresh checkouts; its rebuilt DLL reports the same identity, ABI, version and capability list. A rebuilt DLL can have a different SHA-256 from the bundled file because the final SDK link is not timestamp-normalized, so compare behaviour and ABI rather than assuming a byte-identical rebuild.

1. Build and install the three provider packages in order `av1`, `hevc`, `heif` into a shared prefix with:

   ```powershell
   cmake -S <source> -B <build>/<dep> -G Ninja -DCMAKE_BUILD_TYPE=Release `
     -DCMAKE_C_COMPILER=<gcc.exe> -DCMAKE_CXX_COMPILER=<g++.exe> `
     -DBUILD_TESTING=OFF -DCMAKE_PREFIX_PATH=<prefix> -DCMAKE_INSTALL_PREFIX=<prefix>
   cmake --build <build>/<dep> --parallel 6
   cmake --install <build>/<dep>
   ```

2. Configure the SDK shared build against the provider prefix. The superbuild source options make Image, Pixel and IR (and Image's remaining codec packages) part of the same Ninja build:

   ```powershell
   cmake -S <sources>/quirewise-image-sdk -B <build>/sdk -G Ninja -DCMAKE_BUILD_TYPE=Release `
     -DCMAKE_C_COMPILER=<gcc.exe> -DCMAKE_CXX_COMPILER=<g++.exe> `
     -DCMAKE_PREFIX_PATH=<prefix> -DCMAKE_INSTALL_PREFIX=<install> `
     -DQUIREWISE_IMAGE_SDK_BUILD_SHARED=ON -DQUIREWISE_IMAGE_SDK_BUILD_TESTS=OFF `
     -DBUILD_TESTING=OFF `
     -DQUIREWISE_IMAGE_SOURCE_DIR=... -DQUIREWISE_PIXEL_SOURCE_DIR=... `
     -DQUIREWISE_IR_SOURCE_DIR=... -DQUIREWISE_CORE_SOURCE_DIR=... `
     -DQUIREWISE_TYPES_SOURCE_DIR=... -DQUIREWISE_DEFLATE_SOURCE_DIR=... `
     -DQUIREWISE_LZMA_SOURCE_DIR=... -DQUIREWISE_CCITT_SOURCE_DIR=... `
     -DQUIREWISE_BZIP2_SOURCE_DIR=... -DQUIREWISE_PNG_SOURCE_DIR=... `
     -DQUIREWISE_JPEG_SOURCE_DIR=... -DQUIREWISE_JP2_SOURCE_DIR=... `
     -DQUIREWISE_TIFF_SOURCE_DIR=... -DQUIREWISE_WEBP_SOURCE_DIR=... `
     -DQUIREWISE_JXL_SOURCE_DIR=...
   cmake --build <build>/sdk --target quirewise_image_sdk --parallel 6
   cmake --install <build>/sdk
   ```

   Image (including its optional `ImageIr` dialect), Pixel and IR are built statically into the shared SDK target. The SDK's own export list exposes only `qwi_*` symbols, and the MinGW link uses `-static` so the DLL imports only Windows system runtime libraries. No PDF or PDF SDK target participates.

## Validation and known upstream caveat

- The upstream Dart CLI in `examples/dart` was run against this DLL: `capabilities` reports identity `quirewise_image_sdk`, ABI 1, version 0.2.0, the same SHA-256, and 19 capabilities; `demo` completes with `demo: OK (ABI 1, 0.2.0)`.
- Viewer's `test/real_engine_test.dart` exercises this exact DLL through the worker isolate: transparent PNG, grayscale/undo, JPEG EXIF diagnostics with no orientation application, rotate/scale/crop, PNG and opaque JPEG export, fidelity-loss on transparent JPEG, QWIR/QWB save/reopen and sharing, unsupported animated/16-bit PNG, and lifecycle checks.
- The upstream C test targets were not run in this Windows build. Upstream `tests/native/qwi_lifecycle_test.c` calls `qwi_render((const QwiSnapshot *)project, &unused)` with `unused` declared as `QwiSnapshot *`; GCC 15 rejects that test code with `-Wincompatible-pointer-types` before linking. No upstream source or test was modified for this bundle. The limitation concerns the upstream test fixture on this compiler, not the DLL loaded by Viewer.

## Licence

The SDK and the listed Quirewise components are MIT-licensed. `LICENSE` and `NOTICE` from the SDK are in this folder; the component license texts and available third-party notices are in `licenses/`. `THIRD_PARTY_NOTICES.md` from AV1 and HEIF is included where upstream provides it.
