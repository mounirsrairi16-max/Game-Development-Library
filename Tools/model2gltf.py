#!/usr/bin/env python3
"""model2gltf.py - convert Xonotic (DarkPlaces) IQM and Quake III MD3 models to glTF 2.0 (.glb).

Source formats:
  * IQM v2 with the DarkPlaces header layout (num_frames, num_framechannels,
    ofs_frames, ofs_bounds).  Supports skinned meshes, joints, animations and
    per-frame bounds.  Animations are decoded from the 16-bit frame channels.
  * MD3 (IDP3) static meshes: frames[0] positions, normals, texcoords, triangles.

Both formats are Z-up / right-handed with Quake units.  The exported glTF keeps
the original coordinates and puts them under a root node with a -90 deg X
rotation, so the model stands upright (Y-up) in Godot, Blender and glTF viewers.

Usage:
  model2gltf.py INPUT OUT.glb [--data DIR] [--skin FILE] [--tex NAME] [--anims a,b]
                [--no-anims] [--lod]

--data DIR   Xonotic data root (contains textures/ and models/), used to find
             textures automatically.
--skin FILE  Xonotic .skin file ("material,texture" lines).
--tex NAME   Force the base colour texture name for every material.
"""
import argparse
import json
import re
import math
import os
import struct
import sys

try:
    from PIL import Image
except Exception:  # pragma: no cover
    Image = None


# ----------------------------------------------------------------------------
# small math helpers (pure python, column-major 4x4)
# ----------------------------------------------------------------------------
def m_identity():
    return [1.0, 0, 0, 0, 0, 1.0, 0, 0, 0, 0, 1.0, 0, 0, 0, 0, 1.0]


def m_mul(a, b):
    r = [0.0] * 16
    for c in range(4):
        for rw in range(3):
            r[c * 4 + rw] = (
                a[0 * 4 + rw] * b[c * 4 + 0]
                + a[1 * 4 + rw] * b[c * 4 + 1]
                + a[2 * 4 + rw] * b[c * 4 + 2]
                + a[3 * 4 + rw] * b[c * 4 + 3]
            )
    r[12], r[13], r[14], r[15] = 0.0, 0.0, 0.0, 1.0
    return r


def m_from_trs(t, q, s):
    x, y, z, w = q
    sx, sy, sz = s
    xx, yy, zz = x * x, y * y, z * z
    xy, xz, yz = x * y, x * z, y * z
    wx, wy, wz = w * x, w * y, w * z
    return [
        (1 - 2 * (yy + zz)) * sx, (2 * (xy + wz)) * sx, (2 * (xz - wy)) * sx, 0.0,
        (2 * (xy - wz)) * sy, (1 - 2 * (xx + zz)) * sy, (2 * (yz + wx)) * sy, 0.0,
        (2 * (xz + wy)) * sz, (2 * (yz - wx)) * sz, (1 - 2 * (xx + yy)) * sz, 0.0,
        t[0], t[1], t[2], 1.0,
    ]


