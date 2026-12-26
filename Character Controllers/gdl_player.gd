class_name GdlPlayer
extends Node3D
## Complete first-person fighter: Xonotic movement + camera + health/armor +
## weapons + optional animated model, HUD data and bot or human control.
##
## Structure created in _ready():
##   Body (GdlPlayerMovement : CharacterBody3D, origin at the feet)
##   Camera (GdlCameraController, child of Body, at the eye position)
##   Combatant (GdlCombatant)
##   Weapons (GdlWeaponSystem)
##   Visual (player_erebus.glb, child of Body, scaled 1/32) + AnimDriver
##
## The node adds itself to the group "gdl_fighters" so bots can find enemies.

signal died(player: GdlPlayer, info: GdlDamageInfo)
signal respawned(player: GdlPlayer)
signal weapon_fired(weapon_id: String, alt: bool)
signal damaged_taken(info: GdlDamageInfo)

const MODEL_PATH := "res://3D Models & Assets/xonotic/models/player_erebus.glb"
const AUTO_FIRE := ["machinegun", "arc", "hlac", "vaporizer"]

var _fire_held: bool = false

@export var display_name: String = "Player"
@export var team: int = 0
@export var human_control: bool = true
@export var use_model: bool = true
## Right-stick gamepad look (see GdlGamepad).
@export var gamepad_look_enabled: bool = true
## Ray-based interaction probe in front of the camera (see GdlInteractor).
@export var interaction_enabled: bool = true
@export var interaction_reach: float = 2.8
@export var mouse_sensitivity: float = 0.0022
@export var starting_weapons: PackedStringArray = PackedStringArray(["blaster", "shotgun", "machinegun", "mortar", "electro", "crylink", "vortex", "hagar", "devastator", "arc"])
@export var starting_ammo: Dictionary = {"shells": 30.0, "bullets": 200.0, "rockets": 40.0, "cells": 30.0, "fuel": 0.0}

var body: GdlPlayerMovement
var camera_controller: GdlCameraController
var combatant: GdlCombatant
var weapons: GdlWeaponSystem
var gamepad: GdlGamepad
var interactor: GdlInteractor
var visual: Node3D
var anim_driver: GdlAnimDriver
var weapon_view: Node3D
var model_instance: Node3D
var spawn_transform: Transform3D
var spawn_points: Array = []
var _model_initialised: bool = false
var _mouse_captured: bool = false
var _last_move_local: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group("gdl_fighters")
	add_to_group("gdl_scene_body")
	spawn_transform = global_transform
	_build()


func _build() -> void:
	body = GdlPlayerMovement.new()
	body.name = "Body"
	body.params = GdlMoveParams.xonotic()
	body.position = Vector3.ZERO
	add_child(body)
	body.owner_player = self

	camera_controller = GdlCameraController.new()
	camera_controller.name = "Camera"
	camera_controller.mouse_sensitivity = mouse_sensitivity
	camera_controller.position = Vector3(0.0, body.params.eye_height, 0.0)
	body.add_child(camera_controller)

	if gamepad_look_enabled:
		gamepad = GdlGamepad.new()
		gamepad.name = "Gamepad"
		add_child(gamepad)

	if interaction_enabled:
		interactor = GdlInteractor.new()
		interactor.name = "Interactor"
		interactor.reach = interaction_reach
		add_child(interactor)
		interactor.setup(self, camera_controller)

	combatant = GdlCombatant.new()
	combatant.name = "Combatant"
	combatant.display_name = display_name
	combatant.team = team
	add_child(combatant)
	combatant.knockback_target = self
	body.combatant = combatant
	combatant.died.connect(_on_died)
	combatant.respawned.connect(_on_respawned)
	combatant.damaged.connect(_on_damaged)

	weapons = GdlWeaponSystem.new()
	weapons.name = "Weapons"
	weapons.holder = self
	weapons.combatant = combatant
	weapons.camera_controller = camera_controller
	add_child(weapons)
	weapons.ammo = starting_ammo.duplicate()
	weapons.fired.connect(_on_weapon_fired)
	weapons.weapon_changed.connect(_on_weapon_changed)
	for wid in starting_weapons:
		weapons.give_weapon(wid, false)
	if weapons.current_id == "":
		for wid in starting_weapons:
			if weapons.select_weapon(wid):
				break

	if use_model and ResourceLoader.exists(MODEL_PATH):
		var ps := load(MODEL_PATH) as PackedScene
		if ps != null:
			model_instance = ps.instantiate()
			model_instance.name = "Visual"
			model_instance.scale = Vector3.ONE * GdlUnits.SCALE
			# Xonotic models face +X; Godot characters face -Z.
			model_instance.rotation_degrees = Vector3(0.0, -90.0, 0.0)
			body.add_child(model_instance)
			visual = model_instance
			# First person: the local human player must not see its own body
			# mesh in front of the camera (the camera sits inside the head).
			_update_own_visual_visibility()
			anim_driver = GdlAnimDriver.new()
			anim_driver.name = "AnimDriver"
			add_child(anim_driver)
			anim_driver.setup(model_instance)
			_model_initialised = true

	_update_weapon_view()

