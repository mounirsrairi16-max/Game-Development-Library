class_name GdlSceneConnector
extends Area3D
## Transition zone: when the player enters, asks a GdlSceneFlow to load the
## target scene (optionally at a named connector).
##
## New shared component inspired by Cogito's scene_transition_zone and scene
## connectors, written for GDL. Put it on a doorway / trigger volume; bodies in
## group "gdl_scene_body" (GdlPlayer body or player node) trigger it once.
##
##   var zone := GdlSceneConnector.new()
##   zone.target_scene_path = "res://Examples/room_b.tscn"
##   zone.target_connector = "from_a"
##   zone.flow = flow
##   add_child(zone)

signal triggered(target_scene_path: String, target_connector: String)

@export_file("*.tscn") var target_scene_path: String = ""
## Connector name in the target scene ("" = default start).
@export var target_connector: String = ""
## Optional GdlSceneFlow node. When null the zone finds a node of that class in the tree.
@export var flow: GdlSceneFlow = null
## Trigger only once (until the scene is reloaded).
@export var one_shot: bool = true
## Only trigger for these bodies (checked on the body and its parent).
@export var body_group: String = "gdl_scene_body"

var triggered_count: int = 0
var _used: bool = false


func _ready() -> void:
	monitoring = true
	monitorable = false
	collision_mask |= GdlPhysics.MASK_SOLID
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if body == null:
		return
	var match_body: bool = body.is_in_group(body_group) or (body.get_parent() != null and body.get_parent().is_in_group(body_group))
	if not match_body:
		return
	trigger()


## Start the transition now (also callable from scripts and tests).
func trigger() -> bool:
	if _used and one_shot:
		return false
	if target_scene_path.is_empty():
		return false
	var scene_flow: GdlSceneFlow = flow
	if scene_flow == null and is_inside_tree():
		for node in get_tree().get_nodes_in_group("gdl_scene_flow"):
			if node is GdlSceneFlow:
				scene_flow = node as GdlSceneFlow
				break
	if scene_flow == null:
		return false
	_used = true
	triggered_count += 1
	triggered.emit(target_scene_path, target_connector)
	scene_flow.change_scene(target_scene_path, {"connector": target_connector})
	return true