def m_inverse(m):
    """General 4x4 inverse (column-major).  Affine fast path is enough here."""
    inv = [0.0] * 16
    a = m
    inv[0] = (
        a[5] * a[10] * a[15] - a[5] * a[11] * a[14] - a[9] * a[6] * a[15]
        + a[9] * a[7] * a[14] + a[13] * a[6] * a[11] - a[13] * a[7] * a[10]
    )
    inv[4] = (
        -a[4] * a[10] * a[15] + a[4] * a[11] * a[14] + a[8] * a[6] * a[15]
        - a[8] * a[7] * a[14] - a[12] * a[6] * a[11] + a[12] * a[7] * a[10]
    )
    inv[8] = (
        a[4] * a[9] * a[15] - a[4] * a[11] * a[13] - a[8] * a[5] * a[15]
        + a[8] * a[7] * a[13] + a[12] * a[5] * a[11] - a[12] * a[7] * a[9]
    )
    inv[12] = (
        -a[4] * a[9] * a[14] + a[4] * a[10] * a[13] + a[8] * a[5] * a[14]
        - a[8] * a[6] * a[13] - a[12] * a[5] * a[10] + a[12] * a[6] * a[9]
    )
    inv[1] = (
        -a[1] * a[10] * a[15] + a[1] * a[11] * a[14] + a[9] * a[2] * a[15]
        - a[9] * a[3] * a[14] - a[13] * a[2] * a[11] + a[13] * a[3] * a[10]
    )
    inv[5] = (
        a[0] * a[10] * a[15] - a[0] * a[11] * a[14] - a[8] * a[2] * a[15]
        + a[8] * a[3] * a[14] + a[12] * a[2] * a[11] - a[12] * a[3] * a[10]
    )
    inv[9] = (
        -a[0] * a[9] * a[15] + a[0] * a[11] * a[13] + a[8] * a[1] * a[15]
        - a[8] * a[3] * a[13] - a[12] * a[1] * a[11] + a[12] * a[3] * a[9]
    )
    inv[13] = (
        a[0] * a[9] * a[14] - a[0] * a[10] * a[13] - a[8] * a[1] * a[14]
        + a[8] * a[2] * a[13] + a[12] * a[1] * a[10] - a[12] * a[2] * a[9]
    )
    inv[2] = (
        a[1] * a[6] * a[15] - a[1] * a[7] * a[14] - a[5] * a[2] * a[15]
        + a[5] * a[3] * a[14] + a[13] * a[2] * a[7] - a[13] * a[3] * a[6]
    )
    inv[6] = (
        -a[0] * a[6] * a[15] + a[0] * a[7] * a[14] + a[4] * a[2] * a[15]
        - a[4] * a[3] * a[14] - a[12] * a[2] * a[7] + a[12] * a[3] * a[6]
    )
    inv[10] = (
        a[0] * a[5] * a[15] - a[0] * a[7] * a[13] - a[4] * a[1] * a[15]
        + a[4] * a[3] * a[13] + a[12] * a[1] * a[7] - a[12] * a[3] * a[5]
    )
    inv[14] = (
        -a[0] * a[5] * a[14] + a[0] * a[6] * a[13] + a[4] * a[1] * a[14]
        - a[4] * a[2] * a[13] - a[12] * a[1] * a[6] + a[12] * a[2] * a[5]
    )
    inv[3] = (
        -a[1] * a[6] * a[11] + a[1] * a[7] * a[10] + a[5] * a[2] * a[11]
        - a[5] * a[3] * a[10] - a[9] * a[2] * a[7] + a[9] * a[3] * a[6]
    )
    inv[7] = (
        a[0] * a[6] * a[11] - a[0] * a[7] * a[10] - a[4] * a[2] * a[11]
        + a[4] * a[3] * a[10] + a[8] * a[2] * a[7] - a[8] * a[3] * a[6]
    )
    inv[11] = (
        -a[0] * a[5] * a[11] + a[0] * a[7] * a[9] + a[4] * a[1] * a[11]
        - a[4] * a[3] * a[9] - a[8] * a[1] * a[7] + a[8] * a[3] * a[5]
    )
    inv[15] = (
        a[0] * a[5] * a[10] - a[0] * a[6] * a[9] - a[4] * a[1] * a[10]
        + a[4] * a[2] * a[9] + a[8] * a[1] * a[6] - a[8] * a[2] * a[5]
    )
    det = a[0] * inv[0] + a[1] * inv[4] + a[2] * inv[8] + a[3] * inv[12]
    if abs(det) < 1e-12:
        return m_identity()
    det = 1.0 / det
    return [v * det for v in inv]


