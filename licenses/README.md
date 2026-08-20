# Third-party components

Wheels in this repository bundle the following. Licence texts are in this
directory.

| Component | Licence | Form |
|---|---|---|
| GDAL | MIT | libgdal, dynamically linked |
| PROJ | MIT | dylib + proj.db data |
| GEOS | **LGPL-2.1** | dylib, dynamically linked |
| libtiff (internal, same text as tiff.txt), libgeotiff, LERC, libpng, giflib, shapelib, qhull, json-c, libopencad | permissive — see individual texts | compiled into libgdal |
| SQLite | public domain | dylib |
| curl, expat, zlib, xz/liblzma, libjpeg-turbo, OpenSSL | permissive (see texts) | dylibs |
| Zstandard | BSD-3-Clause (dual-licensed BSD/GPL-2; we take BSD) | dylib |
| nlohmann-json | MIT | compiled into libproj |

GEOS is LGPL-2.1. It is bundled as a separate, unmodified dynamic library that
can be replaced by the user. Its version and the exact vcpkg port used to build
it are recorded in each recipe's `vcpkg.json` (`builtin-baseline`) and in the
release notes; sources are available from https://libgeos.org and from the
vcpkg registry at that commit.