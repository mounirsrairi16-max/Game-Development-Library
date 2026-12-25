#!/usr/bin/env python3
"""xonotic_extract.py - build the Game-Development-Library asset/data packs from a Xonotic checkout.

Inputs (read-only):
  --data   xonotic-data.pk3dir checkout (qcsrc, models, textures, sound, *.cfg, effectinfo.txt)
  --maps   optional xonotic-maps.pk3dir checkout for a few arena textures

Outputs inside the library repository (--repo):
  data/weapons.json          weapon definitions from bal-wep-xonotic.cfg + qcsrc/common/weapons/weapon/*.qh
  data/effects.json          VFX presets ported from effectinfo.txt + raw effectinfo blocks
  data/animations.json       player animation groups (erebus.iqm.framegroups + IQM animation names)
  data/extraction_manifest.json
  3D Models & Assets/xonotic/models/*.glb   (converted; originals in .../original/)
  Materials & Textures/xonotic/textures/*.png
  Audio/xonotic/...          original .ogg/.wav sound files
  Shaders & Lighting/xonotic_originals/...   original .shader scripts for reference

The script is idempotent: it overwrites its own outputs and copies nothing else.
"""
import argparse
import glob
import json
import math
import os
import re
import shutil
import struct
import subprocess
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
SCALE = 1.0 / 32.0  # 1 Xonotic/Quake unit = 0.03125 m  (player hull 32x32x56 = 1.0x1.0x1.75 m)

# weapon view models: netname -> v_ model base name (from W_Model(...) lines in the .qh files)
ENV_TEXTURES = [
    ("exx/floor/floor_clang01", "floor_clang01"),
    ("exx/floor/floor_metal02", "floor_metal02"),
    ("exx/wall/wall_metal01", "wall_metal01"),
    ("exx/wall/wall_bplate06", "wall_bplate06"),
    ("exx/panel/panel_metal01c", "panel_metal01c"),
    ("exx/trim/trim_baseboard", "trim_baseboard"),
]

# texture name aliases: material name inside a model -> texture base name
MAT_ALIASES = {
    "RL": "rl2",
    "Hagar": "hagar",
    "SniperRifle": "sniperrifle",
    "shotgun": "arc",  # scripts/weapons.shader: material "shotgun" -> textures/arc.tga
    "MNex-Diffuse": "mnex",  # scripts/mnex.shader: material "MNex-Diffuse" -> models/weapons/mnex.tga
    "MNex-Diffuse.png": "mnex",
    "grenadelauncher_sight": "glsight01",  # scripts/gl.shader: animMap glsight01/02/03 -> first frame glsight01.tga
}


# ----------------------------------------------------------------------------
def parse_cfg(path):
    """Parse 'set key value ...' lines; returns ordered dict key -> (raw string, default)."""
    out = {}
    for line in open(path, encoding="latin1"):
        s = line.strip()
        if not s or s.startswith("//"):
            continue
        m = re.match(r"^set\s+(\S+)\s+(\"[^\"]*\"|\S+)", s)
        if m:
            out[m.group(1)] = m.group(2).strip('"')
    return out


def to_number(v):
    try:
        return int(v)
    except Exception:
        pass
    try:
        return float(v)
    except Exception:
        return v


def convert_value(key, v, kind="weapon"):
    """Convert a raw Xonotic cvar value to Godot-friendly SI where it is a length/speed/force."""
    n = to_number(v)
    if not isinstance(n, (int, float)):
        return n
    k = key.lower()
    if any(t in k for t in ("speed", "radius", "force", "range", "jumpvelocity", "stopspeed", "maxspeed", "stepheight")):
        return round(n * SCALE, 5)
    return n


