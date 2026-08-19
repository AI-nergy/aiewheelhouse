# GDAL 3.13.2 with LERC_ZSTD

macOS arm64 wheel for GDAL's Python bindings, built with
`COMPRESS=LERC_ZSTD` support for GeoTIFF/COG.

## Prerequisites

- macOS on Apple Silicon
- Xcode Command Line Tools — `xcode-select --install`
- `brew install cmake ninja swig`
- [uv](https://docs.astral.sh/uv/)
- vcpkg with `VCPKG_ROOT` exported:

```bash
git clone https://github.com/microsoft/vcpkg.git ~/vcpkg
~/vcpkg/bootstrap-vcpkg.sh -disableMetrics
export VCPKG_ROOT="$HOME/vcpkg"
```

## Build

```bash
./build.sh
```

15–25 minutes cold. The wheel lands in `dist/`; the script prints its sha256
and size at the end.

For a clean run:

```bash
rm -rf work vcpkg_installed .venv-build
```

vcpkg also caches outside the repo, in `$VCPKG_ROOT/buildtrees` and
`~/.cache/vcpkg`. Both are safe to delete; leaving them makes rebuilds much
faster.

## Gates

The build fails rather than producing a bad wheel if:

1. a vcpkg dependency is built above `MACOS_TARGET`
2. `LERC_ZSTD` is missing from the built GTiff driver
3. `libgdal` links anything outside the vcpkg tree
4. any binary in the finished wheel is above `MACOS_TARGET`

It ends with a smoke test in a clean environment: writes and reads a
LERC_ZSTD GeoTIFF, does an EPSG lookup (proves `proj.db` was bundled), and
imports `gdal_array` (proves the numpy ABI matches).

## Pinned versions

- `versions.env` — GDAL version and source tarball hash, macOS floor, vcpkg
  triplet, exact Python patch version, build revision
- `vcpkg.json` — dependency list and `builtin-baseline`, the vcpkg commit that
  fixes dependency versions

Bumping GDAL: update `GDAL_VERSION` and `GDAL_SHA256` (`shasum -a 256` of the
release tarball) and rebuild.

The Python pin is exact on purpose. The wheel's macOS floor is inherited from
the interpreter's own deployment target, which can't be lowered at build time,
so a floating `3.13` could silently raise it. `--python-preference only-managed`
keeps uv from picking up a Homebrew Python for the same reason.

## Notes

- The wheel bundles `share/gdal` and `share/proj` and sets `GDAL_DATA`,
  `PROJ_DATA` and `PROJ_LIB` from `osgeo/__init__.py`. delocate vendors
  dylibs but not data files; without this, any CRS operation fails with
  "Cannot find proj.db".
- The bindings are ABI-locked to one Python minor version (`cp313`) and to
  arm64. Intel Macs and other Python versions need separate builds.
- `rasterio` and `fiona` bundle their own libgdal and ignore this wheel
  entirely. Code that needs LERC_ZSTD must go through `osgeo`.
- GDAL's release tarball does not ship the SWIG-generated bindings (only the
  PyPI sdist does), which is why `swig` is a build prerequisite.

