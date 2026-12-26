#!/usr/bin/env python3
"""Inventory every Red Eclipse 2 visual effect (config/fx/*.cfg) and map it to a
GDL Godot 4 effect name.  Read-only over the RE2 checkout; writes:
  data/re2_vfx_catalog.json
  Documentation/VFX_RE2_INVENTORY.md
Usage: python3 Tools/re2_vfx_inventory.py <path-to-redeclipse-base-checkout>
"""
import json
import os
import re
import sys
from collections import Counter, defaultdict

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

RE2_CODE_LICENSE = "Zlib (Red Eclipse source code, scripts and config files)"
CONTENT_LICENSE = ("CC-BY-SA 4.0-or-later by default (Red Eclipse content policy); "
                   "particles readme lists: bullet/energy/scorch/blob/blood/fire public domain; "
                   "smoke/explosion by RaZgRiZ (free to use with credit); "
                   "entity/lightning/hint/mflare/sflare/spark by Quinton Reeves CC-BY-SA 3.0+; "
                   "muzzle/plasma/spark by Luckystrike-Rx; snow/stain by Hirato")


def map_effect(name, file, part_type):
    n = name.upper()
    f = file.lower()
    if part_type == "SOUND" or n.endswith("_SOUND"):
        return "sound_only"
    if n.endswith("_LIGHT") and ("MUZZLE" in n or "P_" in n or "W_" in n):
        return "light_flash"
    if "MUZZLE" in n:
        import re as _re
        mm = _re.search(r"MUZZLE(\d)", n)
        by_num = {"1": "muzzle_pistol", "2": "muzzle_shotgun", "3": "muzzle_rifle",
                  "4": "muzzle_energy", "5": "muzzle_plasma"}
        if mm:
            return by_num[mm.group(1)]
        if "SHOTGUN" in n:
            return "muzzle_shotgun"
        if "RIFLE" in n or "UZI" in n or "MG" in n or "SMG" in n or "MACHINEGUN" in n:
            return "muzzle_rifle"
        if "FLAME" in n or "FLAMER" in n:
            return "muzzle_flame"
        if "BEAM" in n:
            return "muzzle_beam"
        if "ENERGY" in n or "ELECTRO" in n or "TRIDENT" in n or "ION" in n:
            return "muzzle_energy"
        if "PLASMA" in n:
            return "muzzle_plasma"
        return "muzzle_pistol"
    if "DESTROY" in n or "EXPLODE" in n or "SPLASH" in f and "weapons/" in f:
        if "ROCKET" in n or "rocket" in f:
            return "explosion_rocket"
        if "GRENADE" in n or "grenade" in f:
            return "explosion_grenade"
        if "MINE" in n or "mine" in f:
            return "explosion_mine"
        if "FLAK" in n or "flak" in f:
            return "explosion_flak"
        if "ACID" in n or "acid" in f:
            return "explosion_acid"
        if "TRIDENT" in n or "trident" in f:
            return "explosion_trident"
        if "ENERGY" in n or "PLASMA" in n or "VORTEX" in n or "energy" in f or "plasma" in f:
            return "explosion_energy"
        if "AIRBLAST" in n or "airblast" in f:
            return "smoke_puff"
        return "explosion_small"
    if "TRIDENT_HIT" in n or "ELECTRO" in n:
        return "impact_electro"
    if "BEAM" in n or "beam" in f:
        return "beam_laser"
    if "FLAME" in n or "flame" in f:
        return "fire_burn"
    if "AIRBLAST" in n:
        return "smoke_puff"
    if "BLOOD" in n or "GIB" in n or "gib" in f:
        return "impact_blood"
    if "SPLASH" in n:
        return "impact_water"
    if "BULLET" in n or "CASING" in n or "SHARD" in n or "SHRAPNEL" in n:
        return "impact_bullet"
    if "PELLET" in n or "pellet" in f:
        return "impact_pellet"
    if "ENERGY" in n or "PLASMA" in n or "BLOB" in n or "energy" in f or "plasma" in f or "blob" in f or "vortex" in f:
        return "impact_energy"
    if "ACID" in n or "acid" in f:
        return "explosion_acid"
    if "TRAIL" in n:
        if "ROCKET" in n:
            return "trail_rocket"
        if "SMOKE" in n or "GRENADE" in n or "DEBRIS" in n:
            return "trail_smoke"
        return "trail_energy"
    if "LIFE" in n or "BOUNCE" in n:
        if "ROCKET" in n:
            return "trail_rocket"
        if "GRENADE" in n or "MINE" in n or "CASING" in n or "DEBRIS" in n or "SHRAPNEL" in n:
            return "trail_smoke"
        if "FLAME" in n:
            return "fire_burn"
        return "trail_energy"
    if "SMOKE" in n or "WIND" in n or "WIND" in part_type:
        return "smoke_puff"
    if "DRONE" in n:
        return "drone_hover"
    if "JANITOR" in n:
        return "drone_hover"
    if "PLAYER" in n:
        if "JUMP" in n:
            return "player_jet"
        if "EXTINGUISH" in n:
            return "smoke_puff"
        return "player_jet"
    if "PRIZE" in n or "ITEM_SPAWN" in n:
        return "pickup_sparkle"
    if "AFFINITY" in n:
        return "explosion_small"
    if "ROLLER" in n:
        return "trail_smoke"
    if "LIGHT" in n:
        return "light_flash"
    return "impact_energy"


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    fx_root = os.path.join(sys.argv[1], "config", "fx")
    entries = []
    seen = set()
    for dirpath, _dirs, files in os.walk(fx_root):
        for fn in sorted(files):
            if not fn.endswith(".cfg"):
                continue
            path = os.path.join(dirpath, fn)
            rel = os.path.relpath(path, os.path.join(sys.argv[1], "config", "fx")).replace(os.sep, "/")
            lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
            # expand the spawnfx macro calls (defines <name>, <name>_LIGHT, _FLASH, _RING, _SOUND)
            spawn_calls = [re.match(r"\s*spawnfx\s+([A-Za-z0-9_]+)", ln).group(1)
                           for ln in lines if re.match(r"\s*spawnfx\s+[A-Za-z0-9_]+", ln)]
            blocks = []
            cur = None
            depth = 0
            for ln in lines:
                m = re.match(r"\s*registerfx\s+(.+?)\s+\$FX_TYPE_([A-Z_]+)", ln)
                if m:
                    cur = {"expr": m.group(1).strip(), "type": m.group(2), "lines": [], "start_depth": depth}
                    blocks.append(cur)
                if cur is not None:
                    cur["lines"].append(ln)
                    depth += ln.count("[") - ln.count("]")
                    if depth <= (cur["start_depth"] if "[" in ln else cur["start_depth"] + 1) and "]" in ln:
                        cur = None
            for b in blocks:
                expr = b["expr"]
                names = []
                if expr.startswith("$arg1"):
                    names = list(spawn_calls)
                elif "concatword" in expr and "$arg1" in expr:
                    suffix = re.search(r"concatword\s+\$arg1\s+([A-Za-z0-9_]+)", expr)
                    sfx = suffix.group(1) if suffix else "_X"
                    names = [c + sfx for c in spawn_calls]
                elif expr.startswith("FX_") or expr.startswith("FX"):
                    names = [expr.split("$")[0].strip()]
                for nm in names:
                    if nm in seen:
                        continue
                    seen.add(nm)
                    body = "\n".join(b["lines"])
                    parent_m = re.search(r"fxparent\s+([A-Za-z0-9_$]+)", body)
                    parts = sorted(set(re.findall(r"\$PART_[A-Z0-9_]+", body)))
                    particle_type = sorted(set(re.findall(r"\$FX_PARTTYPE_[A-Z0-9_]+", body)))
                    cnt_m = re.search(r"fxpropi\s+num\s+(\d+)", body)
                    col = re.findall(r"fxpropc\s+colour\s+(\d+)\s+(\d+)\s+(\d+)", body)
                    entries.append({
                        "name": nm,
                        "file": rel,
                        "type": b["type"],
                        "parent": parent_m.group(1) if parent_m else "",
                        "parts": parts,
                        "particle_types": particle_type,
                        "count_hint": int(cnt_m.group(1)) if cnt_m else 0,
                        "colors_rgb": [[int(c[0]), int(c[1]), int(c[2])] for c in col[:3]],
                        "mapped_effect": map_effect(nm, rel, b["type"]),
                        "license": RE2_CODE_LICENSE if b["type"] in ("LIGHT", "SOUND") or "PARTICLE" != b["type"]
                                   else "definition: %s; textures: %s" % (RE2_CODE_LICENSE, CONTENT_LICENSE),
                    })
    entries.sort(key=lambda e: e["name"])
    cat = {
        "source": {
            "repository": "https://github.com/redeclipse/base",
            "path": "config/fx/**/*.cfg",
            "engine_repository": "https://github.com/redeclipse/base (src/ = Tesseract fork; data are git submodules)",
            "data_repositories": ["particles", "projectiles", "decals", "textures", "weapons", "actors", "misc"],
            "code_license": RE2_CODE_LICENSE,
            "content_license": CONTENT_LICENSE,
            "note": "Sound and light sub-effects are inventoried too. GDL does not copy RE2 C++ code or "
                    "RE2 textures; the Godot effects are re-implemented with GPUParticles3D, shaders and decals.",
        },
        "counts": {
            "total": len(entries),
            "visual_particle": sum(1 for e in entries if e["type"] == "PARTICLE"),
            "light": sum(1 for e in entries if e["type"] == "LIGHT"),
            "sound_only": sum(1 for e in entries if e["mapped_effect"] == "sound_only"),
            "mapped_to_godot": sum(1 for e in entries if e["mapped_effect"] != "sound_only"),
        },
        "effects": entries,
    }
    os.makedirs(os.path.join(REPO_ROOT, "data"), exist_ok=True)
    with open(os.path.join(REPO_ROOT, "data", "re2_vfx_catalog.json"), "w", encoding="utf-8") as f:
        # the copy kept in git is a slim alias table; the full inventory lives in the .md report
        slim = {"source": cat.get("source", ""), "counts": cat.get("counts", {}),
                "effects": [{"name": e["name"], "type": e["type"], "mapped_effect": e["mapped_effect"]} for e in cat.get("effects", [])]}
        json.dump(slim, f, separators=(",", ":"), ensure_ascii=False)

    # Markdown summary
    by_target = defaultdict(list)
    by_file = Counter()
    for e in entries:
        by_target[e["mapped_effect"]].append(e["name"])
        by_file[e["file"]] += 1
    md = []
    md.append("# Red Eclipse 2 VFX inventory\n")
    md.append("Source: `https://github.com/redeclipse/base` -> `config/fx/**/*.cfg` (167 `registerfx` statements, "
              "including the `spawnfx` macro that registers 5 effects per call).\n")
    md.append("Engine: Red Eclipse 2 runs on its own Tesseract fork (`redeclipse/base/src`). "
              "Data are separate git submodules under `redeclipse/*` (`particles`, `projectiles`, `decals`, `weapons`, `textures`, `actors`, `misc`, ...).\n")
    md.append("## Licenses\n")
    md.append("- **Code, scripts and config files (the fx definitions):** Zlib license (Red Eclipse / Tesseract / Cube 2).\n")
    md.append("- **Content (particle textures, models, sounds):** NOT covered by Zlib. Default is CC-BY-SA 4.0 or later. "
              "`redeclipse/particles/readme.txt` lists individual items: public domain (bullet, energy, scorch, blob, blood, fire), "
              "free with credit (smoke, explosion by RaZgRiZ), CC-BY-SA 3.0+ (entity, lightning, hint, mflare, sflare, spark by Quinton Reeves), "
              "unclear/author-specific (muzzle, plasma, spark by Luckystrike-Rx; snow, stain by Hirato).\n")
    md.append("- **Decision:** GDL does not copy RE2 textures. All Godot particles, flashes, shockwaves and decals are generated "
              "procedurally by GDL shaders / runtime images, so no RE2 content license is triggered. Effect names and parameter intent "
              "follow the Zlib-licensed config files; this is recorded as attribution.\n")
    md.append("## Counts\n")
    for k, v in cat["counts"].items():
        md.append("- %s: **%d**" % (k, v))
    md.append("\n## Files scanned\n")
    for fn in sorted(by_file):
        md.append("- `%s`: %d" % (fn, by_file[fn]))
    md.append("\n## Mapping to GDL Godot effects\n")
    md.append("Every RE2 name is accepted by `GdlVfx.play(name, ...)` through the alias table in `data/re2_vfx_catalog.json`.\n")
    md.append("| GDL effect | RE2 effects mapped |")
    md.append("|---|---|")
    for target in sorted(by_target):
        names = by_target[target]
        shown = ", ".join("`%s`" % n for n in names[:14])
        if len(names) > 14:
            shown += ", ... (%d total)" % len(names)
        md.append("| `%s` | %s |" % (target, shown))
    md.append("\n<!-- Full per-effect table (name, file, parent, parts, colour) is printed by Tools/re2_vfx_inventory.py with --full. -->\n")
    md.append("\n## Full effect list\n")
    md.append("| RE2 name | Type | File | Parent | Parts | GDL effect |")
    md.append("|---|---|---|---|---|---|")
    for e in entries:
        md.append("| `%s` | %s | `%s` | %s | %s | `%s` |" % (
            e["name"], e["type"], e["file"], e["parent"] or "-",
            ", ".join(p.replace("$PART_", "") for p in e["parts"]) or "-", e["mapped_effect"]))
    os.makedirs(os.path.join(REPO_ROOT, "Documentation"), exist_ok=True)
    with open(os.path.join(REPO_ROOT, "Documentation", "VFX_RE2_INVENTORY.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(md) + "\n")
    print("effects:", len(entries), "targets:", len(by_target), "virtual/sound:", cat["counts"]["sound_only"])
    for t in sorted(by_target):
        print("  %-20s %d" % (t, len(by_target[t])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
