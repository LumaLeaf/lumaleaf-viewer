# Third-party components, dependency boundary and licence facts

This product repository is Apache-2.0-licensed (see [LICENSE](../LICENSE)). It does
**not** vendor its Quirewise dependencies: they are built and installed
separately as CMake packages and linked at build time.
[native/sources.lock.json](../native/sources.lock.json) records the exact
public commits used for the 0.5.0 release build.

## Dependency boundary

| Dependency | Role in this SDK | Direct? | Linked/needed in shared build |
|---|---|---|---|
| `Quirewise::Image` (`libraries/quirewise-image`, 0.10.0) | PNG **and JPEG** pixel decode/encode through the public `quirewise/image/pixels.h` API (`qwimage_pixels_decode_ex`, `qwimage_pixels_encode_ex`, RGB24/GRAY8, `QWIMAGE_ENCODE_JPEG`) | yes | `libquirewise_image.so` |
| `Quirewise::ImageIr` (optional target of the same Image package; requires `QUIREWISE_IMAGE_BUILD_IR_DIALECT=ON`) | `qwir_image_register_dialect()` and the `org.quirewise.image` v1 type declarations when saving/opening QWIR/QWB | yes (part of the Image package) | `libquirewise_image_ir.so` |
| `Quirewise::Pixel` (`libraries/quirewise-pixel`, ABI 1) | Direct dependency in the link set; ABI 1 grayscale uses the same documented integer luma rule directly and references no Pixel symbol | yes | in link set; dropped from `DT_NEEDED` by `--as-needed` because unused |
| `Quirewise::Ir` (`libraries/quirewise-ir`, prototype 0.1.0, ABI 1) | `QwirContext`/`QwirSnapshot`/transactions and the QWIR text + QWB binary codecs | yes | `libquirewise_ir.so` |
| `Quirewise::ImgProc` (`libraries/quirewise-imgproc`, 0.1.0, Apache-2.0) | Generic pixel transforms used by Image (including arbitrary-angle edit rotation); the SDK uses Image's public edit API, not ImgProc directly | transitive only | loaded through `libquirewise_image.so` |
| `Quirewise::Vision` (`libraries/quirewise-vision`, 0.1.0, Apache-2.0) | Scan detection backend used by Image's scan session; the SDK does not call Vision directly | transitive only | loaded through `libquirewise_image.so` |
| `Quirewise::Png`, `Quirewise::Jpeg` (`libquirewise_jpeg.so`) and other Image dependencies (Core, Types, Geometry, Color, Deflate, Lzma, Ccitt, Bzip2, Jp2, Tiff, Webp, Jxl, Heif, …) | Transitive dependencies of `Quirewise::Image`; PNG and JPEG codecs used by Image for our encode/decode | transitive only | loaded transitively through `libquirewise_image.so` |
| PDF, PDF SDK, CLI (`quirewise-pdf`, `quirewise-pdf-sdk`, `quirewise-cli`) | none — no include, link dependency, runtime call or symbol | **no** | **not present** |

Verification of the boundary (Linux shared build, ABI 1): `readelf -d
libquirewise_image_sdk.so` shows direct `NEEDED` entries
`libquirewise_image.so`, `libquirewise_image_ir.so`, `libquirewise_ir.so`,
`libm.so.6`, `libc.so.6` and the dynamic loader; Image may load ImgProc and
Vision (and their dependencies) transitively. `nm -D --defined-only` on the
SDK's own library lists exactly the 116 public `qwi_*` symbols at 0.5.0; no
upstream symbol is re-exported by the SDK. The SDK adds no direct `pdf` or CLI
dependency. Vision's scan symbols are distinct from the PDF SDK surface
(its version helpers are `qwvis_version_string`/`qwvis_abi_version`), and its
exported symbol set does not otherwise overlap PDF Native. The Dart binding
depends only on the Dart package `ffi` at runtime (and `test`, `lints` for
development); Flutter is not a dependency.

The native public header includes no upstream header: it uses only
`<stddef.h>` and `<stdint.h>`. The native CMake configure requires a
`QuirewiseImage` package whose `Quirewise::ImageIr` target exists; a baseline
Image prefix that predates the dialect target is rejected with an explicit
`FATAL_ERROR` naming the missing target.

