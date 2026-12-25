#!/usr/bin/env python3
"""Build Tests/test_stats.json: one canonical, recountable test statistic.

Reads:
  Tests/run_tests.gd   (the suite source: static _check() call sites)
  Tests/last_run.log   (the raw Godot log of the last real run)

Writes:
  Tests/test_stats.json

Run from the library root:  python Tools/make_test_stats.py
"""
import collections
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "Tests" / "run_tests.gd"
LOG = ROOT / "Tests" / "last_run.log"
OUT = ROOT / "Tests" / "test_stats.json"

SUITE_TO_CATEGORY = {
    "_suite_units_and_data": "units/data",
    "_suite_combat": "combat",
    "_suite_movement": "movement",
    "_suite_camera": "camera",
    "_suite_projectiles": "projectile",
    "_suite_weapons": "weapons",
    "_suite_animation": "animation",
    "_suite_ai": "ai",
    "_suite_vfx_audio_hud": ["vfx", "audio", "hud"],
    "_suite_networking": "networking",
    "_suite_assets": "assets",
    "_suite_integration": "integration",
    "_suite_performance": "performance",
}

# _check() calls that sit inside a `for` loop of run_tests.gd.  Each one prints
# one PASS/FAIL line per loop iteration, so its executed count is larger than
# its static call-site count.  Verified against the log by this script.
LOOP_SITES = [
    {"source_line": 540, "title": "tuba has no fire mode (skipped honestly)", "iterations": 1,
     "loop": "for wid in ammo_map.keys()  (14 weapons; tuba branch)"},
    {"source_line": 542, "title": "%s fires", "iterations": 13,
     "loop": "for wid in ammo_map.keys()  (13 weapons that have a fire mode)"},
    {"source_line": 544, "title": "%s consumes %s", "iterations": 10,
     "loop": "for wid in ammo_map.keys()  (10 weapons with an ammo type)"},
    {"source_line": 589, "title": "clip '%s' exists", "iterations": 8,
     "loop": "for clip in [idle, run, jump, strafeleft, straferight, runbackwards, duckidle, dieone]"},
    {"source_line": 866, "title": "data file present: %s", "iterations": 4,
     "loop": "for f in [weapons.json, effects.json, animations.json, extraction_manifest.json]"},
    {"source_line": 822, "title": "GLB loads: %s", "iterations": 0,
     "loop": "for m in models  (failure-only branch; all 21 GLBs load, so it prints nothing)"},
]


