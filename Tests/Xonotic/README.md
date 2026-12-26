# Xonotic tests

The original Xonotic test files stay in `Tests/` (their paths are used in docs and logs):

- `Tests/run_tests.gd` — 208 checks: units/data, combat, movement, camera, projectiles, weapons, animation, AI, VFX/audio/HUD, networking, assets, integration, performance
- `Tests/check_scripts.gd` — compiles every GDScript in the project
- `Tests/check_assets.gd` — loads every extracted asset
- `Tests/last_run.log`, `Tests/test_stats.json`, `Tests/asset_audit.json`

New suites:

- `Tests/Shared/run_shared_tests.gd` — shared systems and extended systems (129 checks)
- `Tests/OperationSteelTide/run_ost_tests.gd` — OST package, adapter, manifests, demo (107 checks)