# ----------------------------------------------------------------------------
# glTF builder
# ----------------------------------------------------------------------------
class GLB:
    def __init__(self):
        self.bin = bytearray()
        self.buffer_views = []
        self.accessors = []
        self.meshes = []
        self.nodes = []
        self.materials = []
        self.textures = []
        self.images = []
        self.samplers = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
        self.animations = []
        self.skins = []

    def view(self, data, target=None):
        while len(self.bin) % 4:
            self.bin.append(0)
        off = len(self.bin)
        self.bin += data
        v = {"buffer": 0, "byteOffset": off, "byteLength": len(data)}
        if target is not None:
            v["target"] = target
        self.buffer_views.append(v)
        return len(self.buffer_views) - 1

    def accessor(self, data, comp, typ, count, minmax=None, normalized=False, target=None, stride=None):
        bv = self.view(data, target)
        a = {"bufferView": bv, "componentType": comp, "count": count, "type": typ}
        if normalized:
            a["normalized"] = True
        if minmax:
            a["min"], a["max"] = minmax
        if stride:
            a["byteStride"] = stride
        self.accessors.append(a)
        return len(self.accessors) - 1

    def f32(self, values, typ, minmax=False, target=None):
        data = struct.pack("<%df" % len(values), *values)
        count = len(values) // {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[typ]
        mm = None
        if minmax:
            comps = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[typ]
            mm = (
                [min(values[i::comps]) for i in range(comps)],
                [max(values[i::comps]) for i in range(comps)],
            )
        return self.accessor(data, 5126, typ, count, mm, target=target)

    def write(self, path, asset_extra=None):
        gltf = {
            "asset": {"version": "2.0", "generator": "Game-Development-Library model2gltf.py (Xonotic)"},
            "scene": 0,
            "scenes": [{"nodes": [0]}],
            "nodes": self.nodes,
            "meshes": self.meshes,
            "accessors": self.accessors,
            "bufferViews": self.buffer_views,
            "buffers": [{"byteLength": len(self.bin)}],
            "samplers": self.samplers,
        }
        for k in ("materials", "textures", "images", "animations", "skins"):
            if getattr(self, k):
                gltf[k] = getattr(self, k)
        if asset_extra:
            gltf["asset"]["extras"] = asset_extra
        while len(self.bin) % 4:
            self.bin.append(0)
        gltf["buffers"][0]["byteLength"] = len(self.bin)
        js = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
        while len(js) % 4:
            js += b" "
        total = 12 + 8 + len(js) + 8 + len(self.bin)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, total))
            f.write(struct.pack("<I4s", len(js), b"JSON"))
            f.write(js)
            f.write(struct.pack("<I4s", len(self.bin), b"BIN\x00"))
            f.write(self.bin)
        return total


# ----------------------------------------------------------------------------
# texture handling
# ----------------------------------------------------------------------------
# Xonotic material name -> texture base name mismatches seen in the stock models
MAT_ALIASES = {
    "RL": "rl2",
    "Hagar": "hagar",
    "SniperRifle": "sniperrifle",
    "shotgun": "arc",
    "electro": "electronew",
    # IQM material names taken from Xonotic shader names (scripts/mnex.shader, scripts/gl.shader)
    "MNex-Diffuse": "mnex",
    "MNex-Diffuse.png": "mnex",
    "grenadelauncher_sight": "glsight01",
}


class Textures:
    def __init__(self, data_dir, glb, force_tex=None):
        self.data_dir = data_dir
        self.glb = glb
        self.force_tex = force_tex
        self.cache = {}
        self.missing = []

    def find(self, name):
        if not self.data_dir or not name:
            return None
        name = name.replace("\\", "/")
        rel = os.path.splitext(name)[0]
        bases = [
            rel,
            os.path.join("textures", rel),
            os.path.join("textures/weapons", rel),
            os.path.join("models", rel),
            os.path.join("models/weapons", rel),
        ]
        for b in bases:
            for bb in (b, b.lower()):
                for ext in (".tga", ".png", ".jpg", ".jpeg"):
                    p = os.path.join(self.data_dir, bb + ext)
                    if os.path.isfile(p):
                        return p
        return None

    def image(self, name):
        if name in self.cache:
            return self.cache[name]
        p = self.find(name)
        if p is None or Image is None:
            self.missing.append(name)
            self.cache[name] = None
            return None
        im = Image.open(p)
        if im.mode == "P":
            im = im.convert("RGBA")
        if im.mode in ("RGB", "L", "CMYK"):
            im = im.convert("RGB")
        elif im.mode == "RGBA":
            # Opaque if no pixel is transparent
            if im.getchannel("A").getextrema()[0] >= 250:
                im = im.convert("RGB")
        import io as _io

        buf = _io.BytesIO()
        im.save(buf, format="PNG")
        data = buf.getvalue()
        bv = self.glb.view(data)
        self.glb.images.append({"bufferView": bv, "mimeType": "image/png", "name": name})
        idx = len(self.glb.images) - 1
        self.glb.textures.append({"source": idx, "sampler": 0})
        self.cache[name] = len(self.glb.textures) - 1
        return self.cache[name]

    def material(self, mat_name, skin_map):
        tex = self.force_tex or skin_map.get(mat_name)
        if tex is None:
            tex = mat_name
        tex = MAT_ALIASES.get(tex, tex)
        base = self.image(tex)
        m = {
            "name": mat_name,
            "pbrMetallicRoughness": {
                "metallicFactor": 0.0,
                "roughnessFactor": 0.55,
            },
            "doubleSided": True,
        }
        if base is not None:
            m["pbrMetallicRoughness"]["baseColorTexture"] = {"index": base}
            if tex in self.cache and self.cache[tex] is not None:
                # alpha mask only when the source had real transparency
                pass
        glow = self.image(tex + "_glow") if self.data_dir else None
        if glow is not None:
            m["emissiveTexture"] = {"index": glow}
            m["emissiveFactor"] = [1.0, 1.0, 1.0]
        nm = self.image(tex + "_norm") if self.data_dir else None
        if nm is not None:
            m["normalTexture"] = {"index": nm}
            m["normalTexture"]["scale"] = 1.0
        self.glb.materials.append(m)
        return len(self.glb.materials) - 1