def parse_qh(path):
    s = open(path, encoding="latin1", errors="replace").read()
    info = {}
    m = re.search(r"CLASS\((\w+),\s*Weapon\)", s)
    info["class"] = m.group(1) if m else None
    m = re.search(r'ATTRIB\(\w+,\s*m_name,\s*string,\s*_\("([^"]*)"\)\)', s)
    info["name"] = m.group(1) if m else None
    m = re.search(r'ATTRIB\(\w+,\s*netname,\s*string,\s*"([^"]*)"\)', s)
    info["netname"] = m.group(1) if m else None
    m = re.search(r'ATTRIB\(\w+,\s*mdl,\s*string,\s*"([^"]*)"\)', s)
    info["mdl"] = m.group(1) if m else None
    m = re.search(r'ATTRIB\(\w+,\s*impulse,\s*int,\s*(-?\d+)\)', s)
    info["impulse"] = int(m.group(1)) if m else None
    m = re.search(r'ATTRIB\(\w+,\s*spawnflags,\s*int,\s*([^;]+)\);', s)
    info["spawnflags"] = [x.strip() for x in m.group(1).split("|")] if m else []
    m = re.search(r"ATTRIB\(\w+,\s*m_color,\s*vector,\s*'([^']+)'\)", s)
    info["color"] = [float(x) for x in m.group(1).split()] if m else None
    m = re.search(r"ATTRIB\(\w+,\s*ammo_type,\s*Resource,\s*(RES_\w+)\)", s)
    info["ammo_type"] = m.group(1) if m else None
    m = re.search(r'ATTRIB\(\w+,\s*m_canonical_spawnfunc,\s*string,\s*"([^"]*)"\)', s)
    info["spawnfunc"] = m.group(1) if m else None
    m = re.search(r'ATTRIB\(\w+,\s*model2,\s*string,\s*"([^"]*)"\)', s)
    info["wepimg"] = m.group(1) if m else None
    m = re.search(r'ATTRIB\(\w+,\s*w_crosshair,\s*string,\s*"([^"]*)"\)', s)
    info["crosshair"] = m.group(1) if m else None
    m = re.search(r'ATTRIB\(\w+,\s*w_crosshair_size,\s*float,\s*([\d.]+)\)', s)
    info["crosshair_size"] = float(m.group(1)) if m else None
    info["models"] = dict(re.findall(r'MODEL\((\w+),\s*W_Model\("([^"]+)"\)\)', s))
    info["sounds"] = dict(re.findall(r'SOUND\((\w+),\s*W_Sound\("([^"]+)"\)\)', s))
    return info


