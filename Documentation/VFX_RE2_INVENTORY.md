# Red Eclipse 2 VFX inventory (slim)

Scanned from `github.com/redeclipse/base` (`config/fx/**/*.cfg`; data live in the redeclipse submodules `particles`, `projectiles`, `decals`, `textures`, `weapons`, `actors`, `misc`). Engine repo = Red Eclipse 2 on Tesseract (fork of Xonotic/DarkPlaces lineage).

## Licenses

- Code, scripts and configs: **Zlib**.
- Media: **CC-BY-SA 4.0+ by default** (Red Eclipse content policy); particles readme: bullet/energy/scorch/blob/blood/fire public domain; smoke/explosion by RaZgRiZ (free with credit); entity/lightning/hint/mflare/sflare/spark by Quinton Reeves CC-BY-SA 3.0+; muzzle/plasma/spark by Luckystrike-Rx; snow/stain by Hirato.
- **No RE2 asset or C++ was copied into GDL.** Shapes are procedural (Godot shaders, GPUParticles3D, runtime decal masks). See `Licenses/RED_ECLIPSE_2.md`.

## Counts

| total | particle / visual | light | sound only | mapped to a Godot effect |
|---|---|---|---|---|
| 254 | 168 | 32 | 34 | 220 |

Machine-readable table: `data/re2_vfx_catalog.json` (`name`, `type`, `mapped_effect`). `GdlVfx.resolve_name()` accepts every RE2 name that maps to a Godot effect; `sound_only` entries have no visual.

## Godot effects used as targets

- `explosion_rocket` ← 9 RE2 definitions
- `explosion_grenade` ← 10 RE2 definitions
- `explosion_mine` ← 5 RE2 definitions
- `explosion_flak` ← 4 RE2 definitions
- `explosion_energy` ← 9 RE2 definitions
- `explosion_trident` ← 4 RE2 definitions
- `explosion_acid` ← 4 RE2 definitions
- `explosion_small` ← 11 RE2 definitions
- `muzzle_pistol` ← 2 RE2 definitions
- `muzzle_shotgun` ← 2 RE2 definitions
- `muzzle_rifle` ← 2 RE2 definitions
- `muzzle_energy` ← 2 RE2 definitions
- `muzzle_plasma` ← 2 RE2 definitions
- `impact_bullet` ← 8 RE2 definitions
- `impact_pellet` ← 5 RE2 definitions
- `impact_energy` ← 33 RE2 definitions
- `impact_electro` ← 2 RE2 definitions
- `impact_water` ← 5 RE2 definitions
- `impact_blood` ← 1 RE2 definitions
- `smoke_puff` ← 11 RE2 definitions
- `fire_burn` ← 7 RE2 definitions
- `trail_rocket` ← 4 RE2 definitions
- `trail_energy` ← 11 RE2 definitions
- `trail_smoke` ← 5 RE2 definitions
- `beam_laser` ← 14 RE2 definitions
- `light_flash` ← 27 RE2 definitions
- `pickup_sparkle` ← 6 RE2 definitions
- `player_jet` ← 7 RE2 definitions
- `drone_hover` ← 8 RE2 definitions

## All 254 definitions

