#!/usr/bin/env python3
"""Bundle GDAL_DATA and PROJ_DATA into a delocated GDAL wheel.

delocate vendors the .dylib dependencies into the wheel and rewrites install
names, but it knows nothing about *data* files. libgdal needs share/gdal, and
libproj needs proj.db from share/proj; without them GDAL imports cleanly and
then fails on the first CRS operation with "Cannot find proj.db". Neither path
survives leaving the build machine, so both directories are copied inside the
wheel and GDAL is pointed at them from osgeo/__init__.py.

Usage:
    python bundle_data.py --wheel dist_deloc/GDAL-3.13.2-...whl \\
                          --gdal-data work/prefix/share/gdal \\
                          --proj-data vcpkg_installed/arm64-osx-11/share/proj \\
                          --outdir dist
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

MARKER = "injected by bundle_data.py"

# Appended to osgeo/__init__.py, which by that point has already bound _gdal.
BOOTSTRAP = f'''

# --- {MARKER} --------------------------------------------
# Point GDAL at the data bundled inside this wheel.
#
# Deliberately NOT via os.environ: PROJ_DATA and PROJ_LIB are read by every
# PROJ instance in the process, so setting them here would redirect pyproj's
# and rasterio's own bundled PROJ at this wheel's proj.db, which can break
# them with a database version mismatch. GDAL config options are internal to
# this GDAL instance. CPLSetConfigOption("PROJ_DATA", ...) is supported from
# GDAL 3.7 onwards; GDAL initialises its PROJ search paths from it.
#
# An explicit setting by the user wins, as in rasterio.
def _use_bundled_data():
    import os
    _d = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data")
    _g = os.path.join(_d, "gdal")
    _p = os.path.join(_d, "proj")
    if "GDAL_DATA" not in os.environ and os.path.isdir(_g):
        _gdal.SetConfigOption("GDAL_DATA", _g)
    if ("PROJ_DATA" not in os.environ and "PROJ_LIB" not in os.environ
            and os.path.isdir(_p)):
        _gdal.SetConfigOption("PROJ_DATA", _p)


try:
    _use_bundled_data()
except Exception:   # never make importing osgeo fail over data paths
    pass
finally:
    del _use_bundled_data
# --- end injected block ----------------------------------------------------
'''

SKIP_SUFFIXES = {".cmake", ".pc"}
SKIP_DIRS = {"cmake", "pkgconfig"}


def copy_data(src: Path, dst: Path) -> int:
    """Copy data files from src into dst, skipping build-system cruft."""
    dst.mkdir(parents=True, exist_ok=True)
    count = 0
    for item in src.iterdir():
        if item.is_dir() and item.name in SKIP_DIRS:
            continue
        if item.suffix in SKIP_SUFFIXES:
            continue
        if item.is_dir():
            shutil.copytree(item, dst / item.name, dirs_exist_ok=True)
        else:
            shutil.copy2(item, dst / item.name)
        count += 1
    return count


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--wheel", required=True, type=Path)
    ap.add_argument("--gdal-data", required=True, type=Path,
                    help="GDAL install prefix share/gdal")
    ap.add_argument("--proj-data", required=True, type=Path,
                    help="directory containing proj.db")
    ap.add_argument("--outdir", required=True, type=Path)
    args = ap.parse_args()

    for label, path in (("gdal", args.gdal_data), ("proj", args.proj_data)):
        if not path.is_dir():
            print(f"ERROR: {label} data dir not found: {path}", file=sys.stderr)
            return 1
    if not (args.proj_data / "proj.db").is_file():
        print(f"ERROR: no proj.db in {args.proj_data}", file=sys.stderr)
        return 1

    args.outdir.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        # wheel unpack/pack regenerate RECORD for us, which is why we don't
        # manipulate the zip directly.
        subprocess.run([sys.executable, "-m", "wheel", "unpack",
                        str(args.wheel), "-d", str(tmp)], check=True)

        unpacked = next(tmp.iterdir())
        osgeo = unpacked / "osgeo"
        if not osgeo.is_dir():
            print(f"ERROR: no osgeo/ package inside {args.wheel}", file=sys.stderr)
            return 1

        n = copy_data(args.gdal_data, osgeo / "data" / "gdal")
        print(f"    bundled {n} entries into osgeo/data/gdal")
        n = copy_data(args.proj_data, osgeo / "data" / "proj")
        print(f"    bundled {n} entries into osgeo/data/proj")

        init = osgeo / "__init__.py"
        text = init.read_text()
        if MARKER in text:
            print("    bootstrap already present, leaving it alone")
        else:
            # Appended, not prepended: the block calls _gdal, which
            # osgeo/__init__.py binds partway down the file.
            init.write_text(text + BOOTSTRAP)
            print("    appended data-path bootstrap to osgeo/__init__.py")

        subprocess.run([sys.executable, "-m", "wheel", "pack",
                        str(unpacked), "-d", str(args.outdir)], check=True)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())