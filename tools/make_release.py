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

Beside the zip it writes install.json, the list slot_modded's one-click
install ("Get gen1recomp" / "gen1recomp Tools" cart) downloads: the official
package from bryanthaboi's release, this zip from this repo's release, then
SuperVoxel69 and the optional QoL mods from their own authors' releases
(tools/install_sources.json), each with its SHA-256.  Upload both files to the
release.

Usage: python3 tools/make_release.py <version> [output folder]
  e.g. python3 tools/make_release.py v0.4.20-mod.1.0 dist
"""

import hashlib
import json
import os
import sys
import zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "gen1recomp_slot_modded"
RELEASES = "https://github.com/marghost/gen1recomp_slot_modded/releases/download"
# LICENSE.MD term 1: slot_modded shows this on the install page.
CREDIT = ("Based on the Pokemon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC "
          "(https://github.com/bryanthaboi/gen1recomp)")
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


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def safe_path(rel):
    """Paths in install.json stay inside Games/PORTS (slot checks it too)."""
    parts = rel.split("/") if rel else []
    if rel.startswith("/") or "\\" in rel or any(p in ("", ".", "..") for p in parts):
        sys.exit(f"install_sources.json: bad path {rel!r}")
    return rel


def install_json(version, zip_path):
    """install.json for slot_modded's one-click install (format 1)."""
    with open(os.path.join(REPO, "tools", "install_sources.json"), encoding="utf-8") as f:
        sources = json.load(f)
    official = sources["official"]
    steps = [
        {"name": official["name"], "url": official["url"], "sha256": official["sha256"],
         "size": official["size"], "into": "", "when": "official"},
        {"name": f"gen1recomp_slot_modded {version}",
         "url": f"{RELEASES}/{version}/{os.path.basename(zip_path)}",
         "sha256": sha256(zip_path), "size": os.path.getsize(zip_path), "into": ""},
    ]
    for step in sources["steps"]:
        out = {k: v for k, v in step.items() if not k.startswith("_")}
        # optional fields slot reads: size (bytes, for "About N MB"), about (QoL list line)
        if "url" in out and not (isinstance(out.get("size"), int) and out["size"] > 0):
            sys.exit(f"install_sources.json: no size for {out['name']}")
        if len(out.get("about", "")) > 48:
            sys.exit(f"install_sources.json: about longer than 48 characters: {out['about']}")
        if out.get("group") == "qol" and "url" in out and not out.get("about"):
            sys.exit(f"install_sources.json: QoL step without about: {out['name']}")
        for key in ("into", "delete"):
            if key in out:
                safe_path(out[key])
        if "url" in out and not out["url"].startswith("https://"):
            sys.exit(f"install_sources.json: not https: {out['url']}")
        steps.append(out)
    return {
        "format": 1,
        "pack": version,
        "official": official["version"],
        "port": {"script": "Gen1recomp.sh", "dir": "gen1recomp"},
        "credit": CREDIT,
        "steps": steps,
        "after": {"env": {"POKEPORT_OPEN_IMPORT": "1"}},
    }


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
    recipe = os.path.join(outdir, "install.json")
    with open(recipe, "w", encoding="utf-8") as f:
        json.dump(install_json(version, target), f, indent=2)
        f.write("\n")
    print(recipe)


if __name__ == "__main__":
    main()
