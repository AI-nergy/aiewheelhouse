#!/usr/bin/env bash
# Build a self-contained macOS arm64 GDAL wheel with LERC_ZSTD support.
#
# Dependencies come from vcpkg built against MACOS_TARGET, so the wheel's
# platform tag is honest. GDAL's internal libtiff/libgeotiff/LERC copies
# supply the codec that Homebrew's system libtiff lacks.
#
# Requires: Xcode CLT, cmake, ninja, swig, uv, vcpkg (VCPKG_ROOT set).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/versions.env"
: "${VCPKG_ROOT:?set VCPKG_ROOT to your vcpkg checkout}"

WORK="$HERE/work"
PREFIX="$WORK/prefix"
SRC="$WORK/gdal-$GDAL_VERSION"
VCPKG_TREE="$HERE/vcpkg_installed/$VCPKG_TRIPLET"
VENV="$HERE/.venv-build"
PY="$VENV/bin/python"
OUT="$HERE/../../dist/$(basename "$HERE")"

export MACOSX_DEPLOYMENT_TARGET="$MACOS_TARGET"

# --- python build env (uv) -------------------------------------------------
uv python install "$PY_VERSION"
uv venv --python "$PY_VERSION" --python-preference only-managed "$VENV"
uv pip install --python "$PY" -q 'numpy>=2' setuptools wheel delocate "swig==$SWIG_VERSION"

# --- dependencies via vcpkg -----------------------------------------------
( cd "$HERE" && vcpkg install --triplet "$VCPKG_TRIPLET" --overlay-triplets=./triplets )

