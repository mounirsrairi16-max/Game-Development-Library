class_name GdlDamageInfo
extends RefCounted
## Describes one damage event.  Replaces the loose parameters of Xonotic's
## Damage()/RadiusDamageForSource() calls with a small value object.

enum Kind {
	GENERIC, BLASTER, SHOTGUN, MACHINEGUN, MORTAR, ELECTRO, CRYLINK, VORTEX,
	HAGAR, DEVASTATOR, ARC, HLAC, HOOK, FIREBALL, MELEE, SPLASH, FALL,
}

## Final damage before armor (same unit as health, 100 = starting health).
var amount: float = 0.0
var kind: int = Kind.GENERIC
## Node that caused the damage (usually a GdlPlayer).  Used for kill feed / knockback.
var attacker: Node = null
## Xonotic weapon id (netname), e.g. "blaster", "mortar".
var weapon_id: String = ""
## Velocity change applied to the victim, in m/s (Xonotic: damage force in u/s).
var knockback: Vector3 = Vector3.ZERO
var hit_position: Vector3 = Vector3.ZERO
## True when this came from a splash radius rather than a direct hit.
var is_splash: bool = false
## False when the damage must not trigger knockback (e.g. hurt triggers).
var allow_knockback: bool = true


static func create(p_amount: float, p_attacker: Node = null, p_kind: int = Kind.GENERIC, p_weapon_id: String = "") -> GdlDamageInfo:
	var d := GdlDamageInfo.new()
	d.amount = p_amount
	d.attacker = p_attacker
	d.kind = p_kind
	d.weapon_id = p_weapon_id
	return d
