class_name GdlQuestLog
extends RefCounted
## Flag-driven quest log with hidden / active / completed / failed objectives.
##
## New shared system inspired by Cogito's QuestSystem (flags, objective states,
## reveal-on-previous, quest groups), written from scratch without the addon or
## resource classes. It complements GdlMissionState: GdlMissionState runs the
## timed tactical mission flow (deployment, contact, extraction); GdlQuestLog
## tracks side quests and optional objectives driven by world flags.
##
##   var log := GdlQuestLog.new()
##   log.add_quest({"id": "power", "title": "Restore power", "objectives": [
##       {"id": "find", "text": "Find the fuse", "complete": {"flag": "has_fuse", "equals": true}},
##       {"id": "insert", "text": "Insert the fuse", "reveal_on_previous": true,
##        "complete": {"flag": "fuse_inserted", "equals": true}},
##   ]})
##   log.start_quest("power")
##   log.set_flag("has_fuse", true)        # first objective completes, second is revealed
##   log.snapshot()                        # HUD data: active quests with objective texts and states
##
## Condition forms (complete / fail / reveal_flag):
##   {"flag": "name", "equals": value}   flag == value
##   {"flag": "name", "min": number}     flag >= number (numeric flags)
##   {"flag": "name", "max": number}     flag <= number
##   {"flag": "name", "at_least": number} same as min
## A condition without a flag is ignored. A missing flag never meets a condition.

signal quest_started(quest_id: String)
signal objective_changed(quest_id: String, objective_id: String, state: String)
signal quest_finished(quest_id: String, success: bool)
signal notice(text: String)

const STATE_AVAILABLE := "available"
const STATE_ACTIVE := "active"
const STATE_COMPLETED := "completed"
const STATE_FAILED := "failed"
const OBJ_HIDDEN := "hidden"
const OBJ_ACTIVE := "active"
const OBJ_COMPLETED := "completed"
const OBJ_FAILED := "failed"

var flags: Dictionary = {}
var _quests: Array = []            # [{id, title, objectives, state, order}]
var _by_id: Dictionary = {}        # id -> quest dictionary
var _obj_states: Dictionary = {}   # quest id -> Array[String]


## Add a quest definition. Returns false when the id is empty, repeated or the
## quest has no objective with text.
func add_quest(quest: Dictionary) -> bool:
	var id: String = str(quest.get("id", "")).strip_edges()
	if id.is_empty() or _by_id.has(id):
		return false
	var objectives: Array = []
	for raw in quest.get("objectives", []):
		if not (raw is Dictionary):
			continue
		var obj: Dictionary = (raw as Dictionary).duplicate(true)
		var text: String = str(obj.get("text", "")).strip_edges()
		if text.is_empty():
			continue
		var oid: String = str(obj.get("id", "")).strip_edges()
		if oid.is_empty():
			oid = "obj%d" % objectives.size()
		obj["id"] = oid
		obj["text"] = text
		objectives.append(obj)
	if objectives.is_empty():
		return false
	var entry: Dictionary = {
		"id": id,
		"title": str(quest.get("title", id)),
		"objectives": objectives,
		"state": STATE_AVAILABLE,
	}
	_quests.append(entry)
	_by_id[id] = entry
	_obj_states[id] = _blank_states(objectives)
	return true


func has_quest(quest_id: String) -> bool:
	return _by_id.has(quest_id)


## Start a quest (available -> active). Re-starting an active quest is ignored.
func start_quest(quest_id: String) -> bool:
	if not _by_id.has(quest_id):
		return false
	var quest: Dictionary = _by_id[quest_id]
	if str(quest["state"]) != STATE_AVAILABLE:
		return false
	quest["state"] = STATE_ACTIVE
	quest_started.emit(quest_id)
	_refresh_quest(quest_id, true)
	var first := _objective_text(quest_id, 0)
	if first != "":
		notice.emit("%s: %s" % [str(quest["title"]), first])
	return true


func set_flag(flag: String, value: Variant) -> void:
	if flag.is_empty():
		return
	var old = flags.get(flag)
	if old == value and flags.has(flag):
		return
	flags[flag] = value
	_refresh_all()


