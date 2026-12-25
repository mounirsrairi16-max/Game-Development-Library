class_name GdlCombatant
extends Node
## Health / armor / death component for any entity.
##
## Ported from Xonotic's server/damage.qc + balance-xonotic.cfg:
##   g_balance_health_start 100, g_balance_health_limit 200
##   g_balance_armor_start 0,   g_balance_armor_limit 200
##   g_balance_armor_blockpercent 0.7  -> armor absorbs 70 % of incoming damage
## In Xonotic: saved = min(damage * blockpercent, armor); health -= damage - saved.
##
## Attach as a child node of the player / bot / destructible.  The owner can
## implement `apply_knockback(v: Vector3)` to receive the physical push.

signal health_changed(health: float, delta: float)
signal armor_changed(armor: float, delta: float)
signal damaged(info: GdlDamageInfo, health_damage: float, armor_damage: float)
signal healed(amount: float)
signal died(info: GdlDamageInfo)
signal respawned

const HEALTH_START := 100.0
const HEALTH_LIMIT := 200.0
const ARMOR_START := 0.0
const ARMOR_LIMIT := 200.0
const ARMOR_BLOCK_PERCENT := 0.7

@export var display_name: String = "Player"
@export var team: int = 0
@export var max_health: float = HEALTH_LIMIT
@export var max_armor: float = ARMOR_LIMIT
@export var armor_block_percent: float = ARMOR_BLOCK_PERCENT
@export var start_health: float = HEALTH_START
@export var start_armor: float = ARMOR_START

var health: float = HEALTH_START
var armor: float = ARMOR_START
var alive: bool = true
## Optional node that receives `apply_knockback(Vector3)` calls.
var knockback_target: Node = null
## Statistics (used by HUD / tests).
var damage_dealt: float = 0.0
var damage_taken: float = 0.0
var deaths: int = 0
var kills: int = 0


func _ready() -> void:
	reset()


## Restore starting health/armor and revive.
func reset() -> void:
	health = clampf(start_health, 1.0, max_health)
	armor = clampf(start_armor, 0.0, max_armor)
	alive = true
	respawned.emit()


## Apply a damage event.  Returns how much health and armor was removed.
func take_damage(info: GdlDamageInfo) -> Dictionary:
	var result := {"health": 0.0, "armor": 0.0, "killed": false, "ignored": false}
	if not alive or info == null or info.amount <= 0.0:
		result["ignored"] = true
		return result
	var amount: float = info.amount
	# Armor absorbs a fixed share of the damage until it runs out (Xonotic rule).
	var saved: float = minf(amount * armor_block_percent, armor)
	saved = clampf(saved, 0.0, amount)
	armor -= saved
	var health_damage: float = amount - saved
	health -= health_damage
	damage_taken += amount
	result["health"] = health_damage
	result["armor"] = saved
	if saved > 0.0:
		armor_changed.emit(armor, -saved)
	if health_damage > 0.0:
		health_changed.emit(health, -health_damage)
	damaged.emit(info, health_damage, saved)
	# Knockback (Xonotic applies force in the same event).
	if info.allow_knockback and info.knockback.length_squared() > 0.0 and knockback_target != null and knockback_target.has_method("apply_knockback"):
		knockback_target.apply_knockback(info.knockback)
	if health <= 0.0:
		health = 0.0
		alive = false
		deaths += 1
		result["killed"] = true
		if info.attacker != null and info.attacker != owner:
			var killer_combatant: GdlCombatant = of(info.attacker)
			if killer_combatant != null and killer_combatant != self:
				killer_combatant.kills += 1
				killer_combatant.damage_dealt += amount
		died.emit(info)
	return result


## Heal without exceeding max_health.  Returns the amount really healed.
func heal(amount: float) -> float:
	if not alive or amount <= 0.0:
		return 0.0
	var before := health
	health = minf(health + amount, max_health)
	var gained := health - before
	if gained > 0.0:
		health_changed.emit(health, gained)
		healed.emit(gained)
	return gained


## Add armor without exceeding max_armor.  Returns the amount really added.
func add_armor(amount: float) -> float:
	if not alive or amount <= 0.0:
		return 0.0
	var before := armor
	armor = minf(armor + amount, max_armor)
	var gained := armor - before
	if gained > 0.0:
		armor_changed.emit(armor, gained)
	return gained


## Kill directly (e.g. hurt trigger, falling out of the map).
func kill(p_attacker: Node = null) -> void:
	var info := GdlDamageInfo.create(health + armor + 1.0, p_attacker, GdlDamageInfo.Kind.GENERIC)
	info.allow_knockback = false
	take_damage(info)


func is_alive() -> bool:
	return alive


## Find a GdlCombatant on a node or among its direct children.
static func of(node: Node) -> GdlCombatant:
	if node == null:
		return null
	if node is GdlCombatant:
		return node
	var linked = node.get("combatant")
	if linked is GdlCombatant:
		return linked
	for c in node.get_children():
		if c is GdlCombatant:
			return c
	return null


static func _combatant_of(node: Node) -> GdlCombatant:
	if node == null:
		return null
	if node is GdlCombatant:
		return node
	var linked = node.get("combatant")
	if linked is GdlCombatant:
		return linked
	for c in node.get_children():
		if c is GdlCombatant:
			return c
	return null
