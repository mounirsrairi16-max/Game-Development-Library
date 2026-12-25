#!/usr/bin/env python3
"""Download the binary asset zips of the GitHub Release and extract them into the library root.

The git repository holds all code, data, tools, tests, docs, audio and original files.
The two large binary groups live in the GitHub Release `v1.0.0-xonotic`:

    GDL_3D_models.zip            ->  3D Models & Assets/xonotic/models/  (21 GLB + PNG copies)
    GDL_materials_textures.zip   ->  Materials & Textures/xonotic/       (62 textures + 12 env PNG)

Usage (from anywhere):
    python Tools/fetch_release_assets.py            # download + verify sha256 + extract
    python Tools/fetch_release_assets.py --check    # only check the two folders exist
Python 3 standard library only.
"""
import hashlib
import io
import os
import sys
import urllib.request
import zipfile
from pathlib import Path

REPO = "mounirsrairi16-max/Game-Development-Library"
TAG = "v1.0.0-xonotic"
BASE = f"https://github.com/{REPO}/releases/download/{TAG}/"
ROOT = Path(__file__).resolve().parent.parent
ASSETS = ["GDL_3D_models.zip", "GDL_materials_textures.zip"]
NEEDED_DIRS = ["3D Models & Assets/xonotic/models", "Materials & Textures/xonotic/textures", "Materials & Textures/xonotic/env"]


def fetch(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "gdl-fetch-assets/1.0"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def main() -> int:
    if "--check" in sys.argv[1:]:
        missing = [d for d in NEEDED_DIRS if not (ROOT / d).is_dir()]
        print("ASSETS_PRESENT" if not missing else "ASSETS_MISSING: " + ", ".join(missing))
        return 1 if missing else 0
    sums = {}
    try:
        for line in fetch(BASE + "SHA256SUMS.txt").decode("utf-8").splitlines():
            parts = line.split()
            if len(parts) == 2:
                sums[parts[1].lstrip("*")] = parts[0]
    except Exception as exc:  # checksum list missing: download still works, verification is skipped
        print("warning: SHA256SUMS.txt not available:", exc)
    for name in ASSETS:
        print("downloading", name)
        data = fetch(BASE + name)
        digest = hashlib.sha256(data).hexdigest()
        expect = sums.get(name, "")
        if expect and digest != expect:
            print(f"FAIL sha256 mismatch for {name}: got {digest}, expected {expect}")
            return 1
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            z.extractall(ROOT)
        print(f"extracted {name} ({len(data)} bytes, sha256 {digest[:16]}...)")
    print("ASSETS_READY")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