def build_weapons(data_dir):
    cfg = parse_cfg(os.path.join(data_dir, "bal-wep-xonotic.cfg"))
    prefixes = sorted(set(re.match(r"g_balance_([a-z0-9]+)_", k).group(1) for k in cfg if k.startswith("g_balance_")))
    qh_dir = os.path.join(data_dir, "qcsrc/common/weapons/weapon")
    qh_by_net = {}
    for p in sorted(glob.glob(os.path.join(qh_dir, "*.qh"))):
        info = parse_qh(p)
        if info.get("netname"):
            info["qh_file"] = os.path.basename(p)
            qh_by_net[info["netname"]] = info
    weapons = {}
    for net, info in qh_by_net.items():
        pre = net
        if pre not in prefixes:
            cand = [p for p in prefixes if p == pre.replace("_", "") or pre.startswith(p)]
            pre = cand[0] if cand else pre
        raw_pri, raw_sec, raw_glob = {}, {}, {}
        for k, v in cfg.items():
            if not k.startswith("g_balance_" + pre + "_"):
                continue
            rest = k[len("g_balance_" + pre + "_"):]
            tgt = None
            for mode in ("primary", "secondary"):
                if rest.startswith(mode + "_"):
                    tgt, rest = raw_pri if mode == "primary" else raw_sec, rest[len(mode) + 1:]
                    break
            if tgt is None:
                tgt = raw_glob
            tgt[rest] = v
        conv = lambda d: {k: convert_value(k, v) for k, v in d.items()}
        view_src = None
        for mk, mv in info["models"].items():
            if "_VIEW" in mk:
                view_src = mv
        wid = net
        weapons[wid] = {
            "id": wid,
            "name": info["name"],
            "class": info["class"],
            "netname": net,
            "qh_file": "qcsrc/common/weapons/weapon/" + info["qh_file"],
            "spawnfunc": info["spawnfunc"],
            "impulse": info["impulse"],
            "spawnflags": info["spawnflags"],
            "ammo_type": info["ammo_type"],
            "color": info["color"],
            "mdl": info["mdl"],
            "wepimg": info["wepimg"],
            "crosshair": info["crosshair"],
            "crosshair_size": info["crosshair_size"],
            "models": info["models"],
            "sounds": info["sounds"],
            "view_model_source": view_src,
            "raw": {"primary": raw_pri, "secondary": raw_sec, "global": raw_glob},
            "primary": conv(raw_pri),
            "secondary": conv(raw_sec),
            "global": conv(raw_glob),
        }
    # player / global balance values from balance-xonotic.cfg and physics.cfg
    bal = parse_cfg(os.path.join(data_dir, "balance-xonotic.cfg"))
    glob_cfg = {k: v for k, v in bal.items() if k.startswith("g_balance_") or k.startswith("g_start_ammo")}
    physics = parse_cfg(os.path.join(data_dir, "physics.cfg"))
    xon_phys = {k[len("g_physics_xonotic_"):]: to_number(v) for k, v in physics.items() if k.startswith("g_physics_xonotic_")}
    out = {
        "source": {
            "repository": "https://github.com/xonotic/xonotic-data.pk3dir",
            "license": "GPL-3.0-or-later",
            "files": ["bal-wep-xonotic.cfg", "balance-xonotic.cfg", "physics.cfg", "qcsrc/common/weapons/weapon/*.qh"],
            "verified_subset": "all g_balance_<weapon>_* cvars in bal-wep-xonotic.cfg and all ATTRIB/MODEL/SOUND lines in the weapon .qh files",
        },
        "units": {
            "raw": "Xonotic Quake units (u) and seconds",
            "converted": "meters and seconds; 1 u = 1/32 m (SCALE = 0.03125)",
            "note": "fields whose name contains speed/radius/force/range/jumpvelocity/stopspeed/maxspeed/stepheight are multiplied by SCALE in the *_converted blocks ('primary','secondary','global'); damage, time, health, angles and factors are unchanged",
        },
        "scale": SCALE,
        "weapons": weapons,
        "player_balance_raw": glob_cfg,
        "player_physics_raw": xon_phys,
        "player_physics": {k: convert_value(k, v) for k, v in xon_phys.items()},
    }
    return out


def parse_effectinfo(path):
    """Returns {effect_name: [ {key: [values...]}, ... ]} where each dict is one emitter block."""
    effects = {}
    cur = None
    for line in open(path, encoding="latin1", errors="replace"):
        s = line.strip()
        if not s or s.startswith("//"):
            continue
        if s.startswith("effect "):
            cur = s.split(None, 1)[1].strip()
            effects.setdefault(cur, [])
            continue
        if cur is None:
            continue
        parts = s.split()
        if not parts:
            continue
        key, vals = parts[0], parts[1:]
        if key == "type":
            effects[cur].append({})
        if not effects[cur]:
            effects[cur].append({})
        effects[cur][-1][key] = vals
    return effects


def vec3_from(vals, default=(0.0, 0.0, 0.0)):
    try:
        return [float(vals[0]), float(vals[1]), float(vals[2])]
    except Exception:
        return list(default)


def hexrgb(s):
    s = s.strip()
    if s.lower().startswith("0x"):
        n = int(s, 16)
        return [(n >> 16 & 255) / 255.0, (n >> 8 & 255) / 255.0, (n & 255) / 255.0]
    return [1.0, 1.0, 1.0]


