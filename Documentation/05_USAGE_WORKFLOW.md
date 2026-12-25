# 05 — How to build a new Godot 4 game with this library

This is the fixed workflow to follow whenever a new game is requested ("use the library first,
build from scratch only what is missing").

## Step 1 — Analyse the specification

List the game's systems and map each one to a library package using `catalog.json`
(`components[].category` / `summary` / `tags`):

| Need | Look for |
|---|---|
| first/third-person moving character, camera | `movement`, `camera`, `player` |
| shooting, melee, projectiles, explosions | `weapon_system`, `projectile`, `weapons.json` |
| health, damage, armor, respawn | `combatant`, `damage_info` |
| enemy behaviour | `bot_brain`, `ai_graph` |
| animations, character model | `animation`, `player_erebus.glb` |
| effects, sound, interface | `vfx`, `audio`, `hud` |
| multiplayer | `net` |
| units/coordinates | `units`, `adapter` |

## Step 2 — Reuse

1. Copy the package folders you need into the new project (keep their folder names so the `res://`
   paths in `data/*.json` and the helper constants remain valid), or copy the whole library and add
   the new game next to `Examples/`.
2. Run `godot --headless --path NewGame --import` once.
3. Call `GdlXonoticAdapter.register_input_map()` if the game uses the `gdl_*` input actions.
4. Follow `godot.usage` in `catalog.json` for each chosen component (short examples are in
   `Examples/demo_arena/demo_arena.gd`, which wires every system together).

## Step 3 — Build only what is missing

Write new systems in the new project first. When a new component is generic (not specific to that
game), move it into the library after it passes tests.

## Step 4 — Test

- Run the library suite inside the new project (`Tests/run_tests.gd`) to confirm nothing regressed.
- Add game-specific checks: a `run_automated(seconds)` method on the game's main scene, as
  `demo_arena.gd` does, that plays a round headless and returns numbers (shots, hits, effects,
  deaths, orphans, frame cost).
- Never call a system finished without a passing check or a human-verified visual test.

## Step 5 — Add new components back to the library

1. Put code/data/assets in the right folder, keep provenance and license in the file header or
   entry (Xonotic GPL-3.0-or-later, or the new component's own license).
2. Add a `catalog.json` entry (name, function, how it works, files, dependencies, source, import,
   usage, test result, readiness) — `Tools/make_catalog.py` regenerates the file.
3. Add rows to `MASTER_INDEX.md` and the test report, commit with a structured message.

## Step 6 — "Build me a game X" checklist

1. Read the spec, write the system list.
2. Search `catalog.json`; list the components reused and the gaps.
3. Copy/assemble the reused packages into the project, wire them.
4. Implement only the gaps.
5. Keep the original quality: real models, textures, animations, sounds, real physics numbers.
6. Run the tests, make the game playable, fix real failures.
7. Add new general components to the library with docs and tests.
8. Report: what was reused, what was new, what was tested, what was not.

## Minimal code examples

```gdscript
# 1) Move a body
var body := GdlPlayerMovement.new()
body.params = GdlMoveParams.xonotic()
add_child(body)
body.set_move_input(Vector3(0, 0, -1), Input.is_action_pressed("gdl_jump"), false)

# 2) A full player with camera, weapons, model and animations
var p := GdlPlayer.new()
p.team = 0
add_child(p)            # human control is on by default; camera becomes current

# 3) A bot (the brain drives the player and acquires the enemy itself)
var bot := GdlBotBrain.new()
add_child(bot)
bot.setup(enemy_player, graph)

# 4) Effects and sound
var vfx := GdlVfx.new(); add_child(vfx)
vfx.explode(pos, 3.0)                                    # procedural explosion
vfx.play_preset("laser_impact", pos, Vector3.UP)         # preset from data/effects.json
var audio := GdlAudioManager.new(); add_child(audio)
audio.play_at("weapons/rocket_fire.ogg", pos)

# 5) HUD
var hud := GdlHud.new(); add_child(hud); hud.bind(p)

# 6) Networking (client and server call the same GdlNetMovement functions)
var cmd := net.make_command(dt, wish, jump, crouch, yaw, pitch)
net.predict(client_body, cmd)
var snap := GdlNetMovement.server_step(server_body, cmd)
net.reconcile(client_body, snap)
```
