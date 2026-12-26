#!/usr/bin/env python3
"""Builds data/vfx_library.json: named Godot 4 VFX presets inspired by the Red
Eclipse 2 fx definitions (see Tools/re2_vfx_inventory.py).  Run:
  python3 Tools/build_vfx_library.py
All numbers are metres / seconds / RGB 0..1.  The runtime (VFX/gdl_vfx.gd) reads
only the JSON, so the data file can be edited without touching code.
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def light(color, energy=6.0, rng=12.0, dur=0.35, offset=(0, 0.2, 0), tintable=True):
    return {"type": "light", "color": list(color), "energy": energy, "range": rng,
            "duration": dur, "offset": list(offset), "tintable": tintable}


def flash(color, size=2.0, dur=0.15, offset=(0, 0, 0), tintable=True):
    return {"type": "flash", "color": list(color), "size": size, "duration": dur,
            "offset": list(offset), "tintable": tintable}


def shock(color, radius=4.0, dur=0.4, thickness=0.1, offset=(0, 0.08, 0)):
    return {"type": "shockwave", "color": list(color), "radius": radius, "duration": dur,
            "thickness": thickness, "offset": list(offset)}


def part(kind, color, color_end=None, alpha=1.0, amount=20, lifetime=0.7, var=0.35,
         speed=(3.0, 9.0), spread=180.0, gravity=-6.0, damping=1.5, size=(0.05, 0.12),
         grow=1.0, direction="normal", explosiveness=0.95, additive=True, offset=0.03,
         tintable=False):
    return {"type": "particles", "kind": kind, "color": list(color),
            "color_end": list(color_end if color_end is not None else color), "alpha": alpha,
            "amount": amount, "lifetime": lifetime, "lifetime_var": var,
            "speed_min": speed[0], "speed_max": speed[1], "spread": spread,
            "gravity": gravity, "damping": damping, "size_min": size[0], "size_max": size[1],
            "grow": grow, "direction": direction, "explosiveness": explosiveness,
            "additive": additive, "offset": offset, "tintable": tintable}


def decal(tex="scorch", size=(2.5, 2.5), dur=14.0, tint=(0.012, 0.012, 0.014), alpha=0.92, offset=0.25):
    return {"type": "decal", "texture": tex, "size": list(size), "duration": dur,
            "tint": list(tint), "alpha": alpha, "offset": offset}


def beam(color, length=3.0, width=0.08, dur=0.12):
    return {"type": "beam", "color": list(color), "length": length, "width": width, "duration": dur}


def smoke(color=(0.32, 0.30, 0.28), end=(0.10, 0.10, 0.11), amount=20, lifetime=2.4,
          speed=(0.5, 2.8), size=(0.9, 2.2), grow=3.6, spread=150.0, gravity=0.6, alpha=0.62):
    return part("smoke", color, end, alpha, amount, lifetime, 0.4, speed, spread, gravity, 1.2,
                size, grow, "normal", 0.9, False)


def fire(color=(1.0, 0.62, 0.22), end=(0.85, 0.14, 0.02), amount=24, lifetime=0.55,
         speed=(1.5, 6.0), size=(0.5, 1.3), grow=0.5, spread=180.0, gravity=-3.0, alpha=0.9):
    return part("fire", color, end, alpha, amount, lifetime, 0.4, speed, spread, gravity, 1.0,
                size, grow, "normal", 0.95, True)


def sparks(color=(1.0, 0.78, 0.4), end=(1.0, 0.3, 0.05), amount=36, lifetime=0.7,
           speed=(7.0, 18.0), size=(0.05, 0.12), spread=180.0, gravity=-9.0, damping=2.0, alpha=1.0):
    return part("spark", color, end, alpha, amount, lifetime, 0.45, speed, spread, gravity,
                damping, size, 0.5, "normal", 0.97, True)


def explosion(color, end, radius, flash_size, sparks_n, fire_n, smoke_n, decal_tex="scorch",
              decal_size=None, decal_tint=(0.012, 0.012, 0.014), light_e=6.5, smoke_color=None,
              tintable=False, debris_n=None):
    dsize = decal_size if decal_size else (radius * 0.66, radius * 0.66)
    sc = smoke_color if smoke_color else (0.32, 0.30, 0.28)
    if debris_n is None:
        debris_n = max(6, sparks_n // 3)
    debris_col = (0.42, 0.36, 0.30)
    debris_end = (0.18, 0.15, 0.13)
    return [
        light(color, light_e, radius * 2.2, 0.4, (0, 0.7, 0), tintable),
        flash((min(1.0, color[0] * 0.9 + 0.1), min(1.0, color[1] * 0.9 + 0.1), min(1.0, color[2] * 0.9 + 0.1)),
              flash_size, 0.2, (0, 0.25, 0), tintable),
        shock(color, radius, 0.45, 0.06),
        fire(color, end, fire_n, 0.68, (2.0, radius * 1.6), (0.6, 1.7), 0.5, 180.0, -3.0, 0.88),
        sparks((min(1.0, color[0] * 0.7 + 0.3), min(1.0, color[1] * 0.7 + 0.3), min(1.0, color[2] * 0.7 + 0.3)),
               end, sparks_n, 0.8, (6.0, radius * 3.4), (0.05, 0.13), 180.0, -9.0, 2.0, 1.0),
        part("debris", debris_col, debris_end, 0.95, debris_n, 1.4, 0.4, (1.5, radius * 0.9),
             120.0, -12.0, 2.5, (0.18, 0.45), 0.8, "normal", 0.92, False, 0.03),
        smoke(sc, (0.10, 0.10, 0.11), smoke_n + 8, 2.4, (0.8, radius * 0.7), (0.5, radius * 0.3), 3.8, 150.0, 0.7, 0.68),
        decal(decal_tex, dsize, 16.0, decal_tint, 0.92),
    ]


effects = {}
meta = {}


def add(name, title, category, emitters, tintable=False):
    effects[name] = {"title": title, "category": category, "tintable": tintable, "emitters": emitters}


# ---------------------------------------------------------------------------
# Explosions (priority 1)
# ---------------------------------------------------------------------------
add("explosion_rocket", "Rocket explosion", "explosion",
    explosion((1.0, 0.52, 0.18), (0.85, 0.12, 0.02), 5.5, 3.0, 40, 30, 16, light_e=6.5), tintable=True)
add("explosion_grenade", "Grenade / mortar explosion", "explosion",
    explosion((1.0, 0.42, 0.10), (0.8, 0.08, 0.01), 6.5, 3.4, 48, 36, 20, light_e=7.0), tintable=True)
add("explosion_hagar", "Hagar cluster explosion", "explosion",
    explosion((1.0, 0.66, 0.20), (0.9, 0.22, 0.02), 4.2, 2.4, 26, 24, 10, light_e=5.0), tintable=True)
add("explosion_mine", "Mine explosion", "explosion",
    explosion((0.42, 0.68, 1.0), (0.08, 0.28, 1.0), 6.0, 2.6, 46, 20, 14,
              decal_size=(3.4, 3.4), light_e=7.5, smoke_color=(0.22, 0.24, 0.3)))
add("explosion_flak", "Flak airburst", "explosion",
    explosion((1.0, 0.76, 0.32), (1.0, 0.28, 0.04), 4.5, 2.2, 54, 18, 14, decal_size=(2.2, 2.2)))
add("explosion_energy", "Energy / plasma explosion", "explosion",
    explosion((0.28, 0.5, 1.0), (0.08, 0.16, 0.85), 4.8, 2.6, 32, 28, 10,
              decal_tex="burn", decal_tint=(0.02, 0.04, 0.12), light_e=6.0, smoke_color=(0.2, 0.23, 0.32)))
add("explosion_trident", "Trident / electro explosion", "explosion",
    explosion((0.32, 0.8, 1.0), (0.06, 0.32, 1.0), 4.4, 2.4, 44, 20, 10,
              decal_tex="burn", decal_size=(2.4, 2.4), decal_tint=(0.02, 0.06, 0.14), light_e=7.0,
              smoke_color=(0.2, 0.25, 0.32)))
add("explosion_acid", "Acid splash", "explosion",
    explosion((0.42, 1.0, 0.18), (0.1, 0.55, 0.03), 3.8, 2.0, 26, 24, 10,
              decal_tex="splat", decal_size=(2.6, 2.6), decal_tint=(0.06, 0.22, 0.03), light_e=4.0,
              smoke_color=(0.2, 0.28, 0.14)))
add("explosion_small", "Small explosion", "explosion",
    explosion((1.0, 0.58, 0.22), (0.9, 0.18, 0.03), 2.8, 1.6, 18, 16, 7,
              decal_size=(1.8, 1.8), light_e=4.0), tintable=True)

# ---------------------------------------------------------------------------
# Muzzle flashes (priority 2)
# ---------------------------------------------------------------------------
def muzzle(color, size, light_e, spark_n, spark_col, smoke_n=2, beam_len=0.0, add_fire=0):
    em = [
        light(color, light_e * 1.25, 7.0, 0.09, (0, 0, 0)),
        flash((min(1.0, color[0] * 0.85 + 0.15), min(1.0, color[1] * 0.85 + 0.15), min(1.0, color[2] * 0.85 + 0.15)),
              size * 1.4, 0.1, (0, 0, 0), True),
        part("spark", spark_col, (min(1.0, spark_col[0]), spark_col[1] * 0.45, spark_col[2] * 0.3), 1.0,
             spark_n + 3, 0.24, 0.4, (3.0, 9.0), 22.0, -2.0, 4.0, (0.03, 0.06), 0.5, "dir", 0.9, True),
        part("smoke", (0.45, 0.44, 0.43), (0.25, 0.25, 0.25), 0.3, smoke_n + 3, 0.8, 0.3,
             (0.4, 1.4), 28.0, 0.5, 2.0, (0.12, 0.3), 3.0, "dir", 0.8, False, 0.08),
    ]
    if beam_len > 0.0:
        em.append(beam(color, beam_len, 0.06, 0.08))
    if add_fire > 0:
        em.append(part("fire", color, (0.9, 0.25, 0.03), 0.85, add_fire, 0.26, 0.3, (2.0, 6.0),
                       16.0, -1.0, 2.5, (0.12, 0.3), 0.5, "dir", 0.92, True, 0.1))
    return em


add("muzzle_pistol", "Blaster / pistol muzzle flash", "muzzle",
    muzzle((1.0, 0.62, 0.2), 0.36, 2.2, 5, (1.0, 0.72, 0.3), 2), tintable=True)
add("muzzle_shotgun", "Shotgun muzzle flash", "muzzle",
    muzzle((1.0, 0.72, 0.32), 0.6, 4.0, 14, (1.0, 0.8, 0.45), 5), tintable=True)
add("muzzle_rifle", "Machinegun muzzle flash", "muzzle",
    muzzle((1.0, 0.58, 0.18), 0.42, 2.8, 8, (1.0, 0.78, 0.36), 3), tintable=True)
add("muzzle_energy", "Energy muzzle flash", "muzzle",
    muzzle((0.28, 0.58, 1.0), 0.46, 3.0, 8, (0.55, 0.8, 1.0), 2))
add("muzzle_plasma", "Plasma muzzle flash", "muzzle",
    muzzle((0.62, 0.32, 1.0), 0.48, 3.2, 8, (0.82, 0.55, 1.0), 2))
add("muzzle_flame", "Flame muzzle burst", "muzzle",
    muzzle((1.0, 0.42, 0.1), 0.38, 2.8, 4, (1.0, 0.55, 0.18), 2, 0.0, 10))
add("muzzle_beam", "Beam muzzle flash", "muzzle",
    muzzle((0.28, 0.72, 1.0), 0.34, 2.8, 4, (0.55, 0.88, 1.0), 0, 2.2))
add("muzzle_generic", "Generic muzzle flash (colour override)", "muzzle",
    muzzle((1.0, 0.7, 0.32), 0.42, 2.8, 6, (1.0, 0.82, 0.45), 2), tintable=True)

# ---------------------------------------------------------------------------
# Surface impacts (priority 3)
# ---------------------------------------------------------------------------
def impact(color, end, flash_size, sparks_n, decal_tex, decal_size, decal_tint,
           smoke_n=2, light_e=1.8, spark_speed=(2.0, 7.0), extra=None, tintable=False,
           additive_glow=0.0, grow=0.5):
    em = [
        light(color, light_e, 5.0, 0.12, (0, 0, 0), tintable),
        flash((min(1.0, color[0] * 0.85 + 0.15), min(1.0, color[1] * 0.85 + 0.15), min(1.0, color[2] * 0.85 + 0.15)),
              flash_size, 0.16, (0, 0, 0), tintable),
        part("spark", color, end, 1.0, sparks_n, 0.45, 0.45, spark_speed, 58.0, -8.0, 2.2,
             (0.04, 0.095), grow, "normal", 0.95, True, 0.02, tintable),
        part("smoke", (0.36, 0.34, 0.31), (0.16, 0.15, 0.14), 0.34, smoke_n, 0.95, 0.35,
             (0.3, 1.2), 45.0, 0.4, 2.0, (0.12, 0.3), 2.8, "normal", 0.85, False, 0.04),
        decal(decal_tex, decal_size, 12.0, decal_tint, 0.92),
    ]
    if additive_glow > 0.0:
        em.append(part("glow", color, end, 0.7, 4, 0.32, 0.2, (0.2, 0.9), 180.0, 0.0, 2.0,
                       (additive_glow * 0.5, additive_glow), 1.4, "normal", 1.0, True, 0.03))
    if extra:
        em.extend(extra)
    return em


add("impact_bullet", "Bullet impact (metal / concrete)", "impact",
    impact((1.0, 0.72, 0.35), (1.0, 0.3, 0.05), 0.3, 10, "bullet", (0.22, 0.22), (0.012, 0.012, 0.014)),
    tintable=True)
add("impact_pellet", "Shotgun pellet impact", "impact",
    impact((1.0, 0.8, 0.45), (1.0, 0.35, 0.08), 0.2, 5, "bullet", (0.16, 0.16), (0.012, 0.012, 0.014),
           1, 1.2), tintable=True)
add("impact_energy", "Energy bolt impact", "impact",
    impact((0.3, 0.55, 1.0), (0.08, 0.2, 0.9), 0.5, 9, "burn", (0.8, 0.8), (0.02, 0.04, 0.12),
           2, 2.4, (2.5, 8.0), None, False, 1.1, 1.3))
add("impact_electro", "Electro / trident impact", "impact",
    impact((0.35, 0.8, 1.0), (0.08, 0.38, 1.0), 0.55, 16, "burn", (0.6, 0.6), (0.02, 0.06, 0.14),
           3, 3.0, (3.0, 10.0), None, False, 0.9, 1.3))
add("impact_water", "Water / liquid splash", "impact",
    [flash((0.8, 0.9, 1.0), 0.22, 0.1),
     part("spark", (0.75, 0.88, 1.0), (0.55, 0.75, 1.0), 0.8, 16, 0.55, 0.4, (1.5, 4.5),
          70.0, -9.0, 1.0, (0.05, 0.14), 1.1, "normal", 0.9, True, 0.02),
     part("smoke", (0.7, 0.8, 0.85), (0.5, 0.6, 0.65), 0.22, 3, 0.5, 0.3, (0.3, 1.0), 45.0,
          0.3, 2.0, (0.15, 0.4), 2.4, "normal", 0.85, False, 0.03)])
add("impact_blood", "Blood splat", "impact",
    [decal("splat", (0.65, 0.65), 12.0, (0.35, 0.02, 0.02), 0.85),
     part("spark", (0.6, 0.04, 0.03), (0.3, 0.01, 0.01), 0.9, 14, 0.5, 0.4, (1.0, 4.0),
          60.0, -9.0, 1.0, (0.05, 0.12), 0.4, "normal", 0.92, False, 0.03)])
add("impact_generic", "Generic impact (colour override)", "impact",
    impact((1.0, 0.9, 0.6), (1.0, 0.5, 0.15), 0.26, 9, "bullet", (0.2, 0.2), (0.05, 0.045, 0.04)),
    tintable=True)

# ---------------------------------------------------------------------------
# Smoke / fire / persistent trails (priority 4)
# ---------------------------------------------------------------------------
add("smoke_puff", "Smoke puff", "smoke",
    [smoke((0.36, 0.34, 0.32), (0.1, 0.1, 0.11), 20, 2.4, (0.9, 3.2), (0.35, 0.9), 3.8, 80.0, 0.9, 0.55),
     part("glow", (1.0, 0.7, 0.4), (1.0, 0.4, 0.2), 0.3, 2, 0.35, 0.2, (0.1, 0.4), 60.0, 0.3,
          2.0, (0.3, 0.6), 1.2, "normal", 1.0, True, 0.05)])
add("fire_burn", "Fire / flame burst", "fire",
    [light((1.0, 0.55, 0.2), 3.0, 5.5, 0.35, (0, 0.5, 0)),
     part("fire", (1.0, 0.55, 0.15), (0.85, 0.12, 0.02), 0.88, 26, 0.78, 0.4, (2.0, 5.5), 60.0,
          -3.2, 1.0, (0.5, 1.1), 0.4, "normal", 0.8, True, 0.08),
     part("spark", (1.0, 0.7, 0.3), (1.0, 0.25, 0.05), 0.9, 10, 0.85, 0.4, (1.0, 4.0), 45.0,
          -2.0, 1.2, (0.03, 0.07), 0.6, "normal", 0.8, True, 0.08),
     smoke((0.3, 0.28, 0.26), (0.08, 0.08, 0.08), 7, 1.9, (0.6, 1.8), (0.28, 0.6), 3.0, 60.0, 0.8, 0.4)])
add("trail_rocket", "Rocket smoke + flame trail", "trail",
    [part("fire", (1.0, 0.62, 0.25), (0.9, 0.2, 0.03), 0.9, 22, 0.32, 0.3, (0.2, 0.9), 22.0,
          -0.3, 1.5, (0.26, 0.6), 0.4, "normal", 0.6, True, 0.0),
     part("smoke", (0.34, 0.32, 0.3), (0.1, 0.1, 0.1), 0.5, 14, 1.1, 0.35, (0.1, 0.5), 32.0,
          0.25, 1.5, (0.28, 0.62), 3.0, "normal", 0.4, False, 0.0),
     part("glow", (1.0, 0.6, 0.3), (1.0, 0.35, 0.15), 0.6, 2, 0.12, 0.2, (0.05, 0.2), 180.0, 0.0,
          2.0, (0.35, 0.5), 0.9, "normal", 1.0, True, 0.0)])
add("trail_energy", "Energy projectile trail", "trail",
    [part("fire", (0.45, 0.65, 1.0), (0.12, 0.2, 0.85), 0.85, 16, 0.28, 0.3, (0.1, 0.6), 25.0,
          0.0, 2.0, (0.14, 0.34), 0.4, "normal", 0.5, True, 0.0),
     part("spark", (0.7, 0.88, 1.0), (0.2, 0.4, 1.0), 0.9, 6, 0.4, 0.4, (0.3, 1.2), 45.0, 0.2,
          1.5, (0.025, 0.05), 0.5, "normal", 0.6, True, 0.0)])
add("trail_smoke", "Slow projectile smoke trail", "trail",
    [part("smoke", (0.2, 0.2, 0.2), (0.08, 0.08, 0.08), 0.33, 12, 1.2, 0.35, (0.05, 0.4), 35.0,
          0.35, 1.5, (0.2, 0.5), 2.6, "normal", 0.35, False, 0.0),
     part("glow", (1.0, 0.5, 0.3), (0.8, 0.2, 0.1), 0.4, 2, 0.15, 0.2, (0.05, 0.2), 180.0, 0.0,
          2.0, (0.16, 0.26), 0.8, "normal", 1.0, True, 0.0)])

# ---------------------------------------------------------------------------
# Beams / misc
# ---------------------------------------------------------------------------
add("beam_laser", "Laser / beam tear", "beam",
    [beam((0.3, 0.75, 1.0), 3.0, 0.07, 0.16),
     flash((0.55, 0.86, 1.0), 0.38, 0.12, (0, 0, 0), True),
     light((0.45, 0.75, 1.0), 3.0, 7.0, 0.14, (0, 0, 0)),
     part("spark", (0.7, 0.9, 1.0), (0.2, 0.4, 1.0), 0.9, 6, 0.35, 0.4, (1.0, 4.0), 35.0,
          -2.0, 2.0, (0.03, 0.06), 0.5, "dir", 0.9, True, 0.05)])
add("light_flash", "Light-only sub effect", "utility",
    [light((1.0, 0.75, 0.45), 2.0, 5.0, 0.12, (0, 0, 0)),
     flash((1.0, 0.85, 0.6), 0.35, 0.08, (0, 0, 0), True)])
add("pickup_sparkle", "Pickup / item spawn sparkle", "utility",
    [light((0.6, 0.85, 1.0), 2.2, 6.0, 0.5, (0, 0.4, 0)),
     flash((0.7, 0.9, 1.0), 0.9, 0.3, (0, 0.4, 0)),
     shock((0.55, 0.8, 1.0), 1.4, 0.45, 0.14, (0, 0.12, 0)),
     part("spark", (1.0, 0.9, 0.55), (0.5, 0.8, 1.0), 0.95, 18, 0.9, 0.4, (0.6, 2.2), 180.0,
          0.8, 1.2, (0.03, 0.06), 0.5, "normal", 0.7, True, 0.35)])
add("spawn_glow", "Teleport / spawn glow", "utility",
    [light((0.5, 0.75, 1.0), 3.5, 8.0, 0.55, (0, 1.0, 0)),
     flash((0.65, 0.85, 1.0), 2.2, 0.45, (0, 1.0, 0)),
     shock((0.5, 0.8, 1.0), 2.6, 0.55, 0.12, (0, 0.1, 0)),
     part("spark", (0.75, 0.9, 1.0), (0.3, 0.5, 1.0), 0.95, 26, 0.9, 0.4, (1.0, 3.5), 180.0,
          -1.2, 1.0, (0.03, 0.07), 0.5, "up", 0.7, True, 0.1)])
add("player_jet", "Player jump / jet burst", "utility",
    [light((0.55, 0.8, 1.0), 1.8, 5.0, 0.2, (0, 0.1, 0)),
     flash((0.7, 0.88, 1.0), 0.55, 0.16, (0, 0.05, 0), True),
     part("fire", (0.55, 0.8, 1.0), (0.2, 0.35, 1.0), 0.8, 10, 0.35, 0.3, (1.0, 3.5), 30.0,
          4.0, 2.0, (0.1, 0.26), 0.4, "up", 0.9, True, 0.05),
     shock((0.55, 0.8, 1.0), 1.1, 0.3, 0.16, (0, 0.05, 0))])
add("drone_hover", "Drone / janitor hover puff", "utility",
    [part("smoke", (0.3, 0.3, 0.32), (0.15, 0.15, 0.16), 0.22, 4, 0.7, 0.3, (0.3, 1.0), 70.0,
          0.4, 1.5, (0.1, 0.26), 2.4, "up", 0.6, False, 0.05),
     light((0.7, 0.85, 1.0), 1.2, 4.0, 0.25, (0, 0, 0))])

# Weapon -> muzzle / trail names (used by GdlVfx.weapon_muzzle / weapon_trail)
weapon_muzzle = {
    "blaster": "muzzle_pistol", "shotgun": "muzzle_shotgun", "machinegun": "muzzle_rifle",
    "mortar": "muzzle_shotgun", "electro": "muzzle_energy", "crylink": "muzzle_plasma",
    "vortex": "muzzle_beam", "hagar": "muzzle_shotgun", "devastator": "muzzle_shotgun",
    "arc": "muzzle_energy", "flac": "muzzle_shotgun", "seeker": "muzzle_rifle",
    "minelayer": "muzzle_rifle", "hlac": "muzzle_rifle", "fireball": "muzzle_flame",
    "hook": "muzzle_rifle", "porto": "muzzle_pistol", "rifle": "muzzle_rifle",
    "vaporizer": "muzzle_beam",
}
weapon_trail = {
    "devastator": "trail_rocket", "seeker": "trail_rocket", "hagar": "trail_smoke",
    "mortar": "trail_smoke", "minelayer": "trail_smoke", "electro": "trail_energy",
    "crylink": "trail_energy", "blaster": "trail_energy", "arc": "trail_energy",
    "fireball": "trail_rocket", "vortex": "trail_energy",
}
# Extra aliases for the legacy Xonotic preset names and common weapon words.
legacy_aliases = {
    "explosion": "explosion_rocket", "grenade_explode": "explosion_grenade",
    "hagar_explode": "explosion_hagar", "laser_impact": "impact_energy",
    "laser_muzzleflash": "muzzle_pistol", "shotgun_impact": "impact_pellet",
    "shotgun_muzzleflash": "muzzle_shotgun", "machinegun_impact": "impact_bullet",
    "uzi_muzzleflash": "muzzle_rifle", "electro_impact": "impact_electro",
    "electro_muzzleflash": "muzzle_energy", "crylink_impact": "impact_energy",
    "blood": "impact_blood",
}

data = {
    "meta": {
        "version": 1,
        "title": "GDL VFX library (Godot 4, data driven)",
        "source": "Inspired by Red Eclipse 2 config/fx/**/*.cfg (github.com/redeclipse/base, Zlib code license). "
                  "RE2 textures are not copied; all shapes are procedural shaders / runtime images.",
        "license": "GPL-3.0-or-later (this project); RE2 config attribution: Zlib",
        "built_by": "Tools/build_vfx_library.py",
        "units": "metres, seconds, RGB 0..1",
    },
    "quality_levels": ["low", "medium", "high"],
    "quality": {
        "low": {"particle_scale": 0.4, "max_active": 48, "decals": False, "lights": False, "shockwaves": False, "trails": False, "beams": True},
        "medium": {"particle_scale": 0.75, "max_active": 96, "decals": True, "lights": True, "shockwaves": True, "trails": True, "beams": True},
        "high": {"particle_scale": 1.0, "max_active": 160, "decals": True, "lights": True, "shockwaves": True, "trails": True, "beams": True},
    },
    "weapon_muzzle": weapon_muzzle,
    "weapon_trail": weapon_trail,
    "aliases": legacy_aliases,
    "effects": effects,
}
with open(os.path.join(ROOT, "data", "vfx_library.json"), "w", encoding="utf-8") as f:
    split = data.pop("effects", {})
    keys = list(split.keys())
    half = (len(keys) + 1) // 2
    for i, part in enumerate([keys[:half], keys[half:]], 1):
        with open("data/vfx_effects_%d.json" % i, "w", encoding="utf-8") as sf:
            json.dump({"effects": {k: split[k] for k in part}}, sf, separators=(",", ":"), ensure_ascii=False)
    data["effects"] = {}
    data["effects_split"] = ["res://data/vfx_effects_1.json", "res://data/vfx_effects_2.json"]
    json.dump(data, f, separators=(",", ":"), ensure_ascii=False)
print("effects:", len(effects), "aliases:", len(legacy_aliases))
