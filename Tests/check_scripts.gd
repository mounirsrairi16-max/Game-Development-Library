extends SceneTree
## Loads every GDScript in the project and reports compile errors / missing class_names.

func _init() -> void:
	var files: Array = []
	_collect("res://", files)
	var ok := 0
	var bad := 0
	for f in files:
		if f.ends_with("check_scripts.gd"):
			continue
		var s = load(f)
		if s == null:
			bad += 1
			print("FAIL ", f)
		else:
			ok += 1
	print("CHECK_SCRIPTS ok=", ok, " bad=", bad)
	for c in ["GdlUnits", "GdlDamageInfo", "GdlCombatant", "GdlWeaponDef", "GdlWeaponDB", "GdlPhysics", "GdlMoveParams",
			"GdlPlayerMovement", "GdlCameraController", "GdlProjectile", "GdlWeaponSystem", "GdlPlayer", "GdlAnimDriver",
			"GdlVfx", "GdlAudioManager", "GdlHud", "GdlNetMovement", "GdlXonoticAdapter", "GdlBotBrain", "GdlWaypointGraph",
			"GdlGameSettings", "GdlInputBindings", "GdlSaveManager", "GdlPersistNode", "GdlUiTheme", "GdlMainMenu",
			"GdlPauseMenu", "GdlOptionsMenu", "GdlSaveMenu",
			"GdlSceneFlow", "GdlSceneConnector", "GdlInteractable", "GdlInteractor", "GdlDoor", "GdlSwitch", "GdlElevator",
			"GdlPickup", "GdlContainer", "GdlInteractPrompt", "GdlInventoryUI", "GdlGamepad", "GdlFootsteps", "GdlQuestLog", "GdlLadder"]:
		if ClassDB.class_exists(c) or not c.is_empty():
			var exists := false
			for g in ProjectSettings.get_global_class_list():
				if g["class"] == c:
					exists = true
					break
			if not exists:
				print("MISSING_CLASS ", c)
				bad += 1
	print("CHECK_DONE bad=", bad)
	quit()


func _collect(dir_path: String, out: Array) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not fn.begins_with("."):
			var p := dir_path.path_join(fn)
			if d.current_is_dir():
				if fn != "xonotic_originals" and fn != "original":
					_collect(p, out)
			elif fn.ends_with(".gd"):
				out.append(p)
		fn = d.get_next()
	d.list_dir_end()
