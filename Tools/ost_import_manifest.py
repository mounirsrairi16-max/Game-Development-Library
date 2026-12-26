#!/usr/bin/env python3
"""Build / verify Games/OperationSteelTide/Manifest/asset_manifest.json.

The manifest records every Operation Steel Tide asset that the integration
looked at: its kind, size, SHA-256, license, source path and what was done
with it (copied into GDL, referenced only, or excluded).

    python3 Tools/ost_import_manifest.py --ost ../OST --write   # scan + write manifest
    python3 Tools/ost_import_manifest.py                        # verify copied assets + manifest

Rules (see Documentation/OPERATION_STEEL_TIDE_INTEGRATION.md):
  * only assets with clear redistribution rights are copied; currently the
    sound library under Games/OperationSteelTide/Assets/audio (CC0 firearm
    recordings + MIT project music, credit kept in ATTRIBUTION.md);
  * large or attribution-bound art (models 709 MB, textures, UI) is NOT copied:
    the manifest keeps its upstream path and SHA-256 for a trusted reference;
  * the upstream OST checkout is never modified.
"""
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PKG = ROOT / "Games" / "OperationSteelTide"
ASSET_DIR = PKG / "Assets" / "audio"
MANIFEST = PKG / "Manifest" / "asset_manifest.json"
COMMIT = "d6a33b932e00fb9016dea407eca3f909aeaf2dcb"
REPO = "https://github.com/AetherRadar/operation-steel-tide"
SKIP_SUFFIX = (".import", ".uid", ".tmp")

COPY_CREDIT = "CC0 1.0 Universal firearm field recordings, The Free Firearm Sound Library (Ben Jaszczak, Brian Nelson, Kevin Heras, Matthew Nanney); derivatives, not relicensed as MIT; credit kept as courtesy"
COPY_MUSIC = "MIT (project-authored procedural composition, assets/audio/music/README.md)"
MODELS_LICENSE = "Mixed: per-folder LICENSE.md and assets/models/LICENSE.md (CC0 1.0, CC BY 3.0 for AdamKokrito ScarL, project-authored adaptations); not relicensed as MIT"
TEXTURES_LICENSE = "CC0 1.0 Universal (Poly Haven, assets/textures/LICENSE.md)"
UI_LICENSE = "MIT (project-generated, docs/CONTENT_PROVENANCE.md)"
BRANDING_LICENSE = "MIT (project brand asset)"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def rel(path: Path, base: Path) -> str:
    return path.relative_to(base).as_posix()


def classify(ost: Path, path: Path):
    """Return (kind, license, decision, used_by, reason) for one upstream asset."""
    r = rel(path, ost)
    low = r.lower()
    if r.startswith("assets/audio/"):
        if low.endswith("readme.md"):
            return ("documentation", "MIT (project-authored)", "copied",
                    "source note for the copied music file", "")
        if "/music/" in low:
            return ("audio/music", COPY_MUSIC, "copied",
                    "GdlAudioManager library operation_steel_tide (registered; game opening theme)", "")
        platform = r.split("/")[3] if len(r.split("/")) > 4 else "weapons"
        layer = "player_near" if low.endswith("player_near.wav") else ("world" if low.endswith("_world.wav") else "enemy_distant")
        return ("audio/weapon", COPY_CREDIT, "copied",
                "GdlAudioManager library operation_steel_tide (weapon report '%s', %s)" % (platform, layer), "")
    if r.startswith("assets/textures/"):
        if low.endswith(".md"):
            return ("documentation", TEXTURES_LICENSE, "referenced", "-", "license record")
        kind = "texture/environment material" if low.endswith((".jpg", ".png")) else ("texture/hdri" if low.endswith(".hdr") else "texture")
        return (kind, TEXTURES_LICENSE, "referenced", "-",
                "CC0, but 12 MB of art not needed by any shared system; fetch from upstream commit")
    if r.startswith("assets/models/"):
        if low.endswith(".md"):
            return ("documentation", MODELS_LICENSE, "referenced", "-", "license record")
        if low.endswith((".glb", ".gltf", ".scn", ".tscn")):
            kind = "3d-model"
        elif low.endswith((".png", ".jpg", ".exr", ".hdr")):
            kind = "3d-model texture"
        elif low.endswith(".blend"):
            kind = "3d-model source"
        else:
            kind = "3d-model data"
        return (kind, MODELS_LICENSE, "referenced", "-",
                "709 MB of third-party / attribution-bound art; keep upstream reference (path + sha256), do not redistribute from GDL")
    if r.startswith("assets/ui/"):
        return ("ui image", UI_LICENSE, "excluded", "-",
                "OST inventory UI art built for its own HUD; no shared UI system consumes it")
    if r.startswith("assets/branding/"):
        return ("branding", BRANDING_LICENSE, "excluded", "-", "game logo, part of the OST project identity")
    return ("other", "unknown", "excluded", "-", "not classified")


