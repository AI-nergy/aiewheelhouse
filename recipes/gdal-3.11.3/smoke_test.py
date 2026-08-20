"""Verify a built GDAL wheel does what it exists to do. Run against an
interpreter that has the wheel installed and nothing else."""
import sys
from osgeo import gdal, osr

gdal.UseExceptions()
failures = []

opts = gdal.GetDriverByName("GTiff").GetMetadataItem("DMD_CREATIONOPTIONLIST")
if "LERC_ZSTD" not in opts:
    failures.append("LERC_ZSTD missing from GTiff creation options")

try:  # exercises proj.db
    srs = osr.SpatialReference()
    srs.ImportFromEPSG(25832)
    assert srs.GetName()
except Exception as exc:
    failures.append(f"PROJ lookup failed (proj.db not bundled?): {exc}")

try:
    path = "/tmp/gdal_smoke.tif"
    ds = gdal.GetDriverByName("GTiff").Create(
        path, 64, 64, 1, gdal.GDT_Float32,
        options=["COMPRESS=LERC_ZSTD", "MAX_Z_ERROR=0.001"])
    ds = None
    meta = gdal.Open(path).GetMetadata("IMAGE_STRUCTURE")
    if meta.get("COMPRESSION") != "LERC_ZSTD":
        failures.append(f"round-trip compression was {meta.get('COMPRESSION')}")
except Exception as exc:
    failures.append(f"LERC_ZSTD write/read failed: {exc}")

try:
    import numpy
    from osgeo import gdal_array  # noqa: F401
except Exception as exc:
    failures.append(f"gdal_array unusable (numpy ABI mismatch?): {exc}")

for f in failures:
    print(f"FAIL: {f}")
print("all checks passed" if not failures else f"{len(failures)} failure(s)")
sys.exit(1 if failures else 0)