def parse_skin(path):
    """Xonotic .skin: "material,texture" or "mesh,material,texture" lines."""
    out = {}
    if not path or not os.path.isfile(path):
        return out
    for line in open(path, encoding="latin1"):
        line = line.strip()
        if not line or line.startswith("//"):
            continue
        parts = [p.strip() for p in line.split(",")]
        if len(parts) >= 3:
            out[parts[1]] = parts[2]
            out[parts[0] + "." + parts[1]] = parts[2]
        elif len(parts) == 2:
            out[parts[0]] = parts[1]
    return out


# ----------------------------------------------------------------------------
# IQM reader (DarkPlaces layout)
# ----------------------------------------------------------------------------
IQM_VA = {0: "POSITION", 1: "TEXCOORD", 2: "NORMAL", 3: "TANGENT", 4: "BLENDINDEXES", 5: "BLENDWEIGHTS", 6: "COLOR"}
IQM_FMT = {0: ("b", 1), 1: ("B", 1), 2: ("h", 2), 3: ("H", 2), 4: ("i", 4), 5: ("I", 4), 6: ("e", 2), 7: ("f", 4), 8: ("d", 8)}
IQM_NCOMP = {"POSITION": 3, "TEXCOORD": 2, "NORMAL": 3, "TANGENT": 4, "BLENDINDEXES": 4, "BLENDWEIGHTS": 4, "COLOR": 4}