def summarize_effect(title, blocks, source, note):
    """Port one effectinfo.txt effect (several emitter blocks) to a compact VFX preset."""
    emitters = []
    for d in blocks:
        e = {"type": d.get("type", ["static"])[0]}
        if "count" in d:
            e["count"] = int(float(d["count"][0]))
        if "countabsolute" in d:
            e["count"] = max(e.get("count", 0), int(float(d["countabsolute"][0])))
        if "tex" in d:
            e["tex"] = [int(x) for x in d["tex"][:2]]
        if "size" in d:
            e["size"] = [float(x) for x in d["size"][:2]]
        if "sizeincrease" in d:
            e["size_increase"] = float(d["sizeincrease"][0])
        if "alpha" in d:
            e["alpha"] = [int(float(x)) / 256.0 for x in d["alpha"][:3]]
        if "color" in d:
            e["color"] = [hexrgb(x) for x in d["color"][:2]]
        if "velocityjitter" in d:
            e["velocity_jitter"] = vec3_from(d["velocityjitter"])
        if "originjitter" in d:
            e["origin_jitter"] = vec3_from(d["originjitter"])
        if "airfriction" in d:
            e["air_friction"] = float(d["airfriction"][0])
        if "bounce" in d:
            e["bounce"] = float(d["bounce"][0])
        if "gravity" in d:
            e["gravity"] = float(d["gravity"][0])
        if "velocitymultiplier" in d:
            e["velocity_multiplier"] = float(d["velocitymultiplier"][0])
        if "lightcolor" in d:
            e["light_color"] = vec3_from(d["lightcolor"])
        if "lightradius" in d:
            e["light_radius"] = float(d["lightradius"][0])
        if "lightradiusfade" in d:
            e["light_radius_fade"] = float(d["lightradiusfade"][0])
        emitters.append(e)
    return {"source": source, "note": note, "title": title, "emitters": emitters}


def build_effects(data_dir):
    raw = parse_effectinfo(os.path.join(data_dir, "effectinfo.txt"))
    src = "effectinfo.txt (generated from qcsrc/common/effects/effectinfo_*.qc)"
    presets = {}
    presets["laser_impact"] = summarize_effect("Blaster impact", raw.get("laser_impact", []), src, "laser_impact blocks: decal light flash + static burst + sparks + smoke")
    presets["laser_muzzleflash"] = summarize_effect("Blaster muzzle flash", raw.get("laser_muzzleflash", []), src, "laser_muzzleflash blocks")
    presets["shotgun_impact"] = summarize_effect("Shotgun impact", raw.get("shotgun_impact", []), src, "shotgun_impact blocks")
    presets["shotgun_muzzleflash"] = summarize_effect("Shotgun muzzle flash", raw.get("shotgun_muzzleflash", []), src, "shotgun_muzzleflash blocks")
    presets["machinegun_impact"] = summarize_effect("Machinegun impact", raw.get("machinegun_impact", []), src, "machinegun_impact blocks")
    presets["uzi_muzzleflash"] = summarize_effect("Machinegun muzzle flash", raw.get("uzi_muzzleflash", []), src, "uzi_muzzleflash blocks")
    presets["grenade_explode"] = summarize_effect("Mortar / grenade explosion", raw.get("grenade_explode", []), src, "grenade_explode blocks")
    presets["electro_impact"] = summarize_effect("Electro impact", raw.get("electro_impact", []), src, "electro_impact blocks")
    presets["electro_muzzleflash"] = summarize_effect("Electro muzzle flash", raw.get("electro_muzzleflash", []), src, "electro_muzzleflash blocks")
    presets["crylink_impact"] = summarize_effect("Crylink impact", raw.get("crylink_impact", []), src, "crylink_impact blocks")
    presets["hagar_explode"] = summarize_effect("Hagar explosion", raw.get("hagar_explode", []), src, "hagar_explode blocks")
    presets["blood"] = summarize_effect("Blood (TE_BLOOD)", raw.get("TE_BLOOD", []), src, "TE_BLOOD blocks")
    presets["explosion"] = summarize_effect("Rocket explosion (TE_EXPLOSION)", raw.get("TE_EXPLOSION", []), src, "TE_EXPLOSION blocks")
    return {
        "source": {
            "file": "effectinfo.txt",
            "repository": "https://github.com/xonotic/xonotic-data.pk3dir",
            "license": "GPL-3.0-or-later",
            "note": "Particle textures referenced by 'tex' are glyph indexes into particles/particlefont.tga (not shipped here; GDL VFX uses its own soft-dot gradient)",
        },
        "presets": presets,
        "raw_effect_count": len(raw),
    }