| RE2 name | type | Godot effect |
|---|---|---|
| `FX_AFFINITY_BOMB` | PARTICLE | explosion_small |
| `FX_DRONE` | PARTICLE | drone_hover |
| `FX_DRONE_BOOST` | PARTICLE | drone_hover |
| `FX_DRONE_EVADE` | PARTICLE | drone_hover |
| `FX_DRONE_EVADE_SMOKE` | PARTICLE | smoke_puff |
| `FX_DRONE_EVADE_SOUND` | SOUND | sound_only |
| `FX_DRONE_HOVER` | SOUND | sound_only |
| `FX_DRONE_LOCK` | PARTICLE | drone_hover |
| `FX_DRONE_LOCK_SOUND` | SOUND | sound_only |
| `FX_DRONE_SOUND` | SOUND | sound_only |
| `FX_DRONE_SPOT` | PARTICLE | drone_hover |
| `FX_DRONE_SPOT_LIGHT` | LIGHT | drone_hover |
| `FX_DRONE_SPOT_SOUND` | SOUND | sound_only |
| `FX_ITEM_SPAWN` | PARTICLE | pickup_sparkle |
| `FX_ITEM_SPAWN_FLASH` | PARTICLE | pickup_sparkle |
| `FX_ITEM_SPAWN_LIGHT` | LIGHT | pickup_sparkle |
| `FX_ITEM_SPAWN_RING` | PARTICLE | pickup_sparkle |
| `FX_ITEM_SPAWN_SOUND` | SOUND | sound_only |
| `FX_JANITOR` | PARTICLE | drone_hover |
| `FX_JANITOR_BOOST` | PARTICLE | drone_hover |
| `FX_JANITOR_SOUND` | SOUND | sound_only |
| `FX_PLAYER_ENV_WATER` | PARTICLE | player_jet |
| `FX_PLAYER_EXTINGUISH` | PARTICLE | smoke_puff |
| `FX_PLAYER_EXTINGUISH_SOUND` | SOUND | sound_only |
| `FX_PLAYER_FLASHLIGHT_BEAM` | LIGHT | beam_laser |
| `FX_PLAYER_FLASHLIGHT_EMIT` | LIGHT | player_jet |
| `FX_PLAYER_FLASHLIGHT_PART` | PARTICLE | player_jet |
| `FX_PLAYER_FLASHLIGHT_SOURCE` | PARTICLE | player_jet |
| `FX_PLAYER_IMPULSE_ACTION_SOUND` | SOUND | sound_only |
| `FX_PLAYER_IMPULSE_JET` | PARTICLE | player_jet |
| `FX_PLAYER_IMPULSE_JET_BOOST` | PARTICLE | player_jet |
| `FX_PLAYER_IMPULSE_JET_SLIDE_SOUND` | SOUND | sound_only |
| `FX_PLAYER_IMPULSE_JET_SOUND` | SOUND | sound_only |
| `FX_PLAYER_IMPULSE_JET_TRAIL` | PARTICLE | trail_energy |
| `FX_PLAYER_IMPULSE_JET_TRAIL2` | PARTICLE | trail_energy |
| `FX_PLAYER_IMPULSE_SLIDE_SOUND` | SOUND | sound_only |
| `FX_PLAYER_IMPULSE_SOUND` | SOUND | sound_only |
| `FX_PLAYER_JUMP` | PARTICLE | player_jet |
| `FX_PLAYER_JUMP_SOUND` | SOUND | sound_only |
| `FX_PRIZE_OPEN` | PARTICLE | pickup_sparkle |
| `FX_PRIZE_OPEN_SOUND` | SOUND | sound_only |
| `FX_PRIZE_OPEN_VERT` | PARTICLE | pickup_sparkle |
| `FX_P_ACID_BOUNCE` | STAIN | explosion_acid |
| `FX_P_ACID_BOUNCE_SOUND` | SOUND | sound_only |
| `FX_P_ACID_BOUNCE_SPLASH` | PARTICLE | impact_water |
| `FX_P_ACID_HIT` | PARTICLE | explosion_acid |
| `FX_P_ACID_LIFE` | PARTICLE | explosion_acid |
| `FX_P_ACID_LIFE2` | PARTICLE | explosion_acid |
| `FX_P_AIRBLAST_DESTROY` | PARTICLE | smoke_puff |
| `FX_P_AIRBLAST_HIT` | PARTICLE | smoke_puff |
| `FX_P_AIRBLAST_HIT_HAZE` | PARTICLE | smoke_puff |
| `FX_P_AIRBLAST_HIT_PUFF` | PARTICLE | smoke_puff |
| `FX_P_AIRBLAST_HIT_SOUND` | SOUND | sound_only |
| `FX_P_AIRBLAST_LIFE` | PARTICLE | smoke_puff |
| `FX_P_AIRBLAST_LIFE_HAZE` | PARTICLE | smoke_puff |
| `FX_P_AIRBLAST_LIFE_WIND` | WIND | smoke_puff |
| `FX_P_BEAM_DESTROY` | PARTICLE | explosion_small |
| `FX_P_BEAM_DESTROY_DETAIL` | PARTICLE | explosion_small |
| `FX_P_BEAM_DESTROY_GLOWSTAIN` | STAIN | explosion_small |
| `FX_P_BEAM_DESTROY_SCORCH` | STAIN | explosion_small |
| `FX_P_BEAM_HIT` | PARTICLE | beam_laser |
| `FX_P_BEAM_HIT_GLOW` | PARTICLE | beam_laser |
| `FX_P_BEAM_HIT_LIGHT` | LIGHT | light_flash |
| `FX_P_BEAM_LIFE` | PARTICLE | beam_laser |
| `FX_P_BEAM_LIFE_DETAIL` | PARTICLE | beam_laser |
| `FX_P_BEAM_LIFE_INNER_BEAM` | PARTICLE | beam_laser |
| `FX_P_BLOB_BOUNCE` | STAIN | impact_energy |
| `FX_P_BLOB_BOUNCE_SOUND` | SOUND | sound_only |
| `FX_P_BLOB_DESTROY` | PARTICLE | explosion_small |
| `FX_P_BLOB_DESTROY_SOUND` | SOUND | sound_only |
| `FX_P_BLOB_LIFE` | PARTICLE | impact_energy |
| `FX_P_BLOB_LIFE2` | PARTICLE | impact_energy |
| `FX_P_BLOB_LIFE3` | PARTICLE | impact_energy |
| `FX_P_BULLET_BOUNCE` | STAIN | impact_bullet |
| `FX_P_BULLET_BOUNCE_SPLASH` | PARTICLE | impact_water |
| `FX_P_BULLET_DESTROY` | STAIN | explosion_small |
| `FX_P_BULLET_DESTROY_SPARK` | PARTICLE | explosion_small |
| `FX_P_BULLET_HIT` | PARTICLE | impact_bullet |
| `FX_P_BULLET_HIT_GLOW` | PARTICLE | impact_bullet |
| `FX_P_BULLET_LIFE` | PARTICLE | impact_bullet |
| `FX_P_CASING_BOUNCE` | SOUND | sound_only |
| `FX_P_CASING_LIFE` | PARTICLE | impact_bullet |
| `FX_P_DEBRIS_BOUNCE` | SOUND | sound_only |
| `FX_P_DEBRIS_LIFE` | PARTICLE | trail_smoke |
| `FX_P_DEBRIS_LIFE_SMOKE` | PARTICLE | trail_smoke |
| `FX_P_ENERGY_DESTROY` | PARTICLE | explosion_energy |
| `FX_P_ENERGY_DESTROY_GLOWSTAIN` | STAIN | explosion_energy |
| `FX_P_ENERGY_DESTROY_SCORCH` | STAIN | explosion_energy |
| `FX_P_ENERGY_HIT` | PARTICLE | impact_energy |
| `FX_P_ENERGY_HIT_GLOW` | PARTICLE | impact_energy |
| `FX_P_ENERGY_HIT_LIGHT` | LIGHT | light_flash |
| `FX_P_ENERGY_LIFE` | PARTICLE | impact_energy |
| `FX_P_ENERGY_LIFE_MIDDLE` | PARTICLE | impact_energy |
| `FX_P_FLAK_DESTROY` | PARTICLE | explosion_flak |
| `FX_P_FLAK_DESTROY_GLOW` | PARTICLE | explosion_flak |
| `FX_P_FLAK_DESTROY_LIGHT` | LIGHT | light_flash |
| `FX_P_FLAK_DESTROY_SMOKE` | PARTICLE | explosion_flak |
| `FX_P_FLAK_DESTROY_SOUND` | SOUND | sound_only |
| `FX_P_FLAK_DESTROY_SPARKS` | PARTICLE | explosion_flak |
| `FX_P_FLAK_LIFE` | PARTICLE | trail_energy |
| `FX_P_FLAK_LIFE_GLOW` | PARTICLE | trail_energy |
| `FX_P_FLAK_LIFE_GLOW2` | PARTICLE | trail_energy |
| `FX_P_FLAK_LIFE_LIGHT` | LIGHT | light_flash |
| `FX_P_FLAK_LIFE_SMOKE` | PARTICLE | trail_energy |
| `FX_P_FLAK_LIFE_TRAIL` | PARTICLE | trail_energy |
| `FX_P_FLAME_DESTROY` | STAIN | explosion_small |
| `FX_P_FLAME_LIFE` | PARTICLE | fire_burn |
| `FX_P_FLAME_LIFE_GLOW` | PARTICLE | fire_burn |
| `FX_P_FLAME_LIFE_HAZE` | PARTICLE | fire_burn |
| `FX_P_FLAME_LIFE_LIGHT` | LIGHT | light_flash |
| `FX_P_GIB_BOUNCE` | SOUND | sound_only |
| `FX_P_GIB_LIFE` | PARTICLE | impact_blood |
| `FX_P_GRENADE_BOUNCE` | SOUND | sound_only |
| `FX_P_GRENADE_DESTROY` | PARTICLE | explosion_grenade |
| `FX_P_GRENADE_DESTROY_AFTERFLASH` | PARTICLE | explosion_grenade |
| `FX_P_GRENADE_DESTROY_DETAIL` | PARTICLE | explosion_grenade |
| `FX_P_GRENADE_DESTROY_FLAMES` | PARTICLE | explosion_grenade |
| `FX_P_GRENADE_DESTROY_GLOW` | PARTICLE | explosion_grenade |
| `FX_P_GRENADE_DESTROY_HAZE` | PARTICLE | explosion_grenade |
| `FX_P_GRENADE_DESTROY_LIGHT` | LIGHT | light_flash |
| `FX_P_GRENADE_DESTROY_SCORCH` | STAIN | explosion_grenade |
| `FX_P_GRENADE_DESTROY_SMOKE` | PARTICLE | explosion_grenade |
| `FX_P_GRENADE_DESTROY_SOUND` | SOUND | sound_only |
| `FX_P_GRENADE_DESTROY_SPARKS` | PARTICLE | explosion_grenade |
| `FX_P_GRENADE_DESTROY_WIND` | WIND | explosion_grenade |
| `FX_P_GRENADE_LIFE` | PARTICLE | trail_smoke |
| `FX_P_GRENADE_LIFE_BEEP` | SOUND | sound_only |
| `FX_P_GRENADE_LIFE_LIGHT` | LIGHT | light_flash |
| `FX_P_MINE_DESTROY` | PARTICLE | explosion_mine |
| `FX_P_MINE_DESTROY_AFTERFLASH` | PARTICLE | explosion_mine |
| `FX_P_MINE_DESTROY_DETAIL` | PARTICLE | explosion_mine |
| `FX_P_MINE_DESTROY_LIGHT` | LIGHT | light_flash |
| `FX_P_MINE_DESTROY_SCORCH` | STAIN | explosion_mine |
| `FX_P_MINE_DESTROY_SOUND` | SOUND | sound_only |
| `FX_P_MINE_DESTROY_SPARKS` | PARTICLE | explosion_mine |
| `FX_P_MINE_LIFE` | SOUND | sound_only |
| `FX_P_MINE_TRIPWIRE` | PARTICLE | impact_energy |
| `FX_P_PELLET_BOUNCE` | STAIN | impact_pellet |
| `FX_P_PELLET_BOUNCE_SPLASH` | PARTICLE | impact_water |
| `FX_P_PELLET_DESTROY` | STAIN | explosion_small |
| `FX_P_PELLET_DESTROY_SPARK` | PARTICLE | explosion_small |
| `FX_P_PELLET_HIT` | PARTICLE | impact_pellet |
| `FX_P_PELLET_HIT_GLOW` | PARTICLE | impact_pellet |
| `FX_P_PELLET_LIFE` | PARTICLE | impact_pellet |
| `FX_P_PELLET_LIFE_TIP` | PARTICLE | impact_pellet |
| `FX_P_PLASMA_DESTROY` | PARTICLE | explosion_energy |
| `FX_P_PLASMA_DESTROY_2` | PARTICLE | explosion_energy |
| `FX_P_PLASMA_DESTROY_GLOWSTAIN` | STAIN | explosion_energy |
| `FX_P_PLASMA_DESTROY_LIGHT` | LIGHT | light_flash |
| `FX_P_PLASMA_DESTROY_SCORCH` | STAIN | explosion_energy |
| `FX_P_PLASMA_LIFE` | PARTICLE | impact_energy |
| `FX_P_PLASMA_LIFE_GLOW` | PARTICLE | impact_energy |
| `FX_P_PLASMA_LIFE_LIGHT` | LIGHT | light_flash |
| `FX_P_PLASMA_LIFE_TRAIL` | PARTICLE | impact_energy |
| `FX_P_ROCKET_DESTROY` | PARTICLE | explosion_rocket |
| `FX_P_ROCKET_DESTROY_AFTERFLASH` | PARTICLE | explosion_rocket |
| `FX_P_ROCKET_DESTROY_DETAIL` | PARTICLE | explosion_rocket |
| `FX_P_ROCKET_DESTROY_FLAMES` | PARTICLE | explosion_rocket |
| `FX_P_ROCKET_DESTROY_GLOW` | PARTICLE | explosion_rocket |
| `FX_P_ROCKET_DESTROY_LIGHT` | LIGHT | light_flash |
| `FX_P_ROCKET_DESTROY_SCORCH` | STAIN | explosion_rocket |
| `FX_P_ROCKET_DESTROY_SMOKE` | PARTICLE | explosion_rocket |
| `FX_P_ROCKET_DESTROY_SOUND` | SOUND | sound_only |
| `FX_P_ROCKET_DESTROY_SPARKS` | PARTICLE | explosion_rocket |
| `FX_P_ROCKET_DESTROY_WIND` | WIND | explosion_rocket |
| `FX_P_ROCKET_LIFE` | PARTICLE | trail_rocket |
| `FX_P_ROCKET_LIFE_GLOW` | PARTICLE | trail_rocket |
| `FX_P_ROCKET_LIFE_LIGHT` | LIGHT | light_flash |
| `FX_P_ROCKET_LIFE_SMOKE` | PARTICLE | trail_rocket |
| `FX_P_ROCKET_LIFE_SOUND` | SOUND | sound_only |
| `FX_P_ROCKET_LIFE_TRAIL` | PARTICLE | trail_rocket |
| `FX_P_SHRAPNEL_LIFE` | PARTICLE | impact_bullet |
| `FX_P_SHRAPNEL_LIFE_SMOKE` | PARTICLE | impact_bullet |
| `FX_P_SHRAPNEL_TRAIL` | PARTICLE | impact_bullet |
| `FX_P_TRIDENT_DESTROY` | PARTICLE | explosion_trident |
| `FX_P_TRIDENT_DESTROY_ARCS` | PARTICLE | explosion_trident |
| `FX_P_TRIDENT_DESTROY_GLOWSTAIN` | STAIN | explosion_trident |
| `FX_P_TRIDENT_DESTROY_LIGHT` | LIGHT | light_flash |
| `FX_P_TRIDENT_DESTROY_SOUND` | SOUND | sound_only |
| `FX_P_TRIDENT_DESTROY_ZAP` | PARTICLE | explosion_trident |
| `FX_P_TRIDENT_HIT` | PARTICLE | impact_electro |
| `FX_P_TRIDENT_HIT_ARCS` | PARTICLE | impact_electro |
| `FX_P_TRIDENT_HIT_LIGHT` | LIGHT | light_flash |
| `FX_P_TRIDENT_LIFE` | PARTICLE | trail_energy |
| `FX_P_TRIDENT_LIFE_BUZZ` | PARTICLE | trail_energy |
| `FX_P_TRIDENT_LIFE_CRACKLE` | PARTICLE | trail_energy |
| `FX_P_TRIDENT_LIFE_LIGHT` | LIGHT | light_flash |
| `FX_P_TRIDENT_LIFE_ZAP` | PARTICLE | trail_energy |
| `FX_P_VORTEX_DESTROY` | PARTICLE | explosion_energy |
| `FX_P_VORTEX_DESTROY_GLOW` | PARTICLE | explosion_energy |
| `FX_P_VORTEX_LIFE` | PARTICLE | impact_energy |
| `FX_P_VORTEX_LIFE_GLOW` | PARTICLE | impact_energy |
| `FX_P_VORTEX_LIFE_GLOW2` | PARTICLE | impact_energy |
| `FX_P_VORTEX_LIFE_HAZE` | PARTICLE | impact_energy |
| `FX_P_VORTEX_LIFE_LIGHT` | LIGHT | light_flash |
| `FX_P_VORTEX_LIFE_LIGHTNING` | PARTICLE | impact_energy |
| `FX_P_VORTEX_LIFE_SOUND` | SOUND | sound_only |
| `FX_P_VORTEX_LIFE_SPARKS` | PARTICLE | impact_energy |
| `FX_ROLLER` | SOUND | sound_only |
| `FX_ROLLER_ARMED` | PARTICLE | trail_smoke |
| `FX_ROLLER_ARMED_BEEP` | SOUND | sound_only |
| `FX_ROLLER_ARMED_LIGHT` | LIGHT | trail_smoke |
| `FX_W_AIRBLAST` | PARTICLE | smoke_puff |
| `FX_W_AIRBLAST_HINT` | PARTICLE | smoke_puff |
| `FX_W_BEAM1` | PARTICLE | beam_laser |
| `FX_W_BEAM1_BEAM` | PARTICLE | beam_laser |
| `FX_W_BEAM1_BUZZ` | PARTICLE | beam_laser |
| `FX_W_BEAM1_GLOW` | PARTICLE | beam_laser |
| `FX_W_BEAM1_LIGHT` | LIGHT | light_flash |
| `FX_W_BEAM2` | PARTICLE | beam_laser |
| `FX_W_BEAM2_BEAM` | PARTICLE | beam_laser |
| `FX_W_BEAM2_BUZZ` | PARTICLE | beam_laser |
| `FX_W_BEAM2_GLOW` | PARTICLE | beam_laser |
| `FX_W_BEAM2_LIGHT` | LIGHT | light_flash |
| `FX_W_ENERGY1` | PARTICLE | impact_energy |
| `FX_W_ENERGY1_LIGHT` | LIGHT | light_flash |
| `FX_W_ENERGY1_SPARK` | PARTICLE | impact_energy |
| `FX_W_ENERGY2` | PARTICLE | impact_energy |
| `FX_W_ENERGY2_LIGHT` | LIGHT | light_flash |
| `FX_W_ENERGY2_SPARK` | PARTICLE | impact_energy |
| `FX_W_ENERGY_P` | PARTICLE | impact_energy |
| `FX_W_FLAME` | PARTICLE | fire_burn |
| `FX_W_FLAME_FLAME_END` | PARTICLE | fire_burn |
| `FX_W_FLAME_SMOKE` | PARTICLE | fire_burn |
| `FX_W_FLAME_TRAIL` | PARTICLE | fire_burn |
| `FX_W_MUZZLE1` | PARTICLE | muzzle_pistol |
| `FX_W_MUZZLE1_LIGHT` | LIGHT | light_flash |
| `FX_W_MUZZLE1_SMOKE` | PARTICLE | muzzle_pistol |
| `FX_W_MUZZLE2` | PARTICLE | muzzle_shotgun |
| `FX_W_MUZZLE2_LIGHT` | LIGHT | light_flash |
| `FX_W_MUZZLE2_SMOKE` | PARTICLE | muzzle_shotgun |
| `FX_W_MUZZLE3` | PARTICLE | muzzle_rifle |
| `FX_W_MUZZLE3_LIGHT` | LIGHT | light_flash |
| `FX_W_MUZZLE3_SMOKE` | PARTICLE | muzzle_rifle |
| `FX_W_MUZZLE4` | PARTICLE | muzzle_energy |
| `FX_W_MUZZLE4_LIGHT` | LIGHT | light_flash |
| `FX_W_MUZZLE4_SMOKE` | PARTICLE | muzzle_energy |
| `FX_W_MUZZLE5` | PARTICLE | muzzle_plasma |
| `FX_W_MUZZLE5_LIGHT` | LIGHT | light_flash |
| `FX_W_MUZZLE5_SMOKE` | PARTICLE | muzzle_plasma |
| `FX_W_PLASMA1` | PARTICLE | impact_energy |
| `FX_W_PLASMA1_GLOW` | PARTICLE | impact_energy |
| `FX_W_PLASMA1_LIGHT` | LIGHT | light_flash |
| `FX_W_PLASMA_P` | PARTICLE | impact_energy |
| `FX_W_PLASMA_P_BUZZ` | PARTICLE | impact_energy |
| `FX_W_PLASMA_P_ENERGY` | PARTICLE | impact_energy |
| `FX_W_PLASMA_P_HAZE` | PARTICLE | impact_energy |
| `FX_W_PLASMA_P_LIGHT` | LIGHT | light_flash |
| `FX_W_PLASMA_P_SPARKS` | PARTICLE | impact_energy |
| `FX_W_SPLASH1` | PARTICLE | impact_water |
| `FX_W_SPLASH2` | PARTICLE | impact_water |
| `FX_W_TRIDENT_P` | PARTICLE | impact_energy |
| `FX_W_TRIDENT_P_ARCS` | PARTICLE | impact_energy |
| `FX_W_TRIDENT_P_ZAP` | PARTICLE | impact_energy |
