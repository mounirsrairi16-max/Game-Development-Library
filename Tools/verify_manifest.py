#!/usr/bin/env python3
"""Verify (and optionally upgrade) data/extraction_manifest.json.

  python Tools/verify_manifest.py            # check every listed file: exists, bytes, sha256
  python Tools/verify_manifest.py --write    # add/refresh the sha256 field in the manifest

The manifest lists every extracted asset with its source in Xonotic and its output
path in this library.  The check is deterministic (no network, no Godot needed).
"""
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "data" / "extraction_manifest.json"
GROUPS = [("models", "output"), ("textures", "path"), ("sounds", "path"), ("env_textures", "path")]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    write = "--write" in sys.argv[1:]
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    checked = 0
    added = 0
    problems = []
    total_bytes = 0
    for group, field in GROUPS:
        for item in data.get(group, []):
            rel = item.get(field)
            if not rel:
                problems.append(f"{group}: entry without {field}: {item.get('source')}")
                continue
            path = ROOT / rel
            if not path.is_file():
                problems.append(f"missing file: {rel}")
                continue
            size = path.stat().st_size
            total_bytes += size
            digest = sha256_file(path)
            if write:
                if item.get("bytes") != size:
                    item["bytes"] = size
                    added += 1
                if item.get("sha256") != digest:
                    item["sha256"] = digest
                    added += 1
            else:
                if "bytes" in item and int(item["bytes"]) != size:
                    problems.append(f"size mismatch: {rel} manifest={item['bytes']} disk={size}")
                if item.get("sha256") != digest:
                    problems.append(f"sha256 mismatch or missing: {rel}")
            checked += 1
    if write:
        data["integrity"] = {
            "algorithm": "sha256",
            "entries": checked,
            "total_bytes": total_bytes,
            "note": "sha256 computed from the files stored in this library; run Tools/verify_manifest.py to re-check",
        }
        MANIFEST.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"wrote manifest: {checked} entries, {added} hashes added/refreshed, {total_bytes} bytes")
    print(f"MANIFEST checked={checked} problems={len(problems)} bytes={total_bytes}")
    for p in problems:
        print("FAIL", p)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