def parse_framegroups(path):
    groups = []
    if not os.path.isfile(path):
        return groups
    for line in open(path, encoding="latin1"):
        m = re.match(r"^\s*(\d+)\s+(\d+)\s+([\d.]+)\s+(\d)\s*(?://\s*(.*))?$", line)
        if m:
            groups.append({
                "name": (m.group(5) or "").strip(),
                "first_frame": int(m.group(1)),
                "num_frames": int(m.group(2)),
                "fps": float(m.group(3)),
                "loop": bool(int(m.group(4))),
            })
    return groups


def build_animations(data_dir):
    fg = parse_framegroups(os.path.join(data_dir, "models/player/erebus.iqm.framegroups"))
    return {
        "source": {"file": "models/player/erebus.iqm.framegroups + models/player/erebus.iqm", "repository": "https://github.com/xonotic/xonotic-data.pk3dir", "license": "GPL-3.0-or-later"},
        "model": "3D Models & Assets/xonotic/models/player_erebus.glb",
        "groups": fg,
    }


def copy_sounds(data_dir, repo):
    dst_root = os.path.join(repo, "Audio/xonotic")
    copied = []
    for sub in ("weapons", "misc", "items"):
        src = os.path.join(data_dir, "sound", sub)
        if not os.path.isdir(src):
            continue
        for name in sorted(os.listdir(src)):
            if name.lower().endswith((".ogg", ".wav")):
                d = os.path.join(dst_root, sub)
                os.makedirs(d, exist_ok=True)
                shutil.copy2(os.path.join(src, name), os.path.join(d, name))
                copied.append({"path": "Audio/xonotic/%s/%s" % (sub, name), "source": "sound/%s/%s" % (sub, name)})
    return copied


def sanitize(obj):
    """JSON has no NaN/Infinity: replace non-finite floats with 0.0 so Godot can parse."""
    if isinstance(obj, float):
        return obj if math.isfinite(obj) else 0.0
    if isinstance(obj, dict):
        return {k: sanitize(v) for k, v in obj.items()}
    if isinstance(obj, (list, tuple)):
        return [sanitize(v) for v in obj]
    return obj