echo "==> Checking dependency deployment targets"
bad=0
for f in "$VCPKG_TREE"/lib/*.dylib; do
  v="$(vtool -show-build "$f" 2>/dev/null | awk '/minos/{print $2}')"
  [ "$v" = "$MACOS_TARGET" ] || { echo "  $(basename "$f") minos=$v"; bad=1; }
done
[ "$bad" -eq 0 ] || { echo "FAIL: dependency above MACOS_TARGET=$MACOS_TARGET" >&2; exit 1; }

# --- GDAL source ----------------------------------------------------------
mkdir -p "$WORK"
[ -f "$WORK/gdal.tar.gz" ] || curl -fsSL -o "$WORK/gdal.tar.gz" \
  "https://github.com/OSGeo/gdal/releases/download/v$GDAL_VERSION/gdal-$GDAL_VERSION.tar.gz"
echo "$GDAL_SHA256  $WORK/gdal.tar.gz" | shasum -a 256 -c -
rm -rf "$SRC" && tar xzf "$WORK/gdal.tar.gz" -C "$WORK"

shopt -s nullglob
for p in "$HERE"/patches/*.patch; do
  echo "==> Applying $(basename "$p")"
  ( cd "$SRC" && patch -p1 < "$p" )
done
shopt -u nullglob

# --- configure and build --------------------------------------------------
rm -rf "$WORK/build" "$PREFIX"
cmake -S "$SRC" -B "$WORK/build" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DCMAKE_TOOLCHAIN_FILE="$VCPKG_ROOT/scripts/buildsystems/vcpkg.cmake" \
  -DVCPKG_TARGET_TRIPLET="$VCPKG_TRIPLET" \
  -DSWIG_EXECUTABLE="$VENV/bin/swig" \
  -DVCPKG_MANIFEST_MODE=OFF \
  -DVCPKG_INSTALLED_DIR="$HERE/vcpkg_installed" \
  -DCMAKE_PREFIX_PATH="$VCPKG_TREE" \
  -DCMAKE_IGNORE_PREFIX_PATH=/opt/homebrew \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOS_TARGET" \
  -DBUILD_SHARED_LIBS=ON \
  -DGDAL_USE_EXTERNAL_LIBS=OFF \
  -DGDAL_USE_TIFF_INTERNAL=ON \
  -DGDAL_USE_GEOTIFF_INTERNAL=ON \
  -DGDAL_USE_LERC_INTERNAL=ON \
  -DGDAL_USE_PNG_INTERNAL=ON \
  -DGDAL_USE_ZSTD=ON \
  -DGDAL_USE_PROJ=ON \
  -DGDAL_USE_GEOS=ON \
  -DGDAL_USE_SQLITE3=ON \
  -DGDAL_USE_CURL=ON \
  -DGDAL_USE_EXPAT=ON \
  -DGDAL_USE_ZLIB=ON \
  -DGDAL_USE_JPEG=ON \
  -DBUILD_PYTHON_BINDINGS=ON \
  -DBUILD_JAVA_BINDINGS=OFF \
  -DBUILD_CSHARP_BINDINGS=OFF \
  -DBUILD_TESTING=OFF \
  -DPython_EXECUTABLE="$PY"

cmake --build "$WORK/build" -j"$(sysctl -n hw.ncpu)"
cmake --install "$WORK/build"

echo "==> Verifying LERC_ZSTD in the built driver"
if ! caps="$(DYLD_LIBRARY_PATH="$PREFIX/lib:$VCPKG_TREE/lib" \
             "$PREFIX/bin/gdalinfo" --format GTiff 2>&1)"; then
  echo "FAIL: could not run gdalinfo:" >&2; echo "$caps" >&2; exit 1
fi
grep -q LERC_ZSTD <<<"$caps" \
  || { echo "FAIL: LERC_ZSTD absent; internal libtiff wiring broken" >&2; exit 1; }

echo "==> Verifying libgdal links nothing unexpected"
if otool -L "$PREFIX"/lib/libgdal.dylib \
   | grep -vE 'vcpkg_installed|@rpath|/usr/lib/|/System/|libgdal' | grep .; then
  echo "FAIL: unexpected link above" >&2; exit 1
fi

# --- wheel ---------------------------------------------------------------
cmake --build "$WORK/build" -j"$(sysctl -n hw.ncpu)" --target python_wheel

rm -rf "$WORK/dist_deloc"
DYLD_LIBRARY_PATH="$WORK/build:$PREFIX/lib:$VCPKG_TREE/lib" \
  "$VENV/bin/delocate-wheel" -v --require-archs arm64 \
  -w "$WORK/dist_deloc" "$WORK"/build/swig/python/dist/*.whl

mkdir -p "$OUT" && rm -f "$OUT"/*.whl
"$PY" "$HERE/bundle_data.py" \
  --wheel "$(echo "$WORK"/dist_deloc/*.whl)" \
  --gdal-data "$PREFIX/share/gdal" \
  --proj-data "$VCPKG_TREE/share/proj" \
  --outdir "$OUT"

WHEEL="$(echo "$OUT"/*.whl)"

# --- verify the artifact -------------------------------------------------
echo "==> Checking wheel deployment targets"
rm -rf "$WORK/verify" && "$PY" -m wheel unpack "$WHEEL" -d "$WORK/verify"
bad=0
for f in "$WORK"/verify/*/osgeo/*.so "$WORK"/verify/*/osgeo/.dylibs/*.dylib; do
  v="$(vtool -show-build "$f" 2>/dev/null | awk '/minos/{print $2}')"
  [ "$v" = "$MACOS_TARGET" ] || { echo "  $(basename "$f") minos=$v"; bad=1; }
done
[ "$bad" -eq 0 ] || { echo "FAIL: wheel contains binaries above $MACOS_TARGET" >&2; exit 1; }

echo "==> Smoke testing in a clean environment"
rm -rf "$WORK/smoke"
uv venv --python "$PY_VERSION" --python-preference only-managed "$WORK/smoke"
uv pip install --python "$WORK/smoke/bin/python" -q "$WHEEL" 'numpy>=2'
"$WORK/smoke/bin/python" "$HERE/smoke_test.py"

echo
echo "Built:  $WHEEL"
echo "sha256: $(shasum -a 256 "$WHEEL" | cut -d' ' -f1)"
echo "size:   $(du -h "$WHEEL" | cut -f1)"
echo "vcpkg baseline: $(grep -o '"builtin-baseline"[^,]*' "$HERE/vcpkg.json")"