func get_flag(flag: String, default_value: Variant = null) -> Variant:
	return flags.get(flag, default_value)


func clear_flag(flag: String) -> void:
	if flags.erase(flag):
		_refresh_all()


func quest_state(quest_id: String) -> String:
	if not _by_id.has(quest_id):
		return ""
	return str(_by_id[quest_id]["state"])


func objective_states(quest_id: String) -> Array:
	if not _obj_states.has(quest_id):
		return []
	return (_obj_states[quest_id] as Array).duplicate()


func objective_text(quest_id: String, index: int) -> String:
	return _objective_text(quest_id, index)


func is_completed(quest_id: String) -> bool:
	return quest_state(quest_id) == STATE_COMPLETED


func is_failed(quest_id: String) -> bool:
	return quest_state(quest_id) == STATE_FAILED


func quest_ids(state: String = "") -> Array[String]:
	var out: Array[String] = []
	for quest in _quests:
		if state.is_empty() or str(quest["state"]) == state:
			out.append(str(quest["id"]))
	return out


## Data for a quest HUD: active (and optionally finished) quests with the
## visible objectives and their states. Hidden objectives are left out.
func snapshot(include_finished: bool = false) -> Array:
	var out: Array = []
	for quest in _quests:
		var state: String = str(quest["state"])
		if state == STATE_AVAILABLE:
			continue
		if not include_finished and (state == STATE_COMPLETED or state == STATE_FAILED):
			continue
		var objectives: Array = []
		var states: Array = _obj_states[str(quest["id"])]
		var raw_objectives: Array = quest["objectives"]
		for i in range(raw_objectives.size()):
			var obj_state: String = str(states[i])
			if obj_state == OBJ_HIDDEN:
				continue
			objectives.append({
				"id": str(raw_objectives[i]["id"]),
				"text": str(raw_objectives[i]["text"]),
				"state": obj_state,
			})
		out.append({"id": str(quest["id"]), "title": str(quest["title"]), "state": state, "objectives": objectives})
	return out


## Text lines for a HUD label (title, then one line per visible objective).
func hud_lines() -> Array[String]:
	var lines: Array[String] = []
	for quest in snapshot(false):
		lines.append(str(quest["title"]))
		for obj in quest["objectives"]:
			var mark: String = "[x] " if str(obj["state"]) == OBJ_COMPLETED else "[ ] "
			lines.append("  " + mark + str(obj["text"]))
	return lines


func to_dict() -> Dictionary:
	var quests: Array = []
	for quest in _quests:
		quests.append({"id": str(quest["id"]), "state": str(quest["state"])})
	return {"flags": flags.duplicate(true), "quests": quests}


## Restores flags and quest states saved by to_dict(). Signals are not emitted.
func from_dict(data: Dictionary) -> void:
	flags = {}
	var raw_flags = data.get("flags", {})
	if raw_flags is Dictionary:
		for key in raw_flags:
			flags[str(key)] = raw_flags[key]
	for raw in data.get("quests", []):
		if not (raw is Dictionary):
			continue
		var id: String = str(raw.get("id", ""))
		if not _by_id.has(id):
			continue
		var state: String = str(raw.get("state", STATE_AVAILABLE))
		if state != STATE_AVAILABLE and state != STATE_ACTIVE and state != STATE_COMPLETED and state != STATE_FAILED:
			state = STATE_AVAILABLE
		(_by_id[id] as Dictionary)["state"] = state
	for quest in _quests:
		_obj_states[str(quest["id"])] = _blank_states(quest["objectives"])
	for quest in _quests:
		var id: String = str(quest["id"])
		if str(quest["state"]) != STATE_AVAILABLE:
			_obj_states[id] = _compute_states(quest)


# ------------------------------------------------------------------ internals
func _blank_states(objectives: Array) -> Array:
	var states: Array = []
	for i in range(objectives.size()):
		states.append(OBJ_HIDDEN)
	return states


func _refresh_all() -> void:
	for quest in _quests:
		var id: String = str(quest["id"])
		if str(quest["state"]) == STATE_AVAILABLE:
			continue
		if str(quest["state"]) == STATE_ACTIVE:
			_refresh_quest(id, false)