func _on_weapon_fired(weapon_id: String, alt: bool, _origin: Vector3, _dir: Vector3, _def: GdlWeaponDef) -> void:
	weapon_fired.emit(weapon_id, alt)
	if anim_driver != null and combatant != null and combatant.alive:
		anim_driver.play_one_shot("melee" if (alt and weapon_id == "shotgun") else "shoot")


## Hide the local player's own model while a human drives it (first person),
## and show it again for bots / automated matches / third person.
func _update_own_visual_visibility() -> void:
	if model_instance == null or not is_instance_valid(model_instance):
		return
	var first_person: bool = human_control and (combatant == null or combatant.alive)
	# never let the body mesh render into our own camera view
	model_instance.visible = not first_person
	_set_visual_layers(model_instance, 0 if first_person else 1)


func _on_weapon_changed(_weapon_id: String) -> void:
	_update_weapon_view()


## Attach a view model of the current weapon so it is visible in hand (first person
## and third person).  The body model is hidden in first person, but the weapon
## stays visible by parenting it to the camera.
func _update_weapon_view() -> void:
	if weapon_view != null and is_instance_valid(weapon_view):
		weapon_view.queue_free()
		weapon_view = null
	if weapons == null or weapons.current_id == "":
		return
	var path: String = "res://3D Models & Assets/xonotic/models/weapon_%s.glb" % weapons.current_id
	if not ResourceLoader.exists(path):
		return
	var ps := load(path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return
	inst.name = "WeaponView"
	inst.scale = Vector3.ONE * GdlUnits.SCALE * 0.9
	# parent to the camera in first person so it follows the view
	var parent_node: Node3D = camera_controller if camera_controller != null else self
	if parent_node != null:
		parent_node.add_child(inst)
		if parent_node == camera_controller:
			inst.position = Vector3(0.28, -0.22, -0.55)
			inst.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		else:
			inst.position = Vector3(0.35, 1.0, -0.3)
	weapon_view = inst
	# keep the weapon visible even when the body is hidden (first person)
	if inst is VisualInstance3D:
		(inst as VisualInstance3D).layers = 1


func _set_visual_layers(node: Node, layer_bits: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layer_bits
	for ch in node.get_children():
		_set_visual_layers(ch, layer_bits)


func _physics_process(dt: float) -> void:
	_update_own_visual_visibility()
	if body != null:
		# Keep this controller at the same world position as its moving body, so
		# global_position / global_transform stay valid for other systems.  The body
		# is a child, so after moving the parent we zero the body's local offset to
		# avoid moving the body twice.
		if not global_position.is_equal_approx(body.global_position):
			var bpos := body.global_position
			global_position = bpos
			body.position = Vector3.ZERO
	if weapons != null:
		weapons.update(dt)
	if human_control and combatant != null and combatant.alive:
		if gamepad != null:
			var look: Vector2 = gamepad.get_look_delta(dt)
			if look != Vector2.ZERO:
				camera_controller.add_look(look.x, look.y)
		_gather_human_input()
		if _fire_held and AUTO_FIRE.has(weapons.current_id):
			weapons.try_fire(false)
	if combatant != null and combatant.alive:
		# keep the Visual in sync with movement (animation)
		if _model_initialised and anim_driver != null:
			var v := Vector3(body.velocity.x, 0.0, body.velocity.z)
			var speed := v.length()
			var yaw := camera_controller.yaw
			var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var right := Vector3(cos(yaw), 0.0, -sin(yaw))
			var local := Vector2(v.dot(fwd), v.dot(right))
			anim_driver.update(dt, speed, body.on_ground, body.crouched, local, true)
			if speed > 0.2:
				_last_move_local = local.normalized()
		else:
			pass


func _process(dt: float) -> void:
	if camera_controller != null:
		var sp := Vector2(body.velocity.x, body.velocity.z).length() if body != null else 0.0
		camera_controller.update(dt, sp)


func _unhandled_input(event: InputEvent) -> void:
	if not human_control or not _mouse_captured:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_controller.mouse_motion(event.relative)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _gather_human_input() -> void:
	var fwd := camera_controller.get_forward_flat()
	var right := camera_controller.get_right_flat()
	var move := Vector2.ZERO
	if Input.is_action_pressed("gdl_forward"):
		move.x += 1.0
	if Input.is_action_pressed("gdl_back"):
		move.x -= 1.0
	if Input.is_action_pressed("gdl_right"):
		move.y += 1.0
	if Input.is_action_pressed("gdl_left"):
		move.y -= 1.0
	var wish := fwd * move.x + right * move.y
	if wish.length() > 1.0:
		wish = wish.normalized()
	body.set_forward_hint(fwd)
	var sprint: bool = InputMap.has_action("gdl_sprint") and Input.is_action_pressed("gdl_sprint")
	body.set_move_input(wish, Input.is_action_pressed("gdl_jump"), Input.is_action_pressed("gdl_crouch"), sprint)
	if interactor != null and InputMap.has_action("gdl_use") and Input.is_action_just_pressed("gdl_use"):
		interactor.try_interact()
	_fire_held = Input.is_action_pressed("gdl_fire")
	if Input.is_action_just_pressed("gdl_fire") and not AUTO_FIRE.has(weapons.current_id):
		weapons.try_fire(false)
	elif Input.is_action_just_pressed("gdl_alt_fire"):
		weapons.try_fire(true)
	if Input.is_action_just_pressed("gdl_next_weapon"):
		weapons.next_weapon()
	if Input.is_action_just_pressed("gdl_prev_weapon"):
		weapons.prev_weapon()


## For human play: capture the mouse and show the cursor state.
func set_mouse_captured(captured: bool) -> void:
	_mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


## World-space eye position (the Body node moves, this controller stays at the spawn).
func get_eye_position() -> Vector3:
	if body != null:
		return body.global_position + Vector3(0.0, body.params.eye_height, 0.0)
	return global_position + Vector3(0.0, 1.5625, 0.0)


## World-space feet position of the body.
func get_feet_position() -> Vector3:
	return body.global_position if body != null else global_position


## World-space horizontal velocity of the body.
func get_velocity() -> Vector3:
	return body.velocity if body != null else Vector3.ZERO


## Knob for bots/AI: set the world-space horizontal movement direction (length 0..1).
func set_move_input(world_dir: Vector3, jump: bool, crouch: bool) -> void:
	if body == null:
		return
	var yaw := camera_controller.yaw if camera_controller != null else 0.0
	body.set_forward_hint(Vector3(-sin(yaw), 0.0, -cos(yaw)))
	body.set_move_input(world_dir, jump, crouch)


func try_fire(alt: bool = false) -> bool:
	return weapons.try_fire(alt) if weapons != null else false


func apply_knockback(v: Vector3) -> void:
	if body != null:
		body.apply_knockback(v)


func is_alive() -> bool:
	return combatant != null and combatant.alive


func _on_damaged(info: GdlDamageInfo, _hp: float, _ap: float) -> void:
	damaged_taken.emit(info)
	if anim_driver != null and _hp > 0.0:
		anim_driver.play_one_shot("painone")
	if camera_controller != null and info.knockback.length() > 0.0:
		# small view punch proportional to the hit
		var k: float = clampf(info.amount * 0.06, 0.4, 5.0)
		camera_controller.add_punch(Vector3(-k, randf_range(-k, k) * 0.5, randf_range(-k, k) * 0.5))


func _on_died(info: GdlDamageInfo) -> void:
	if anim_driver != null:
		anim_driver.set_clip("dieone")
	if body != null:
		body.set_move_input(Vector3.ZERO, false, false)
		body.control_enabled = false
	died.emit(self, info)


func _on_respawned() -> void:
	if body != null:
		body.control_enabled = true
		body.velocity = Vector3.ZERO
	if anim_driver != null:
		anim_driver.set_clip("idle")
	respawned.emit(self)


## Revive at a transform (or the spawn transform) with full starting state.
func respawn(at: Transform3D = Transform3D()) -> void:
	var t := spawn_transform if at == Transform3D() else at
	global_transform = t
	if body != null:
		body.global_transform = Transform3D(Basis.IDENTITY, t.origin)
		body.velocity = Vector3.ZERO
		body.crouched = false
	combatant.reset()