def convert_model(src, dst, data_dir, skin=None, aliases=None, framegroups=None):
    cmd = [sys.executable, os.path.join(HERE, "model2gltf.py"), src, dst, "--data", data_dir]
    if skin:
        cmd += ["--skin", skin]
    if framegroups and os.path.isfile(framegroups):
        cmd += ["--framegroups", framegroups]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise SystemExit("model2gltf failed for %s:\n%s" % (src, res.stderr))
    return json.loads(res.stdout.strip().splitlines()[-1])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True, help="xonotic-data.pk3dir checkout")
    ap.add_argument("--repo", default=os.path.dirname(HERE), help="library repo root")
    ap.add_argument("--skip-models", action="store_true")
    ap.add_argument("--skip-sounds", action="store_true")
    ap.add_argument("--envtex", default=None, help="folder with downloaded map textures (flat)")
    a = ap.parse_args()
    data = a.data
    repo = os.path.abspath(a.repo)
    os.makedirs(os.path.join(repo, "data"), exist_ok=True)
    manifest = {"scale": SCALE, "data_repo": "https://github.com/xonotic/xonotic-data.pk3dir", "models": [], "textures": [], "sounds": [], "env_textures": []}

    # 1. data files
    weapons = build_weapons(data)
    json.dump(sanitize(weapons), open(os.path.join(repo, "data/weapons.json"), "w"), indent=1, allow_nan=False)
    effects = build_effects(data)
    json.dump(sanitize(effects), open(os.path.join(repo, "data/effects.json"), "w"), indent=1, allow_nan=False)
    anims = build_animations(data)
    json.dump(sanitize(anims), open(os.path.join(repo, "data/animations.json"), "w"), indent=1, allow_nan=False)
    print("weapons:", len(weapons["weapons"]), "effect presets:", len(effects["presets"]), "anim groups:", len(anims["groups"]))

    # 2. models
    if not a.skip_models:
        mdl_dir = os.path.join(repo, "3D Models & Assets/xonotic/models")
        orig_dir = os.path.join(repo, "3D Models & Assets/xonotic/original")
        tex_dir = os.path.join(repo, "Materials & Textures/xonotic/textures")
        os.makedirs(mdl_dir, exist_ok=True)
        os.makedirs(orig_dir, exist_ok=True)
        os.makedirs(tex_dir, exist_ok=True)
        jobs = [
            ("player_erebus.glb", "models/player/erebus.iqm", "models/player/erebus.iqm_0.skin", "models/player/erebus.iqm.framegroups"),
            ("player_erebus_lod2.glb", "models/player/erebus_lod2.iqm", "models/player/erebus.iqm_0.skin", "models/player/erebus_lod2.iqm.framegroups"),
        ]
        for net, w in weapons["weapons"].items():
            # v_<mdl>.md3 is the real weapon mesh (some h_* view models are placeholder planes or DPM)
            vm = "v_%s.md3" % w["mdl"]
            src = os.path.join(data, "models/weapons", vm)
            if os.path.isfile(src):
                jobs.append(("weapon_%s.glb" % net, "models/weapons/" + vm, None, None))
        for job in jobs:
            out, src_rel, skin_rel = job[0], job[1], job[2]
            fg_rel = job[3] if len(job) > 3 else None
            src = os.path.join(data, src_rel)
            if not os.path.isfile(src):
                print("  missing source model", src_rel)
                continue
            info = convert_model(src, os.path.join(mdl_dir, out), data, os.path.join(data, skin_rel) if skin_rel else None,
                                 framegroups=os.path.join(data, fg_rel) if fg_rel else None)
            orig_name = out.replace(".glb", "") + "__" + os.path.basename(src_rel)
            shutil.copy2(src, os.path.join(orig_dir, orig_name))
            if skin_rel:
                shutil.copy2(os.path.join(data, skin_rel), os.path.join(orig_dir, orig_name.replace("__" + os.path.basename(src_rel), "") + ".skin"))
            info["output"] = "3D Models & Assets/xonotic/models/" + out
            info["source"] = src_rel
            info["original_copy"] = "3D Models & Assets/xonotic/original/" + orig_name
            manifest["models"].append(info)
            print("  model", out, info["vertices"], "verts", info["animations"], "anims", info["bytes"], "bytes", "missing:", info.get("textures_missing"))
        # standalone pngs for all extracted textures used by the models
        import importlib.util
        spec = importlib.util.spec_from_file_location("m2g", os.path.join(HERE, "model2gltf.py"))
        m2g = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m2g)
        from PIL import Image
        seen = set()
        for mi in manifest["models"]:
            base = os.path.join(data, mi["source"])
            skin = None
            for out, src_rel, skin_rel in jobs:
                if src_rel == mi["source"]:
                    skin = os.path.join(data, skin_rel) if skin_rel else None
            glb = m2g.GLB()
            tex = m2g.Textures(data, glb)
            skin_map = m2g.parse_skin(skin)
            dd = open(base, "rb").read()
            if dd[:16].startswith(b"INTERQUAKEMODEL"):
                h = struct.unpack("<23I", dd[28:120])
                text = dd[h[1]:h[1] + h[0]]
                for i in range(h[2]):
                    nm, mat = struct.unpack_from("<2I", dd, h[3] + i * 24)
                    def s(o):
                        e = text.index(0, o)
                        return text[o:e].decode("latin1")
                    mname = s(mat)
                    base_tex = MAT_ALIASES.get(mname, skin_map.get(mname, mname))
                    for suffix in ("", "_glow", "_norm"):
                        p = tex.find(base_tex + suffix)
                        if p and p not in seen:
                            seen.add(p)
                            im = Image.open(p)
                            if im.mode == "P":
                                im = im.convert("RGBA")
                            if im.mode == "RGBA" and im.getchannel("A").getextrema()[0] >= 250:
                                im = im.convert("RGB")
                            name = os.path.splitext(os.path.basename(p))[0] + ".png"
                            im.save(os.path.join(tex_dir, name))
                            manifest["textures"].append({"path": "Materials & Textures/xonotic/textures/" + name, "source": os.path.relpath(p, data)})
            else:
                # MD3: shader names
                off = struct.unpack_from("<I", dd, 100)[0]  # header.ofsSurfaces
                nsurf = struct.unpack_from("<I", dd, 84)[0]
                for i in range(nsurf):
                    sh_off = off + struct.unpack_from("<I", dd, off + 64 + 7 * 4)[0]
                    shname = dd[sh_off:sh_off + 64].split(b"\0")[0].decode("latin1")
                    base_tex = MAT_ALIASES.get(shname, shname)
                    for suffix in ("", "_glow", "_norm"):
                        p = tex.find(base_tex + suffix)
                        if p and p not in seen:
                            seen.add(p)
                            im = Image.open(p)
                            if im.mode in ("RGB", "L", "P", "CMYK"):
                                im = im.convert("RGB")
                            elif im.mode == "RGBA" and im.getchannel("A").getextrema()[0] >= 250:
                                im = im.convert("RGB")
                            name = os.path.splitext(os.path.basename(p))[0] + ".png"
                            im.save(os.path.join(tex_dir, name))
                            manifest["textures"].append({"path": "Materials & Textures/xonotic/textures/" + name, "source": os.path.relpath(p, data)})
                    off += struct.unpack_from("<I", dd, off + 64 + 10 * 4)[0]  # ofsEnd (relative to surface start)

    # 3. environment textures (from the maps repository, optional local folder)
    if a.envtex and os.path.isdir(a.envtex):
        env_dst = os.path.join(repo, "Materials & Textures/xonotic/env")
        os.makedirs(env_dst, exist_ok=True)
        from PIL import Image
        for key, name in ENV_TEXTURES:
            for ext, suffix in ((".tga", ""), ("_norm.tga", "_norm")):
                p = os.path.join(a.envtex, name + suffix + ".tga")
                if os.path.isfile(p):
                    im = Image.open(p).convert("RGB")
                    outn = name + suffix + ".png"
                    im.save(os.path.join(env_dst, outn))
                    manifest["env_textures"].append({
                        "path": "Materials & Textures/xonotic/env/" + outn,
                        "source": "https://raw.githubusercontent.com/xonotic/xonotic-maps.pk3dir/master/textures/%s%s.tga" % (key, suffix),
                        "license": "GPL-3.0-or-later (xonotic-maps.pk3dir)",
                    })
        print("env textures:", len(manifest["env_textures"]))

    # 4. sounds
    if not a.skip_sounds:
        manifest["sounds"] = copy_sounds(data, repo)
        print("sounds:", len(manifest["sounds"]))

    # 5. original shader scripts for reference
    sh_dir = os.path.join(repo, "Shaders & Lighting/xonotic_originals")
    os.makedirs(sh_dir, exist_ok=True)
    for n in ("weapons.shader", "projectiles.shader", "explosiveammo.shader", "shotgun.shader", "electro.shader", "crylink.shader", "hagar.shader", "arc.shader", "rl.shader", "player_erebus.shader"):
        p = os.path.join(data, "scripts", n)
        if os.path.isfile(p):
            shutil.copy2(p, os.path.join(sh_dir, n))

    # 6. dxf? no. manifest + provenance
    manifest["provenance"] = {
        "source_repository": "https://github.com/xonotic/xonotic-data.pk3dir (master)",
        "data_commit": git_head(data),
        "maps_repository": "https://github.com/xonotic/xonotic-maps.pk3dir (master, environment textures only)",
        "license_code_and_assets": "GNU GPL v3 or later (Xonotic COPYING; CONTRIBUTING.md)",
    }
    json.dump(manifest, open(os.path.join(repo, "data/extraction_manifest.json"), "w"), indent=1)
    print("manifest written; models:", len(manifest["models"]), "textures:", len(manifest["textures"]), "sounds:", len(manifest["sounds"]))


def git_head(path):
    try:
        return subprocess.check_output(["git", "-C", path, "rev-parse", "HEAD"], text=True).strip()
    except Exception:
        return "unknown"


if __name__ == "__main__":
    main()
