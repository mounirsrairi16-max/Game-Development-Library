#!/usr/bin/env python3
"""Check that Games/OperationSteelTide/Data/*.json still matches the upstream
Operation Steel Tide source (C# files) at the pinned commit.

    python3 Tools/ost_verify_sources.py --ost ../OST

No second checkout is modified. Exit code 0 = every transcribed value was found
in the upstream file.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "Games" / "OperationSteelTide" / "Data"
COMMIT = "d6a33b932e00fb9016dea407eca3f909aeaf2dcb"


def load(name):
    return json.loads((DATA / name).read_text(encoding="utf-8"))


def num(x):
    return ("%g" % float(x))


def main() -> int:
    args = sys.argv[1:]
    if "--ost" not in args:
        print("usage: ost_verify_sources.py --ost <operation-steel-tide checkout>")
        return 2
    ost = Path(args[args.index("--ost") + 1]).resolve()
    problems = []
    checks = 0

    def need(text, token, where):
        nonlocal checks
        checks += 1
        if token not in text:
            problems.append("%s: missing %r" % (where, token))

    def need_number(text, field, value, where):
        """Compare a C# numeric literal (for example `Recoil = 1.0f,`) by value."""
        nonlocal checks
        checks += 1
        found = re.findall(r"%s = (-?[0-9.]+)f?(?=[,};\s]|$)" % re.escape(field), text)
        if not any(abs(float(f) - float(value)) < 1e-6 for f in found):
            problems.append("%s: %s = %s not found in %s" % (where, field, value, sorted(set(found))[:6]))

    head = subprocess.run(["git", "-C", str(ost), "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
    checks += 1
    if head != COMMIT:
        problems.append("upstream checkout is at %s, manifest pins %s" % (head, COMMIT))

    weapon_cs = (ost / "csharp" / "WeaponSystem.cs").read_text(encoding="utf-8")
    weapons = load("weapons.json")
    for pid, w in weapons["platforms"].items():
        need(weapon_cs, "WeaponPlatform.%s] = new WeaponDefinition" % w["platform"], "weapons/" + pid)
        need(weapon_cs, 'Name = "%s"' % w["name"], "weapons/" + pid)
        need(weapon_cs, "Damage = %s," % num(w["damage"]), "weapons/" + pid)
        need(weapon_cs, "EffectiveRange = %s," % num(w["effective_range"]), "weapons/" + pid)
        need(weapon_cs, "Recoil = %s," % (int(w["recoil"]) if float(w["recoil"]).is_integer() and float(w["recoil"]) < 2 else ("%.2ff" % w["recoil"]).rstrip("0").replace(".f", "f")), "weapons/" + pid) if False else need_number(weapon_cs, "Recoil", w["recoil"], "weapons/" + pid)
        need_number(weapon_cs, "Handling", w["handling"], "weapons/" + pid)
        need_number(weapon_cs, "FireInterval", w["fire_interval"], "weapons/" + pid)
        need(weapon_cs, "MagazineSize = %d," % int(w["magazine_size"]), "weapons/" + pid)
        need_number(weapon_cs, "SoundRadius", w["sound_radius"], "weapons/" + pid)
        if not w["automatic"]:
            need(weapon_cs, "SupportsAutomatic = false", "weapons/" + pid)
    for aid, a in weapons["attachments"].items():
        m = re.search(r'Part\("%s", "([^"]+)"' % re.escape(aid), weapon_cs)
        checks += 1
        if not m or m.group(1) != a["name"]:
            problems.append("attachments/%s: Part(...) name not found" % aid)
            continue
        line = weapon_cs[m.start():weapon_cs.find("),", m.start()) + 2]
        if a["damage_add"]:
            need(line, "damage: %s" % num(a["damage_add"]), "attachments/" + aid)
        if a["range_add"]:
            need(line, "range: %s" % num(a["range_add"]), "attachments/" + aid)
        if a["recoil_multiplier"] != 1.0:
            need(line, "recoil: %sf" % a["recoil_multiplier"], "attachments/" + aid)
        if a["handling_add"]:
            need(line, "handling: %sf" % a["handling_add"], "attachments/" + aid)
        if a["magazine_add"]:
            need(line, "magazine: %d" % a["magazine_add"], "attachments/" + aid)
        if a["sound_multiplier"] != 1.0:
            need(line, "sound: %sf" % a["sound_multiplier"], "attachments/" + aid)
        if a["visual_scale"] != 1.0:
            need(line, "visual: %sf" % a["visual_scale"], "attachments/" + aid)

    prog_cs = (ost / "csharp" / "OperatorProgression.cs").read_text(encoding="utf-8")
    prog = load("progression.json")
    need(prog_cs, "StartingCredits = %d" % prog["profile"]["starting_credits"], "progression")
    rep = prog["reputation"]
    need(prog_cs, "MaxLevel = %d" % rep["max_level"], "progression")
    need(prog_cs, "%d * Math.Max(0, level - 1) * Math.Max(0, level - 1)" % rep["curve"]["factor"], "progression")
    for k, field in (("smoke_grenade_level", "SmokeGrenadePerkLevel"), ("reserve_ammo_level", "ReserveAmmoPerkLevel"),
                     ("armor_plate_level", "ArmorPlatePerkLevel"), ("reserve_ammo_bonus", "ReserveAmmoBonus")):
        need(prog_cs, "%s = %d" % (field, rep["perks"][k]), "progression")
    dep = prog["deployment"]
    for offer in dep["weapons"]:
        token = 'new DeploymentWeaponOffer("%s", %s, %d, %d, %d,' % (
            offer["id"],
            "null" if offer["platform"] is None else "WeaponPlatform." + weapons["platforms"][offer["platform"]]["platform"],
            offer["build_tier"], offer["price"], offer["reserve_ammo"])
        need(prog_cs, token, "progression.weapons/" + offer["id"])
    for kit in dep["armor_kits"]:
        need(prog_cs, '"%s",\n            "%s",\n            "%s",\n            "%s",\n            %d,' % (
            kit["id"], kit["helmet"], kit["body_armor"], kit["backpack"], kit["price"]), "progression.armor/" + kit["id"])
    for preset in dep["presets"]:
        need(prog_cs, 'new DeploymentPresetOffer("%s", "%s", "%s", LootGrade.%s,' % (
            preset["id"], preset["weapon"], preset["armor"], preset["ammo_grade"].capitalize()), "progression.preset/" + preset["id"])
    for qty in dep["ammo_packs"]:
        need(prog_cs, "new DeploymentAmmoPackOffer(%d," % qty, "progression.ammo_pack")
    for grade, price in prog["ammo_pricing"]["base_by_grade"].items():
        if grade == "common":
            need(prog_cs, "_ => %d" % price, "progression.ammo_price/common")
        else:
            need(prog_cs, "LootGrade.%s => %d," % (grade.capitalize(), price), "progression.ammo_price/" + grade)
    for cal, mult in prog["ammo_pricing"]["caliber_multiplier"].items():
        if cal == "rifle":
            need(prog_cs, "_ => 1.0f", "progression.caliber/rifle")
        else:
            need(prog_cs, "AmmoCaliber.%s => %sf," % ({"sniper": "Sniper", "smg": "Smg", "pistol": "Pistol", "magnum338": "Magnum338"}[cal], num(mult)), "progression.caliber/" + cal)

    demo_cs = (ost / "csharp" / "DemolitionMatchState.cs").read_text(encoding="utf-8")
    d = load("demolition.json")
    need(demo_cs, "RoundsPerHalf = %d" % d["match"]["rounds_per_half"], "demolition")
    need(demo_cs, "RegulationWinsRequired = %d" % d["match"]["wins_required"], "demolition")
    need(demo_cs, "OvertimeLeadRequired = %d" % d["match"]["overtime_lead"], "demolition")
    need(demo_cs, "OvertimeSwapInterval = %d" % d["match"]["overtime_swap_interval"], "demolition")
    eco_cs = (ost / "csharp" / "DemolitionEconomy.cs").read_text(encoding="utf-8")
    for k, field in (("starting_funds", "StartingFunds"), ("maximum_funds", "MaximumFunds"), ("win_reward", "WinReward"),
                     ("loss_base_reward", "LossBaseReward"), ("loss_streak_bonus", "LossStreakBonus"),
                     ("maximum_loss_streak", "MaximumLossStreak"), ("objective_bonus", "PlantBonus"),
                     ("buy_cap", "BuyCap"), ("eco_threshold", "EcoThreshold")):
        need(eco_cs, "%s = %d" % (field, d["economy"][k]), "demolition.economy/" + k)

    items = load("items.json")
    for eqid, e in items["equipment"]["definitions"].items():
        need(weapon_cs, '["%s"] = new EquipmentDefinition' % eqid, "items.equipment/" + eqid)
        need_number(weapon_cs, "MaxDurability", e["max_durability"], "items.equipment/" + eqid)
    med_cs = (ost / "csharp" / "MedicalSystem.cs").read_text(encoding="utf-8")
    need(med_cs, '"Hemostatic bandage"', "items.medical")
    need(med_cs, '"Field trauma kit"', "items.medical")
    need(med_cs, '"Adrenaline injector"', "items.medical")
    for frac in items["armor_plate_repair_fraction"].values():
        need_number(med_cs, "_ =>", frac, "items.armor_plate_repair_fraction") if False else None
        checks_before = checks
        found = re.findall(r"=> (-?[0-9.]+)f(?=[,;\s]|$)", med_cs)
        checks += 1
        if not any(abs(float(f) - frac) < 1e-6 for f in found):
            problems.append("items.armor_plate_repair_fraction: %s not found" % frac)

    tp_cs = (ost / "csharp" / "TacticalPlayer.cs").read_text(encoding="utf-8")
    mv = load("movement.json")
    need(tp_cs, "WalkSpeed = %sf" % mv["speeds_mps"]["walk"], "movement")
    need(tp_cs, "SprintSpeed = %sf" % mv["speeds_mps"]["sprint"], "movement")
    need(tp_cs, "CrouchSpeed = %sf" % mv["speeds_mps"]["crouch"], "movement")
    need(tp_cs, "ProneSpeed = %sf" % mv["speeds_mps"]["prone"], "movement")
    need(tp_cs, "Gravity = %sf" % mv["gravity"], "movement")
    need(tp_cs, "ReloadDuration = %sf" % mv["reload_duration"], "movement")
    need(tp_cs, "velocity.Y = %sf" % mv["jump_velocity"], "movement.jump")

    md_cs = (ost / "csharp" / "MissionDirector.cs").read_text(encoding="utf-8")
    ms = load("mission.json")
    need(md_cs, '"%s"' % ms["backend_mission_ids"]["default"], "mission")
    need(md_cs, '"%s"' % ms["backend_mission_ids"]["falltide"], "mission")
    for obj in ms["offline_objectives"]:
        need(md_cs, '"%s"' % obj["text"], "mission.objective")
    need(md_cs, "SpawnProtectionSeconds { get; private set; } = %d" % ms["defaults"]["spawn_protection_seconds"], "mission")
    need(md_cs, "DetectionRange { get; private set; } = %.1ff" % ms["defaults"]["detection_range"], "mission")
    need(md_cs, "ReinforcementThreshold { get; private set; } = %d" % ms["defaults"]["reinforcement_threshold"], "mission")

    ia_cs = (ost / "csharp" / "GameInputActions.cs").read_text(encoding="utf-8")
    for action in load("input_actions.json")["actions"]:
        need(ia_cs, '= "%s";' % action, "input/" + action)

    print("OST_SOURCE_CHECK checks=%d problems=%d" % (checks, len(problems)))
    for p in problems:
        print("FAIL", p)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
