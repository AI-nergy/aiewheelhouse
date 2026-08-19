# aiewheelhouse

Prebuilt Python wheels for dependencies we can't easily get from PyPI or Homebrew.

Each wheel is built by a recipe under `recipes/`, published as a GitHub release
asset, and consumed by direct URL from other repos' `pyproject.toml`. No wheels
are committed to git - the binaries live in release storage.

## Recipes

| Recipe | What it is | Docs |
|---|---|---|
| `recipes/gdal` | GDAL with `COMPRESS=LERC_ZSTD`, macOS arm64 | [README](recipes/gdal/README.md) |

## Layout
`recipes/<name>/` build script, pinned versions, smoke test

`licenses/` licence texts for everything bundled in the wheels

`dist/` build output (gitignored)


## Release convention

Tags are `<recipe>-v<upstream-version>-<build-revision>`, e.g.
`gdal-v3.13.2-lerc1`. One GitHub release per build, containing the wheel(s),
the upstream source tarball, and `SHA256SUMS`.

**Releases are immutable.** Consumers pin full URLs, so never delete or replace
an asset, move a tag, or edit a wheel in place — none of those change the URL,
and no tool will warn you. A new build means a new build revision. If a release
is bad, publish the replacement first, mark the old one deprecated in its body,
and only then consider deleting it.

Bump the build revision (not just the upstream version) when the recipe changes,
when a new Python version is added, or when rebuilding against newer
dependencies.

## Consuming

Reference the release asset by URL with a `sys_platform` marker and a
`#sha256=` fragment. Pin the tag, never a moving target. See each recipe's
README for the exact snippet.

## Licensing

These wheels bundle third-party binaries. Licence texts live in `licenses/`.
Keep copyleft-encumbered components out of the builds so we respect their licenses — see the GDAL recipe's README for how that shaped its dependency set.