def read_iqm(data, glb, tex: Textures, skin_map, opts):
    h = struct.unpack("<23I", data[28:120])
    (num_text, ofs_text, num_meshes, ofs_meshes, num_va, num_verts, ofs_va,
     num_tris, ofs_tris, ofs_adj, num_joints, ofs_joints, num_poses, ofs_poses,
     num_anims, ofs_anims, num_frames, num_framechannels, ofs_frames, ofs_bounds,
     num_comment, ofs_comment) = h[:22]
    text = data[ofs_text:ofs_text + num_text]

    def s(off):
        e = text.index(0, off)
        return text[off:e].decode("latin1")

    meshes = [struct.unpack("<6I", data[ofs_meshes + i * 24: ofs_meshes + i * 24 + 24]) for i in range(num_meshes)]
    # vertex arrays
    arrs = {}
    for i in range(num_va):
        typ, flags, fmt, size, off = struct.unpack("<5I", data[ofs_va + i * 20: ofs_va + i * 20 + 20])
        name = IQM_VA.get(typ)
        if name is None or fmt not in IQM_FMT:
            continue
        cfmt, csize = IQM_FMT[fmt]
        arrs[name] = (fmt, size, off, cfmt, csize)

    def read_arr(name):
        fmt, size, off, cfmt, csize = arrs[name]
        ncomp = IQM_NCOMP[name]
        # In IQM the "size" field of a vertex array is the component count.
        stride = size * csize
        out = []
        for v in range(num_verts):
            vals = struct.unpack_from("<%d%s" % (ncomp, cfmt), data, off + v * stride)
            out.append(vals)
        return out

    pos = read_arr("POSITION")
    tc = read_arr("TEXCOORD") if "TEXCOORD" in arrs else [(0.0, 0.0)] * num_verts
    nrm = read_arr("NORMAL") if "NORMAL" in arrs else [(0.0, 0.0, 1.0)] * num_verts
    bi = read_arr("BLENDINDEXES") if "BLENDINDEXES" in arrs else None
    bw = read_arr("BLENDWEIGHTS") if "BLENDWEIGHTS" in arrs else None
    tris = [struct.unpack("<3I", data[ofs_tris + i * 12: ofs_tris + i * 12 + 12]) for i in range(num_tris)]

    has_skin = num_joints > 0 and bi is not None and bw is not None
    g = glb
    # nodes: 0 = root (rotation -90 X)
    root_q = [-math.sin(math.pi / 4), 0.0, 0.0, math.cos(math.pi / 4)]
    g.nodes.append({"name": "Root", "rotation": root_q, "children": []})
    joint_nodes = {}
    if has_skin:
        joints = []
        for j in range(num_joints):
            o = ofs_joints + j * 48
            nm, par, tx, ty, tz, qx, qy, qz, qw, sx, sy, sz = struct.unpack("<Ii10f", data[o:o + 48])
            joints.append({"name": s(nm), "parent": par, "t": (tx, ty, tz), "q": (qx, qy, qz, qw), "s": (sx, sy, sz)})
        for j, jd in enumerate(joints):
            node = {"name": jd["name"], "translation": list(jd["t"]), "rotation": list(jd["q"]), "scale": list(jd["s"])}
            g.nodes.append(node)
            joint_nodes[j] = len(g.nodes) - 1
        for j, jd in enumerate(joints):
            n = g.nodes[joint_nodes[j]]
            if jd["parent"] >= 0:
                pn = g.nodes[joint_nodes[jd["parent"]]]
                pn.setdefault("children", []).append(joint_nodes[j])
            else:
                g.nodes[0]["children"].append(joint_nodes[j])
        # inverse bind matrices
        world = {}

        def world_of(j):
            if j in world:
                return world[j]
            jd = joints[j]
            local = m_from_trs(jd["t"], jd["q"], jd["s"])
            m = m_mul(world_of(jd["parent"]), local) if jd["parent"] >= 0 else local
            world[j] = m
            return m

        ibm = []
        for j in range(num_joints):
            ibm += m_inverse(world_of(j))
        ibm_acc = g.f32(ibm, "MAT4")
        skin = {"joints": [joint_nodes[j] for j in range(num_joints)], "inverseBindMatrices": ibm_acc}
        g.skins.append(skin)
    else:
        joints = []

    # shared vertex accessors (IQM vertex arrays are global; ranges per mesh)
    a_pos = g.f32([c for p in pos for c in p], "VEC3", minmax=True, target=34962)
    a_tc = g.f32([v for t in tc for v in (t[0], 1.0 - t[1])], "VEC2", target=34962)
    a_nrm = g.f32([c for n in nrm for c in n], "VEC3", target=34962)
    a_joints = a_weights = None
    if has_skin:
        jb = bytearray()
        for b in bi:
            jb += struct.pack("<4B", *[min(255, max(0, int(x))) for x in b])
        a_joints = g.accessor(bytes(jb), 5121, "VEC4", num_verts, target=34962)
        wb = bytearray()
        for w in bw:
            wb += struct.pack("<4B", *[min(255, max(0, int(x))) for x in w])
        a_weights = g.accessor(bytes(wb), 5121, "VEC4", num_verts, normalized=True, target=34962)

    at = {"POSITION": a_pos, "TEXCOORD_0": a_tc, "NORMAL": a_nrm}
    if has_skin:
        at["JOINTS_0"] = a_joints
        at["WEIGHTS_0"] = a_weights

    prims = []
    for (mname, mat, first_v, nv, first_t, nt) in meshes:
        tri_v = []
        for t in tris[first_t:first_t + nt]:
            tri_v += [t[0] - first_v, t[1] - first_v, t[2] - first_v]
        idx_data = struct.pack("<%dI" % len(tri_v), *tri_v)
        ia = g.accessor(idx_data, 5125, "SCALAR", len(tri_v), target=34963)
        mat_idx = tex.material(s(mat), skin_map)
        in_range = first_v == 0 and nv == num_verts
        if in_range:
            attrs = at
        else:
            # sub-range mesh: build compact accessors from the source arrays
            lo = first_v
            hi = first_v + nv
            sub = {}
            sub["POSITION"] = g.f32([c for pp in pos[lo:hi] for c in pp], "VEC3", minmax=True, target=34962)
            sub["TEXCOORD_0"] = g.f32([v for tt in tc[lo:hi] for v in (tt[0], 1.0 - tt[1])], "VEC2", target=34962)
            sub["NORMAL"] = g.f32([c for nn in nrm[lo:hi] for c in nn], "VEC3", target=34962)
            if has_skin:
                jb = bytearray()
                for bb in bi[lo:hi]:
                    jb += struct.pack("<4B", *[min(255, max(0, int(x))) for x in bb])
                sub["JOINTS_0"] = g.accessor(bytes(jb), 5121, "VEC4", nv, target=34962)
                wb = bytearray()
                for ww in bw[lo:hi]:
                    wb += struct.pack("<4B", *[min(255, max(0, int(x))) for x in ww])
                sub["WEIGHTS_0"] = g.accessor(bytes(wb), 5121, "VEC4", nv, normalized=True, target=34962)
            attrs = sub
        prims.append({"attributes": attrs, "indices": ia, "material": mat_idx, "mode": 4})
    g.meshes.append({"name": "Mesh", "primitives": prims})
    mesh_node = {"name": "Mesh", "mesh": len(g.meshes) - 1}
    if has_skin:
        mesh_node["skin"] = 0
    g.nodes.append(mesh_node)
    g.nodes[0]["children"].append(len(g.nodes) - 1)

    # animations
    if num_anims and num_frames and num_framechannels and not opts.get("no_anims"):
        anims = []
        for i in range(num_anims):
            o = ofs_anims + i * 20
            nm, first_frame, nfr, frate, flags = struct.unpack("<3IfI", data[o:o + 20])
            anims.append((s(nm), first_frame, nfr, frate, flags))
        if opts.get("framegroups"):
            # DarkPlaces .framegroups file overrides the animation list: each line is
            #   first_frame num_frames fps loop // name
            fg = []
            for line in open(opts["framegroups"], encoding="latin1"):
                m = re.match(r"^\s*(\d+)\s+(\d+)\s+([\d.]+)\s+(\d)\s*(?://\s*(.*))?$", line)
                if m and (m.group(5) or "").strip():
                    fg.append((m.group(5).strip(), int(m.group(1)), int(m.group(2)), float(m.group(3)), int(m.group(4))))
            if fg:
                anims = fg
        poses = []
        ch_base = []
        ch_total = 0
        for p in range(num_poses):
            o = ofs_poses + p * 88
            parent, mask = struct.unpack("<iI", data[o:o + 8])
            offs = struct.unpack("<10f", data[o + 8:o + 48])
            scl = struct.unpack("<10f", data[o + 48:o + 88])
            poses.append((mask, offs, scl))
            ch_base.append(ch_total)
            ch_total += bin(mask).count("1")
        assert ch_total == num_framechannels, "IQM frame channel count mismatch: %d vs %d" % (ch_total, num_framechannels)

        def frame_vals(frame, p):
            mask, offs, scl = poses[p]
            ch0 = ch_base[p]
            base = ofs_frames + frame * num_framechannels * 2
            out = [0.0] * 10
            k = 0
            for c in range(10):
                if mask & (1 << c):
                    u = struct.unpack_from("<H", data, base + (ch0 + k) * 2)[0]
                    k += 1
                    out[c] = offs[c] + scl[c] * u
                else:
                    out[c] = offs[c]
            return out

        wanted = None
        if opts.get("anims"):
            wanted = set(a.strip() for a in opts["anims"].split(","))

        for nm, first_frame, nfr, frate, flags in anims:
            if wanted is not None and nm not in wanted:
                continue
            if not has_skin:
                continue
            frate = frate if frate > 0 else 30.0
            times = [i / frate for i in range(nfr)]
            time_acc = g.f32(times, "SCALAR", minmax=True)
            samplers = []
            channels = []
            for p in range(num_poses):
                if p >= num_joints:
                    break
                node = joint_nodes[p]
                tr = []
                ro = []
                sc = []
                vary_t = vary_r = vary_s = False
                first = None
                for i in range(nfr):
                    v = frame_vals(first_frame + i, p)
                    t = v[0:3]
                    q = v[3:7]
                    sca = v[7:10]
                    if first is None:
                        first = (t, q, sca)
                    else:
                        if any(abs(t[k] - first[0][k]) > 1e-4 for k in range(3)):
                            vary_t = True
                        if any(abs(q[k] - first[1][k]) > 1e-4 for k in range(4)):
                            vary_r = True
                        if any(abs(sca[k] - first[2][k]) > 1e-4 for k in range(3)):
                            vary_s = True
                    tr += t
                    ro += q
                    sc += sca
                # flip quaternion sign continuity
                for i in range(1, nfr):
                    a = ro[(i - 1) * 4:i * 4]
                    b = ro[i * 4:i * 4 + 4]
                    if sum(a[k] * b[k] for k in range(4)) < 0:
                        ro[i * 4:i * 4 + 4] = [-x for x in b]
                if vary_t:
                    samplers.append({"input": time_acc, "output": g.f32(tr, "VEC3"), "interpolation": "LINEAR"})
                    channels.append({"sampler": len(samplers) - 1, "target": {"node": node, "path": "translation"}})
                if vary_r:
                    samplers.append({"input": time_acc, "output": g.f32(ro, "VEC4"), "interpolation": "LINEAR"})
                    channels.append({"sampler": len(samplers) - 1, "target": {"node": node, "path": "rotation"}})
                if vary_s:
                    samplers.append({"input": time_acc, "output": g.f32(sc, "VEC3"), "interpolation": "LINEAR"})
                    channels.append({"sampler": len(samplers) - 1, "target": {"node": node, "path": "scale"}})
            if channels:
                g.animations.append({"name": nm, "samplers": samplers, "channels": channels})
    info = {"format": "IQM-DarkPlaces", "vertices": num_verts, "triangles": num_tris, "joints": num_joints,
            "frames": num_frames, "animations": len(g.animations), "meshes": num_meshes}
    return info