## License facts for upstream components

These are facts read from the dependency repositories at verification time;
they are not a legal opinion.

| Component | Licence evidence |
|---|---|
| `libraries/quirewise-image` (Image, 0.10.0) | `LICENSE`: Apache-2.0 ("Copyright (c) 2026 Quirewise contributors"). The optional `ImageIr` target is source added in the same repository (`include/quirewise/image/image_ir.h`, `src/ir/image_ir.c`) and is covered by that repository's Apache-2.0 `LICENSE`. |
| `libraries/quirewise-pixel` (Pixel 1.0.0, ABI 1) | `LICENSE`: Apache-2.0. |
| `libraries/quirewise-png` | `LICENSE`: Apache-2.0. |
| `libraries/quirewise-imgproc`, `quirewise-vision` (both 0.1.0) | `LICENSE`: Apache-2.0. |
| `libraries/quirewise-geometry`, `quirewise-color` | `LICENSE`: Apache-2.0. |
| `libraries/quirewise-core`, `quirewise-types`, `quirewise-deflate` (inspected transitive packages) | Each has an Apache-2.0 `LICENSE`. |
| `libraries/quirewise-ir` (IR prototype 0.1.0, ABI 1) | `LICENSE`: Apache-2.0 ("Copyright (c) 2026 Quirewise contributors"). Its prototype status and unverified platform matrix remain as documented. |

### Quirewise IR licensing note

This SDK links `Quirewise::Ir`, uses its QWIR/QWB codecs and therefore depends
on that Apache-2.0-licensed prototype. The reviewed native dependency set is
Apache-2.0-compatible; third-party assets and other repositories retain their own
licenses. A tagged release and external distribution still require the
reviewed Check release gate and evidence.

## Dart packages

`bindings/dart/pubspec.yaml` declares:

* `ffi` (runtime dependency, resolved to 2.2.0 in the tested run) — BSD-3-Clause.
* `test` (dev), `lints` (dev) and their transitive packages — BSD-3-Clause
  (some MIT/BSD transitive packages), fetched by `dart pub get` from pub.dev.

They are not vendored in this repository. The `examples/dart` package depends
on `quirewise_image` by path and `lints` for development only. No Flutter or
third-party native codec is a Dart dependency.

## Test fixtures and sample data

No third-party sample files are included (all images are synthetic patterns
created for these tests). Fixtures under `tests/fixtures/` are original:

* PNG/APNG binaries and the hand-written host QWIR text fixture
  (`host-32x16.qwir`) are generated by `tests/tools/gen_fixtures.py` using only
  the Python standard library (`struct`, `zlib`, `binascii`).
* `host-32x16.qwb` is produced from `host-32x16.qwir` by
  `tests/tools/make_host_qwb.c` using only the public `Quirewise::ImageIr`
  dialect and IR text/binary codecs; the helper is in the repository so the
  binary fixture is reproducible.
* The M3 JPEG fixtures (`jpeg-*.jpg`, 13 files) are produced at development
  time by `tests/tools/gen_jpeg_fixtures.py`, which imports **Pillow 12.3.0**
  to encode the baseline pattern / grey / solid-red / EXIF-orientation /
  XMP / progressive JPEGs and then derives the truncated, zero-dimension,
  bad-precision, SOI-only and corrupt-scan fixtures by deterministic byte
  edits. Pillow is a **fixture-generation tool only**: it is not a build,
  install, runtime or test-time dependency of the SDK or Dart package, and it
  is not linked or shipped. Pillow is distributed under the MIT-CMU (HPND)
  licence; the generated JPEGs are committed, and no Pillow source or sample
  image is vendored here.
* C and Dart tests also construct rasters and malformed documents in code.

## Build-time tooling

CMake ≥ 3.21, a C11/C++17 compiler, the workspace's installed Quirewise CMake
packages, and (for the Dart tests) the Dart SDK ≥ 3.11 and a pub cache/network
for `ffi`/`test`/`lints`. Python is needed only to regenerate fixtures, not to
build or test; the JPEG generator additionally needs Pillow, while the
PNG/QWIR generator uses only the standard library.
