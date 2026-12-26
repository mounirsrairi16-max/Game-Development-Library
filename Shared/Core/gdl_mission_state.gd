class_name GdlMissionState
extends RefCounted
## Generic ordered-objective mission state machine with a timed deployment phase.
##
## Shared gameplay service (no game data inside). It follows the phase rules of
## tactical extraction missions: a timed deployment phase with protection,
## infiltration, first contact, confirmed combat, ordered objectives, extraction
## and a final result. Game content (objective texts, timers, thresholds) comes
## from data:
##   var m := GdlMissionState.new()
##   m.configure([{"id": "relay", "text": "DISABLE THE RELAY"}], {"spawn_protection_seconds": 12.0})
##   m.start(); m.tick(0.5); m.exit_deployment_zone(); m.report_gunshot(pos, 42.0)
##   m.advance_objective()   # after the last objective -> EXTRACTION
##   m.complete(true)
##
## Phases: DEPLOYMENT -> INFILTRATION -> CONTACT -> COMBAT -> EXTRACTION -> COMPLETE / FAILED.
## Not every phase is mandatory: advance_objective() can be called from any active phase.

signal phase_changed(phase: String, remaining: float)
signal objective_changed(index: int, objective_id: String, text: String, extraction_available: bool)
signal gunshot(origin: Vector3, radius: float)
signal finished(success: bool)

const PHASE_DEPLOYMENT := "DEPLOYMENT"
const PHASE_INFILTRATION := "INFILTRATION"
const PHASE_CONTACT := "CONTACT"
const PHASE_COMBAT := "COMBAT"
const PHASE_EXTRACTION := "EXTRACTION"
const PHASE_COMPLETE := "COMPLETE"
const PHASE_FAILED := "FAILED"
const RESULT_PHASES := [PHASE_COMPLETE, PHASE_FAILED]

var phase: String = PHASE_DEPLOYMENT
var remaining: float = 12.0
var spawn_protection_seconds: float = 12.0
var deployment_protected: bool = true
var objective_index: int = 0
var objectives: Array = []            # Array of {"id": String, "text": String}
var started: bool = false

var _last_second: int = -1
var _result_submitted: bool = false


## Set the mission content. Call before start(); values are copied for isolation.
func configure(p_objectives: Array, opts: Dictionary = {}) -> void:
	var copy: Array = []
	for entry in p_objectives:
		if typeof(entry) == TYPE_DICTIONARY:
			var text: String = str(entry.get("text", "")).strip_edges()
			if text.is_empty():
				continue
			copy.append({"id": str(entry.get("id", "")), "text": text})
		elif typeof(entry) == TYPE_STRING:
			var plain: String = str(entry).strip_edges()
			if not plain.is_empty():
				copy.append({"id": "", "text": plain})
	objectives = copy
	objective_index = 0
	spawn_protection_seconds = maxf(0.0, float(opts.get("spawn_protection_seconds", spawn_protection_seconds)))
	remaining = spawn_protection_seconds
	phase = PHASE_DEPLOYMENT
	deployment_protected = true
	started = false
	_last_second = -1
	_result_submitted = false


## Enter the mission: the deployment phase starts with full protection.
func start() -> void:
	started = true
	_result_submitted = false
	phase = PHASE_DEPLOYMENT
	deployment_protected = true
	remaining = spawn_protection_seconds
	_last_second = -1
	phase_changed.emit(phase, remaining)
	var first := current_objective()
	objective_changed.emit(objective_index, str(first.get("id", "")), str(first.get("text", "")), objective_index >= objectives.size())


## Advance the deployment countdown. Only the deployment phase uses time.
func tick(dt: float) -> void:
	if not started or phase != PHASE_DEPLOYMENT or _result_submitted or dt <= 0.0:
		return
	remaining = maxf(0.0, remaining - dt)
	var second := int(ceil(remaining))
	if second != _last_second:
		_last_second = second
		phase_changed.emit(phase, remaining)


func is_deployment_protected() -> bool:
	return deployment_protected


func is_finished() -> bool:
	return _result_submitted


func is_success() -> bool:
	return _result_submitted and phase == PHASE_COMPLETE


func extraction_available() -> bool:
	return phase == PHASE_EXTRACTION or _result_submitted


func objective_count() -> int:
	return objectives.size()


## The active objective entry, or {} when every objective is done.
func current_objective() -> Dictionary:
	if objective_index >= 0 and objective_index < objectives.size():
		return objectives[objective_index]
	return {}


## The player left the protected deployment area: protection ends, infiltration starts.
func exit_deployment_zone() -> void:
	deployment_protected = false
	if phase == PHASE_DEPLOYMENT:
		_set_phase(PHASE_INFILTRATION)


## A gunshot was reported: the squad becomes visible to the world.
func report_gunshot(origin: Vector3, radius: float) -> void:
	if phase == PHASE_DEPLOYMENT or phase == PHASE_INFILTRATION:
		_set_phase(PHASE_CONTACT)
	gunshot.emit(origin, radius)


## Confirmed alarm: the mission is in open combat (ignored during extraction or after the result).
func raise_alarm() -> void:
	if phase != PHASE_EXTRACTION and phase != PHASE_COMPLETE and phase != PHASE_FAILED:
		_set_phase(PHASE_COMBAT)


## Complete the active objective. After the last one, extraction becomes available.
func advance_objective() -> void:
	if _result_submitted or objective_index >= objectives.size():
		return
	objective_index += 1
	if objective_index >= objectives.size():
		begin_extraction()
		objective_changed.emit(objective_index, "", "REACH THE EXTRACTION ZONE", true)
		return
	var next := current_objective()
	objective_changed.emit(objective_index, str(next.get("id", "")), str(next.get("text", "")), false)


func begin_extraction() -> void:
	deployment_protected = false
	_set_phase(PHASE_EXTRACTION)


## Finish the mission. The first call wins; later calls are ignored.
func complete(success: bool) -> void:
	if _result_submitted:
		return
	_result_submitted = true
	deployment_protected = false
	_set_phase(PHASE_COMPLETE if success else PHASE_FAILED)
	finished.emit(success)


## Host authority: copy the authoritative mission state to a client (no signals).
func apply_network_state(p_phase: String, p_remaining: float, p_objective_index: int, p_deployment_protected: bool, mission_ended: bool) -> void:
	started = true
	phase = p_phase
	remaining = maxf(0.0, p_remaining)
	objective_index = clampi(p_objective_index, 0, maxi(objectives.size(), 0))
	deployment_protected = p_deployment_protected
	_result_submitted = mission_ended


func _set_phase(next_phase: String) -> void:
	if phase == next_phase:
		return
	phase = next_phase
	phase_changed.emit(phase, remaining)