func _refresh_quest(quest_id: String, emit_all: bool) -> void:
	var quest: Dictionary = _by_id[quest_id]
	var old_states: Array = _obj_states.get(quest_id, [])
	var new_states: Array = _compute_states(quest)
	_obj_states[quest_id] = new_states
	var objectives: Array = quest["objectives"]
	for i in range(objectives.size()):
		var oid: String = str(objectives[i]["id"])
		var old_state: String = str(old_states[i]) if i < old_states.size() else OBJ_HIDDEN
		var new_state: String = str(new_states[i])
		if new_state == OBJ_ACTIVE and old_state == OBJ_HIDDEN:
			notice.emit("New objective: " + str(objectives[i]["text"]))
		if emit_all or new_state != old_state:
			objective_changed.emit(quest_id, oid, new_state)
	var failed := false
	var all_done := true
	for i in range(objectives.size()):
		var obj_state: String = str(new_states[i])
		if obj_state == OBJ_FAILED:
			failed = true
		# Optional objectives (hidden bonuses) never block the quest result.
		if bool(objectives[i].get("optional", false)):
			continue
		if obj_state != OBJ_COMPLETED:
			all_done = false
	if failed:
		quest["state"] = STATE_FAILED
		quest_finished.emit(quest_id, false)
		notice.emit("Quest failed: " + str(quest["title"]))
	elif all_done:
		quest["state"] = STATE_COMPLETED
		quest_finished.emit(quest_id, true)
		notice.emit("Quest complete: " + str(quest["title"]))

func _compute_states(quest: Dictionary) -> Array:
	var objectives: Array = quest["objectives"]
	var states: Array = []
	var previous_visible_done := false       # previous objective completed or failed
	for i in range(objectives.size()):
		var obj: Dictionary = objectives[i]
		var state: String = OBJ_HIDDEN
		var revealed := not bool(obj.get("hidden", false))
		if bool(obj.get("reveal_on_previous", false)):
			revealed = previous_visible_done
		if obj.has("reveal_flag") and _meets(obj["reveal_flag"]):
			revealed = true
		if revealed:
			state = OBJ_ACTIVE
		var complete_cond = obj.get("complete", null)
		if complete_cond != null and complete_cond is Dictionary and _meets(complete_cond):
			state = OBJ_COMPLETED
		var fail_cond = obj.get("fail", null)
		if fail_cond != null and fail_cond is Dictionary and _meets(fail_cond):
			state = OBJ_FAILED
		# a hidden objective stays hidden until revealed, even if its flag is set
		if not revealed:
			state = OBJ_HIDDEN
		states.append(state)
		previous_visible_done = state == OBJ_COMPLETED or state == OBJ_FAILED
	return states


func _meets(condition: Variant) -> bool:
	if not (condition is Dictionary):
		return false
	var cond: Dictionary = condition
	var flag: String = str(cond.get("flag", ""))
	if flag.is_empty() or not flags.has(flag):
		return false
	var value: Variant = flags[flag]
	if cond.has("equals"):
		return _same(value, cond["equals"])
	if cond.has("min") or cond.has("at_least"):
		var minimum: float = float(cond.get("min", cond.get("at_least", 0.0)))
		return _numeric(value) >= minimum
	if cond.has("max"):
		return _numeric(value) <= float(cond["max"])
	return false


static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_BOOL or typeof(b) == TYPE_BOOL:
		return bool(a) == bool(b)
	if _is_number(a) and _is_number(b):
		return is_equal_approx(float(a), float(b))
	return str(a) == str(b)


static func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


static func _numeric(v: Variant) -> float:
	if typeof(v) == TYPE_BOOL:
		return 1.0 if bool(v) else 0.0
	if _is_number(v):
		return float(v)
	return 0.0


func _objective_text(quest_id: String, index: int) -> String:
	if not _by_id.has(quest_id):
		return ""
	var objectives: Array = (_by_id[quest_id] as Dictionary)["objectives"]
	if index < 0 or index >= objectives.size():
		return ""
	return str(objectives[index]["text"])
