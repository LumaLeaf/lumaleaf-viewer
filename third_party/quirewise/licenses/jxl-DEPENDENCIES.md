# Dependencies

## Runtime and link dependencies

None. `libquirewise_jxl` links only the C standard library and the compiler
runtime. The public header includes only `<stddef.h>` and `<stdint.h>`.

There are no Quirewise sibling library dependencies: no `quirewise-types`,
`quirewise-core`, `quirewise-image`, `quirewise-pdf`, `quirewise-cli`, SDK or
local internal tooling is required to build, install, test or consume this
package. The CMake config therefore declares no `find_dependency`.

## Build dependencies

| Tool | Minimum | Required for |
|---|---|---|
| C11 compiler (gcc, clang, MSVC, Zig CC) | C11 | library, tests, tools |
| CMake | 3.21 | build, install, package config |
| Ninja (or another CMake generator) | optional | convenience |
| Python 3 | 3.8 | `tests/jxl_tool_test.py`, `scripts/make_sha256sums.py` |

The CTest CLI test is registered only when a Python 3 interpreter is found;
all other tests are pure C.

## Offline reference tools (not build or test dependencies)

The following were used only while authoring fixtures and recording offline
cross-checks; they are not invoked by CMake, CTest or CI:

- ffmpeg 7.1.1 with libjxl (decode/encode cross-checks and reference RGB24)
- ImageMagick 7.1.2 with libjxl 0.11.2 (authoring of deterministic patterns)

No source code, library, generated table, font or binary from those projects
is included in this repository. The committed fixtures are input/output data;
see `tests/data/PROVENANCE.md`.

## Code and table provenance

The decoder is migrated from first-party Quirewise code (Apache-2.0) that previously
lived in `quirewise-image`. The logcount prefix table and the code-length-code
ordering are ISO/IEC 18181-1 format constants that were already present in
that first-party source. The encoder, container unwrapping and package
plumbing are new first-party code in this repository.

## Package contents

Installed files: public header (`include/quirewise/jxl/jxl.h`), library
(`libquirewise_jxl.a` or the platform shared library), CMake package files
(`lib/cmake/QuirewiseJxl/`), `jxltool` where enabled, and the documentation
files (`README.md`, `CHANGELOG.md`, `LICENSE`, `SECURITY.md`,
`DEPENDENCIES.md`, and under `docs/`: `capabilities.md`,
`capability-matrix.json`, `migration.md`, `RELEASING.md`).

The release helper `scripts/make_release.py` and the checksum helper
`scripts/make_sha256sums.py` are source-tree tooling (Python standard library
only) and are not installed as runtime components.
