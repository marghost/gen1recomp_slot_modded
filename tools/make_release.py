#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build the gen1recomp_slot_modded release zip from this repo's folders.

The zip is unzipped into the card's Games/PORTS/ over the official
gen1recomp RG34XXSP package, which supplies LOVE, the libraries, the rest of
the game and the official launcher (that launcher is proprietary and is never
part of this pack: see LICENSE.MD term 2).

    console/  -> Games/PORTS/                    (launch script, Ports shelf files)
    engine/   -> Games/PORTS/gen1recomp/lovegame/
    mods/<m>/ -> Games/PORTS/gen1recomp/lovegame/mods/<m>/  (tests/ left out)

Usage: python3 tools/make_release.py <version> [output folder]
  e.g. python3 tools/make_release.py v0.4.20-mod.1.0 dist
"""

import os
import sys
import zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "gen1recomp_slot_modded"
EXECUTABLE = (".sh",)


def walk(folder):
    root = os.path.join(REPO, folder)
    for dirpath, dirnames, names in os.walk(root):
        dirnames.sort()
        for name in sorted(names):
            path = os.path.join(dirpath, name)
            yield os.path.relpath(path, root).replace(os.sep, "/")


def files():
    """(path in the repo, path in the zip) for every file of the pack."""
    out = []
    for rel in walk("console"):
        out.append((f"console/{rel}", rel))
    for rel in walk("engine"):
        out.append((f"engine/{rel}", f"gen1recomp/lovegame/{rel}"))
    for rel in walk("mods"):
        if "/tests/" in f"/{rel}":
            continue
        out.append((f"mods/{rel}", f"gen1recomp/lovegame/mods/{rel}"))
    out.append(("README.md", f"gen1recomp/README-{NAME}.md"))
    out.append(("CHANGELOG.md", f"gen1recomp/CHANGELOG-{NAME}.md"))
    out.append(("LICENSE.MD", f"gen1recomp/LICENSE-{NAME}.md"))
    return out


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    version = sys.argv[1]
    if not version.startswith("v"):
        version = "v" + version
    outdir = sys.argv[2] if len(sys.argv) > 2 else "dist"
    os.makedirs(outdir, exist_ok=True)
    target = os.path.join(outdir, f"{NAME}-{version}.zip")
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as zf:
        for src, dst in files():
            path = os.path.join(REPO, src)
            info = zipfile.ZipInfo.from_file(path, dst)
            info.compress_type = zipfile.ZIP_DEFLATED
            mode = 0o755 if dst.endswith(EXECUTABLE) else 0o644
            info.external_attr = mode << 16
            with open(path, "rb") as f:
                zf.writestr(info, f.read())
    print(target)


if __name__ == "__main__":
    main()