# ----------------------------------------------------------------------------
# MD3 reader (static: frame 0)
# ----------------------------------------------------------------------------
def read_md3(data, glb, tex: Textures, skin_map, opts):
    g = glb
    # header: magic[4], version, flags, name[64], numFrames, numTags, numSurfaces, numSkins,
    #         ofsFrames, ofsTags, ofsSurfaces, ofsEnd
    magic, ver, flags = struct.unpack("<4sII", data[:12])
    name = data[12:12 + 64].split(b"\0")[0].decode("latin1")
    num_frames, num_tags, num_surfs, num_skins, ofs_frames, ofs_tags, ofs_surfs, ofs_end = struct.unpack("<8I", data[76:108])
    # frame 0: mins[3], maxs[3], origin[3], radius, name[16]
    fr = struct.unpack("<10f", data[ofs_frames:ofs_frames + 40])
    tx, ty, tz = fr[6], fr[7], fr[8]
    root_q = [-math.sin(math.pi / 4), 0.0, 0.0, math.cos(math.pi / 4)]
    g.nodes.append({"name": "Root", "rotation": root_q, "children": []})
    prims = []
    total_v = total_t = 0
    off = ofs_surfs
    for si in range(num_surfs):
        sname = data[off:off + 64].split(b"\0")[0].decode("latin1")
        # Xonotic's decompiled MD3 surface header: [0]=flags [1]=? [2]=numShaders [3]=? [4]=numVerts
        # [5]=numTriangles [6]=ofsTriangles [7]=ofsShaders [8]=ofsST [9]=ofsXYZ, then ofsEnd
        _w = struct.unpack("<11I", data[off + 64:off + 108])
        nsh, nv, nt, ofs_tri, ofs_sh, ofs_st, ofs_xyz, ofs_end_s = _w[2], _w[4], _w[5], _w[6], _w[7], _w[8], _w[9], _w[10]
        nsh = 1
        ofs_tri += off
        ofs_sh += off
        ofs_st += off
        ofs_xyz += off
        ofs_end_s += off
        shname = data[ofs_sh:ofs_sh + 64].split(b"\0")[0].decode("latin1")
        pos = []
        nrm = []
        for v in range(nv):
            x, y, z, nb0, nb1 = struct.unpack_from("<3h2B", data, ofs_xyz + v * 8)
            pos += [x / 64.0 + tx, y / 64.0 + ty, z / 64.0 + tz]
            lat = nb0 * (2.0 * math.pi / 255.0)
            lng = nb1 * (2.0 * math.pi / 255.0)
            nrm += [math.cos(lng) * math.cos(lat), math.sin(lng) * math.cos(lat), math.sin(lat)]
        tcs = []
        for v in range(nv):
            s, t = struct.unpack_from("<2f", data, ofs_st + v * 8)
            tcs += [s, 1.0 - t]
        idxs = []
        for t in range(nt):
            a, b, c = struct.unpack_from("<3i", data, ofs_tri + t * 12)
            idxs += [a, b, c]
        a_pos = g.f32(pos, "VEC3", minmax=True, target=34962)
        a_tc = g.f32(tcs, "VEC2", target=34962)
        a_nrm = g.f32(nrm, "VEC3", target=34962)
        ia = g.accessor(struct.pack("<%dI" % len(idxs), *idxs), 5125, "SCALAR", len(idxs), target=34963)
        mat_idx = tex.material(shname, skin_map)
        prims.append({"attributes": {"POSITION": a_pos, "TEXCOORD_0": a_tc, "NORMAL": a_nrm}, "indices": ia,
                      "material": mat_idx, "mode": 4})
        total_v += nv
        total_t += nt
        off = ofs_end_s
    g.meshes.append({"name": "Mesh", "primitives": prims})
    g.nodes.append({"name": "Mesh", "mesh": len(g.meshes) - 1})
    g.nodes[0]["children"].append(len(g.nodes) - 1)
    return {"format": "MD3", "vertices": total_v, "triangles": total_t, "joints": 0, "frames": num_frames,
            "animations": 0, "meshes": num_surfs}


