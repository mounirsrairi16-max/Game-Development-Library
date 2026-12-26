class_name GdlSwitch
extends GdlInteractable
## Toggle switch that changes state and notifies target nodes (doors,
## elevators, lights). New shared system inspired by Cogito's switch and
## pressure plate, written for GDL.
##
##   var s := GdlSwitch.new()
##   s.targets = [door.get_path(), light.get_path()]
##   add_child(s)
##
## Targets are called with gdl_set_powered(on) when they have it, else
## set_powered(on), else (for GdlDoor) open_door() / close_door().

signal toggled(on: bool)

@export var is_on: bool = false
@export var targets: Array[NodePath] = []
@export var on_prompt: String = "Turn off"
@export var off_prompt: String = "Turn on"
## Optional second line shown after the prompt, for example "Power: ON".
@export var display_name: String = "Switch"
## Emit toggled only — the game decides what happens (after targets are called).
@export var notify_targets: bool = true


func _get_prompt() -> String:
	if is_on:
		return on_prompt
	return off_prompt


func _interact(_interactor: Node) -> bool:
	set_powered(not is_on)
	return true


## Change the switch state (also used by pressure plates and scripts).
func set_powered(on: bool, silent: bool = false) -> void:
	if is_on == on and not silent:
		return
	is_on = on
	if notify_targets:
		_apply_targets()
	if not silent:
		toggled.emit(is_on)
		notify_prompt()


func _apply_targets() -> void:
	for path in targets:
		var node: Node = get_node_or_null(path)
		if node == null:
			continue
		if node.has_method("gdl_set_powered"):
			node.call("gdl_set_powered", is_on)
		elif node.has_method("set_powered"):
			node.call("set_powered", is_on)
		elif node is GdlDoor:
			var door := node as GdlDoor
			if is_on:
				door.open_door()
			else:
				door.close_door()


func _capture_state() -> Dictionary:
	return {"on": is_on}


func _restore_state(data: Dictionary) -> void:
	is_on = bool(data.get("on", is_on))
	if notify_targets:
		_apply_targets()
	notify_prompt()