def build(ost: Path) -> dict:
    assets = []
    assets_root = ost / "assets"
    for path in sorted(p for p in assets_root.rglob("*") if p.is_file()):
        if path.name.endswith(SKIP_SUFFIX):
            continue
        r = rel(path, ost)
        kind, lic, decision, used_by, reason = classify(ost, path)
        entry = {
            "source_path": r,
            "game": "operation_steel_tide",
            "kind": kind,
            "bytes": path.stat().st_size,
            "sha256": sha256_file(path),
            "license": lic,
            "license_source": "docs/CONTENT_PROVENANCE.md + assets/*/LICENSE.md of the upstream repository",
            "decision": decision,
            "used_by": used_by,
        }
        if decision == "copied":
            gdl_path = "Games/OperationSteelTide/Assets/audio/" + r[len("assets/audio/"):]
            local = ROOT / gdl_path
            entry["gdl_path"] = gdl_path
            entry["copied"] = local.is_file() and sha256_file(local) == entry["sha256"]
            if not entry["copied"]:
                raise SystemExit("copied file missing or different: " + gdl_path)
        else:
            entry["gdl_path"] = None
            entry["copied"] = False
            entry["exclusion_reason"] = reason
        assets.append(entry)
    copied = [a for a in assets if a["decision"] == "copied"]
    return {
        "schema": "gdl.ost.asset_manifest/1",
        "generated_by": "Tools/ost_import_manifest.py",
        "source": {
            "game": "Operation Steel Tide",
            "repository": REPO,
            "commit": COMMIT,
            "root_license": "MIT (code); assets carry their own licenses (see docs/CONTENT_PROVENANCE.md)",
        },
        "policy": {
            "copied": "redistribution rights documented (CC0 1.0 recordings, MIT project music); credit and notices kept in Documentation/ASSET_ATTRIBUTION.md",
            "referenced": "not copied: large or attribution-bound art; upstream path + sha256 kept for a trusted reference",
            "excluded": "not needed by shared systems or belongs to the game identity",
            "upstream_repository_untouched": True,
        },
        "summary": {
            "total_scanned": len(assets),
            "copied": len(copied),
            "copied_bytes": sum(a["bytes"] for a in copied),
            "referenced": sum(1 for a in assets if a["decision"] == "referenced"),
            "excluded": sum(1 for a in assets if a["decision"] == "excluded"),
            "kinds": sorted({a["kind"] for a in assets}),
        },
        "assets": assets,
    }


def verify() -> int:
    if not MANIFEST.is_file():
        print("FAIL missing " + str(MANIFEST))
        return 1
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    problems = []
    checked = 0
    copied_bytes = 0
    for a in data.get("assets", []):
        if a["decision"] != "copied":
            continue
        local = ROOT / str(a.get("gdl_path"))
        checked += 1
        if not local.is_file():
            problems.append("missing copied asset: " + str(a.get("gdl_path")))
            continue
        size = local.stat().st_size
        copied_bytes += size
        if size != a["bytes"]:
            problems.append("size mismatch: " + str(a.get("gdl_path")))
        if sha256_file(local) != a["sha256"]:
            problems.append("sha256 mismatch: " + str(a.get("gdl_path")))
    # any file present under Assets/ must be listed as copied
    listed = {a.get("gdl_path") for a in data.get("assets", []) if a["decision"] == "copied"}
    for path in sorted(p for p in (PKG / "Assets").rglob("*") if p.is_file()):
        if path.name.endswith(SKIP_SUFFIX):
            continue
        g = rel(path, ROOT)
        if g not in listed:
            problems.append("unlisted file under Assets/: " + g)
    print("OST_ASSET_MANIFEST checked=%d problems=%d copied_bytes=%d" % (checked, len(problems), copied_bytes))
    for p in problems:
        print("FAIL", p)
    return 1 if problems else 0


def main() -> int:
    args = sys.argv[1:]
    if "--write" not in args:
        return verify()
    if "--ost" not in args:
        print("usage: ost_import_manifest.py --ost <operation-steel-tide checkout> --write")
        return 2
    ost = Path(args[args.index("--ost") + 1]).resolve()
    if not (ost / "assets").is_dir():
        print("FAIL not an Operation Steel Tide checkout: " + str(ost))
        return 2
    data = build(ost)
    MANIFEST.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    s = data["summary"]
    print("wrote", MANIFEST.relative_to(ROOT), "total=%d copied=%d referenced=%d excluded=%d copied_bytes=%d" % (
        s["total_scanned"], s["copied"], s["referenced"], s["excluded"], s["copied_bytes"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