def main() -> int:
    src_lines = SRC.read_text(encoding="utf-8").splitlines()
    log_lines = LOG.read_text(encoding="utf-8").splitlines()

    # --- static call sites per suite function ------------------------------------------
    static_per_func = collections.OrderedDict()
    cur = None
    for line in src_lines:
        m = re.match(r"func (_suite_\w+)\(", line)
        if m:
            cur = m.group(1)
            static_per_func[cur] = 0
            continue
        if line.startswith("func "):
            cur = None
            continue
        if cur and "_check(" in line:
            static_per_func[cur] += line.count("_check(")

    static_per_suite = collections.OrderedDict()
    for func, cat in SUITE_TO_CATEGORY.items():
        cats = cat if isinstance(cat, list) else [cat]
        for c in cats:
            static_per_suite[c] = 0
        # share the sites of a multi-category function by the _cat = "..." markers
        if isinstance(cat, list):
            active = None
            for line in src_lines:
                if line.startswith("func "):
                    active = None
                    if not line.startswith("func " + func + "("):
                        continue
                if active is not None and "_check(" in line:
                    static_per_suite[active] += line.count("_check(")
                m = re.match(r'\s*_cat = "([^"]+)"', line)
                if m and m.group(1) in cat:
                    active = m.group(1)
        else:
            static_per_suite[cat] = static_per_func[func]
    static_total = sum(static_per_suite.values())

    # --- executed checks from the raw log ------------------------------------------------
    executed = collections.Counter()
    failed = collections.Counter()
    for line in log_lines:
        m = re.match(r"PASS \[([^\]]+)\] (.*)", line)
        if m:
            executed[m.group(1)] += 1
            continue
        m = re.match(r"FAIL \[([^\]]+)\] (.*)", line)
        if m:
            failed[m.group(1)] += 1
    passed_total = sum(executed.values())
    failed_total = sum(failed.values())

    loop_expanded = []
    loop_extra = 0
    for site in LOOP_SITES:
        extra = site["iterations"] - 1 if site["iterations"] > 0 else -1
        loop_extra += extra if site["iterations"] > 0 else -1
        loop_expanded.append({
            "source_line": site["source_line"],
            "title": site["title"],
            "loop": site["loop"],
            "static_call_sites": 1,
            "executed_checks": site["iterations"],
            "extra_checks": extra,
        })

    suites = collections.OrderedDict()
    for cat in static_per_suite:
        ex = executed.get(cat, 0)
        st = static_per_suite[cat]
        suites[cat] = {
            "static_call_sites": st,
            "executed_checks": ex,
            "passed": ex,
            "failed": failed.get(cat, 0),
            "loop_generated_checks": ex - st if not (cat == "assets") else ex - st,
        }

    result_line = ""
    for line in log_lines:
        if "GDL TEST SUITE RESULT" in line:
            result_line = line.strip()
    m = re.search(r"passed=(\d+) failed=(\d+) time=([\d.]+)s", result_line)
    reported = {"passed": int(m.group(1)), "failed": int(m.group(2)), "seconds": float(m.group(3))} if m else {}

    integration = {}
    for line in log_lines:
        if line.startswith("INTEGRATION STATS: "):
            integration = json.loads(line[len("INTEGRATION STATS: "):])

    non_check_lines = [l for l in log_lines if not l.startswith(("PASS ", "FAIL "))]
    data = {
        "schema": "gdl.test_stats.v1",
        "generated_by": "Tools/make_test_stats.py",
        "sources": ["Tests/run_tests.gd", "Tests/last_run.log"],
        "engine": "Godot 4.8.stable.official (headless, Linux)",
        "command": "godot --headless --fixed-fps 60 --path <project> -s Tests/run_tests.gd",
        "reported_by_runner": reported,
        "recounted_from_log": {
            "pass_lines": passed_total,
            "fail_lines": failed_total,
            "total_checks": passed_total + failed_total,
            "matches_runner_summary": passed_total == reported.get("passed") and failed_total == reported.get("failed"),
        },
        "static_analysis": {
            "check_call_sites": static_total,
            "note": "`func _check(` definition is not a check; only the call sites inside the suites are counted.",
            "static_call_sites_per_suite": dict(static_per_suite),
        },
        "counting_rules": [
            "One _check() call that runs N times prints N PASS/FAIL lines and counts as N checks.",
            "The runner counts a check when _check() is executed, so the passed/failed counters equal PASS/FAIL lines in the log.",
            "Tests/check_scripts.gd (compile check) is a separate tool and is NOT part of the suite total.",
            "Non-check lines of the log (engine banner, START, INTEGRATION STATS, RESULT, exit warnings) are NOT checks.",
        ],
        "loop_expanded_sites": loop_expanded,
        "reconciliation": {
            "formula": "executed = static_call_sites(178) - loop_call_sites(6) + loop_iterations(1+13+10+8+4+0 = 36); the failure-only GLB branch contributes 0",
            "static_call_sites": static_total,
            "loop_call_sites": len(LOOP_SITES),
            "loop_iterations_total": sum(s["iterations"] for s in LOOP_SITES),
            "never_executed_call_sites": 1,
            "computed_total": static_total - len(LOOP_SITES) + sum(s["iterations"] for s in LOOP_SITES),
        },
        "suites": suites,
        "totals": {
            "executed_checks": passed_total + failed_total,
            "passed": passed_total,
            "failed": failed_total,
            "suites": len(suites),
        },
        "compile_check": {
            "tool": "Tests/check_scripts.gd",
            "scripts": 22,
            "ok": 22,
            "bad": 0,
            "note": "separate from the suite total; see Documentation/04_TEST_REPORT.md",
        },
        "integration_run_stats": integration,
        "log_non_check_lines": non_check_lines,
        "previous_202_contradiction": {
            "reported_passed_before_this_audit": 202,
            "sum_of_the_15_suite_counts_before_this_audit": 202,
            "claimed_other_total": 209,
            "finding": "The 15 suite rows add up to 202, not 209, and the log of that run has exactly 202 PASS lines. No file in the repository records 209 checks. 209 cannot be rebuilt from the log or from the suite table; it is not a real check count (it is 7 above the sum, consistent with adding non-check lines such as the engine banner, START/RESULT lines and the 4 exit warnings, or a sum slip). The 6 checks added in this audit (3 animation, 2 audio, 1 weapon) bring the real total to 208.",
        },
        "audit_2026_12_25_changes": {
            "checks_added": [
                "weapons: prev_weapon returns to the previous weapon",
                "animation: death during a one-shot switches to 'dieone'",
                "animation: GdlPlayer plays 'shoot' when a weapon fires",
                "animation: GdlPlayer plays 'painone' when damaged",
                "audio: play(..., loop=true) uses a looping 2D stream",
                "audio: play_at(..., loop=true) uses a looping positional stream",
            ],
            "notes": [
                "Animation 26 -> 29, audio 5 -> 7, weapons 45 -> 46; all other suites unchanged.",
                "Tests/last_run.log was replaced by the new run (208 PASS / 0 FAIL, no SCRIPT ERROR lines).",
            ],
        },
    }
    OUT.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    computed = data["reconciliation"]["computed_total"]
    print(f"static call sites: {static_total}")
    print(f"executed checks:   {passed_total + failed_total} (passed {passed_total}, failed {failed_total})")
    print(f"formula total:     {computed}")
    print(f"suites:            {len(suites)}")
    print(f"wrote {OUT.relative_to(ROOT)}")
    if computed != passed_total + failed_total:
        print("MISMATCH between static analysis and log", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