def convert(src, dst, data_dir=None, skin=None, texname=None, anims=None, no_anims=False, framegroups=None):
    data = open(src, "rb").read()
    glb = GLB()
    tex = Textures(data_dir, glb, force_tex=texname)
    skin_map = parse_skin(skin)
    opts = {"anims": anims, "no_anims": no_anims, "framegroups": framegroups}
    magic = data[:16]
    if magic.startswith(b"INTERQUAKEMODEL"):
        info = read_iqm(data, glb, tex, skin_map, opts)
    elif data[:4] == b"IDP3":
        info = read_md3(data, glb, tex, skin_map, opts)
    else:
        raise SystemExit("%s: unsupported model format (magic %r)" % (src, magic[:12]))
    info["source"] = os.path.basename(src)
    info["textures_missing"] = tex.missing
    glb.write(dst, info)
    info["bytes"] = os.path.getsize(dst)
    return info


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("input")
    ap.add_argument("output")
    ap.add_argument("--data", default=None, help="Xonotic data root for texture lookup")
    ap.add_argument("--skin", default=None, help="Xonotic .skin file")
    ap.add_argument("--tex", default=None, help="force base texture name")
    ap.add_argument("--anims", default=None, help="comma separated animation names to keep")
    ap.add_argument("--no-anims", action="store_true")
    ap.add_argument("--framegroups", default=None, help="DarkPlaces .framegroups file (overrides the IQM animation list)")
    a = ap.parse_args()
    info = convert(a.input, a.output, a.data, a.skin, a.tex, a.anims, a.no_anims, a.framegroups)
    print(json.dumps(info))


if __name__ == "__main__":
    main()
