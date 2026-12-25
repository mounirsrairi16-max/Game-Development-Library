class_name GdlHud
extends CanvasLayer
## In-game HUD drawn with Godot 4 canvas API (no textures): Xonotic-style layout
##   - crosshair that opens with movement speed / weapon spread
##   - health and armor bars (bottom-left), ammo counter and weapon name (bottom-right)
##   - weapon list / kill & event notifications (top), damage flash (screen edge)
##   - center respawn banner when dead
## Bind a GdlPlayer and call notify(text) for events.  `snapshot()` exposes the
## values currently displayed (used by tests).

const WEAPON_KEYS := {"blaster": "1", "shotgun": "2", "machinegun": "3", "minelayer": "4", "electro": "5",
	"crylink": "6", "vortex": "7", "hook": "8", "seeker": "9", "devastator": "0", "hagar": "-", "arc": "=",
	"hlac": "", "vaporizer": "", "rifle": "", "fireball": "", "porto": "", "tuba": ""}

@export var show_crosshair: bool = true
@export var show_help: bool = true
@export var message_duration: float = 3.5

var player: GdlPlayer = null
var messages: Array = []          # [{text, t, color}]
var damage_flash: float = 0.0
var kill_count: int = 0
var death_count: int = 0
var _canvas: Control
var _font: Font
var _last_health: float = 100.0


func _ready() -> void:
	layer = 10
	_canvas = Control.new()
	_canvas.name = "HudCanvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)
	_font = ThemeDB.fallback_font
	if player == null:
		var ps := get_tree().get_nodes_in_group("gdl_fighters")
		if not ps.is_empty() and ps[0] is GdlPlayer:
			bind(ps[0])


func bind(p: GdlPlayer) -> void:
	player = p
	if player != null:
		if not player.combatant.damaged.is_connected(_on_damaged):
			player.combatant.damaged.connect(_on_damaged)
		if not player.combatant.died.is_connected(_on_died):
			player.combatant.died.connect(_on_died)
		if not player.weapons.fired.is_connected(_on_fired):
			player.weapons.fired.connect(_on_fired)
		if not player.weapons.hit_confirmed.is_connected(_on_hit):
			player.weapons.hit_confirmed.connect(_on_hit)
		_last_health = player.combatant.health


func notify(text: String, color: Color = Color(1, 1, 1)) -> void:
	messages.append({"text": text, "t": message_duration, "color": color})
	while messages.size() > 8:
		messages.pop_front()


func _process(dt: float) -> void:
	damage_flash = maxf(0.0, damage_flash - dt * 2.5)
	var alive := true
	for m in messages:
		m["t"] -= dt
	while not messages.is_empty() and messages[0]["t"] <= 0.0:
		messages.pop_front()
	if player != null and player.combatant != null:
		alive = player.combatant.alive
		if player.combatant.health < _last_health:
			damage_flash = minf(1.0, damage_flash + (_last_health - player.combatant.health) / 40.0)
		_last_health = player.combatant.health
	if _canvas != null:
		_canvas.visible = alive or messages.size() > 0
		_canvas.queue_redraw()


func _on_damaged(info: GdlDamageInfo, _hp: float, _ap: float) -> void:
	damage_flash = minf(1.0, damage_flash + info.amount / 50.0)


func _on_died(info: GdlDamageInfo) -> void:
	death_count += 1
	var killer := "world"
	if info.attacker != null:
		var kc := GdlCombatant.of(info.attacker)
		if kc != null and kc.display_name != "":
			killer = kc.display_name
	notify("You were fragged by %s" % killer, Color(1.0, 0.45, 0.4))


func _on_fired(weapon_id: String, alt: bool, _o: Vector3, _d: Vector3, _def: GdlWeaponDef) -> void:
	pass


func _on_hit(victim: GdlCombatant, damage: float, killed: bool, _weapon_id: String) -> void:
	if killed:
		kill_count += 1
		notify("You fragged %s" % victim.display_name, Color(0.55, 1.0, 0.6))


## Values currently displayed (for tests and logging).
func snapshot() -> Dictionary:
	if player == null or player.combatant == null or player.weapons == null:
		return {"bound": false}
	var def := player.weapons.current_def()
	return {
		"bound": true,
		"health": player.combatant.health,
		"armor": player.combatant.armor,
		"alive": player.combatant.alive,
		"weapon": player.weapons.current_id,
		"weapon_name": def.display_name if def != null else "--",
		"ammo": player.weapons.ammo_text(),
		"crosshair_size": crosshair_gap(),
		"messages": messages.size(),
		"kills": kill_count,
		"deaths": death_count,
		"damage_flash": damage_flash,
	}


## Current crosshair gap in pixels (grows with speed and weapon spread).
func crosshair_gap() -> float:
	if player == null or player.body == null:
		return 4.0
	var speed: float = Vector2(player.body.velocity.x, player.body.velocity.z).length()
	var gap: float = 4.0 + speed * 1.1
	var def := player.weapons.current_def() if player.weapons != null else null
	if def != null:
		var p: Dictionary = def.primary
		if p.has("spread"):
			gap += float(p.get("spread", 0.0)) * 160.0
	return clampf(gap, 4.0, 48.0)


func _draw_hud() -> void:
	var size := _canvas.size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var cx := size.x * 0.5
	var cy := size.y * 0.5
	# damage flash: red vignette strips
	if damage_flash > 0.01:
		var a := damage_flash * 0.35
		var t := 26.0
		_canvas.draw_rect(Rect2(0, 0, size.x, t), Color(0.9, 0.05, 0.05, a))
		_canvas.draw_rect(Rect2(0, size.y - t, size.x, t), Color(0.9, 0.05, 0.05, a))
		_canvas.draw_rect(Rect2(0, 0, t, size.y), Color(0.9, 0.05, 0.05, a))
		_canvas.draw_rect(Rect2(size.x - t, 0, t, size.y), Color(0.9, 0.05, 0.05, a))
	if player == null or player.combatant == null:
		_canvas.draw_string(_font, Vector2(cx - 80, cy), "No player bound", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		return
	var c := player.combatant
	# --- crosshair ---------------------------------------------------------------
	if show_crosshair and c.alive:
		var gap := crosshair_gap()
		var col := Color(1, 1, 1, 0.92)
		var len := 9.0
		var w := 2.0
		_canvas.draw_line(Vector2(cx - gap - len, cy), Vector2(cx - gap, cy), col, w)
		_canvas.draw_line(Vector2(cx + gap, cy), Vector2(cx + gap + len, cy), col, w)
		_canvas.draw_line(Vector2(cx, cy - gap - len), Vector2(cx, cy - gap), col, w)
		_canvas.draw_line(Vector2(cx, cy + gap), Vector2(cx, cy + gap + len), col, w)
		_canvas.draw_circle(Vector2(cx, cy), 1.6, col)
		if player.weapons != null and player.weapons.switch_timer > 0.0:
			_canvas.draw_arc(Vector2(cx, cy), 22.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(player.weapons.switch_timer / 0.3, 0.0, 1.0), 24, Color(1, 0.9, 0.3, 0.9), 2.0)
	# --- health / armor (bottom-left) --------------------------------------------
	var bx := 28.0
	var by := size.y - 92.0
	_draw_bar(Rect2(bx, by, 240.0, 20.0), c.health / 200.0, Color(0.30, 0.78, 1.0), "HEALTH", int(round(c.health)), Color(0.42, 0.9, 1.0))
	_draw_bar(Rect2(bx, by + 30.0, 240.0, 14.0), c.armor / 200.0, Color(0.95, 0.78, 0.25), "ARMOR", int(round(c.armor)), Color(1.0, 0.86, 0.45))
	# --- weapon / ammo (bottom-right) ---------------------------------------------
	var def := player.weapons.current_def() if player.weapons != null else null
	if def != null:
		_canvas.draw_string(_font, Vector2(size.x - 330.0, size.y - 60.0), def.display_name, HORIZONTAL_ALIGNMENT_RIGHT, 300.0, 20, Color(0.92, 0.92, 0.92))
		_canvas.draw_string(_font, Vector2(size.x - 330.0, size.y - 24.0), player.weapons.ammo_text(), HORIZONTAL_ALIGNMENT_RIGHT, 300.0, 34, Color(1, 1, 1))
	# weapon list with owned indicator + current highlight
	var owned: Array = player.weapons.owned.keys() if player.weapons != null else []
	owned.sort()
	var lx := size.x - 150.0
	var ly := size.y - 24.0 - owned.size() * 18.0
	for i in range(owned.size()):
		var wid: String = owned[i]
		var d2: GdlWeaponDef = player.weapons.db.get_def(wid)
		var is_cur: bool = wid == player.weapons.current_id
		var key: String = WEAPON_KEYS.get(wid, "")
		var label: String = "%s %s" % [key, d2.display_name if d2 != null else wid]
		_canvas.draw_string(_font, Vector2(lx, ly + i * 18.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Color(1.0, 0.92, 0.55, 1.0) if is_cur else Color(0.75, 0.75, 0.75, 0.7))
	# --- messages (top center) -------------------------------------------------------
	var my := 46.0
	for m in messages:
		var a: float = clampf(float(m["t"]) / 0.6, 0.0, 1.0)
		var col2: Color = m["color"]
		_canvas.draw_string(_font, Vector2(cx - 250.0, my), str(m["text"]), HORIZONTAL_ALIGNMENT_CENTER, 500.0, 18, Color(col2.r, col2.g, col2.b, a))
		my += 24.0
	# --- dead banner --------------------------------------------------------------------
	if not c.alive:
		_canvas.draw_string(_font, Vector2(cx - 250.0, cy - 10.0), "YOU ARE DEAD", HORIZONTAL_ALIGNMENT_CENTER, 500.0, 30, Color(1.0, 0.35, 0.3, 0.95))
		_canvas.draw_string(_font, Vector2(cx - 250.0, cy + 22.0), "respawn in a moment...", HORIZONTAL_ALIGNMENT_CENTER, 500.0, 16, Color(0.9, 0.9, 0.9, 0.8))
	# --- help line (bottom center) ---------------------------------------------------------
	if show_help and c.alive:
		_canvas.draw_string(_font, Vector2(cx - 360.0, size.y - 10.0), "WASD move  SPACE jump  CTRL crouch  LMB fire  RMB alt  WHEEL/1-9 weapons  ESC release mouse",
			HORIZONTAL_ALIGNMENT_CENTER, 720.0, 12, Color(1, 1, 1, 0.45))


func _draw_bar(rect: Rect2, fraction: float, color: Color, label: String, value: int, text_color: Color) -> void:
	_canvas.draw_rect(rect, Color(0.0, 0.0, 0.0, 0.45))
	_canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(fraction, 0.0, 1.0), rect.size.y)), Color(color.r, color.g, color.b, 0.78))
	_canvas.draw_rect(rect, Color(0, 0, 0, 0.6), false, 1.0)
	_canvas.draw_string(_font, Vector2(rect.position.x + 6.0, rect.position.y + rect.size.y - 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0, 0, 0, 0.75))
	_canvas.draw_string(_font, Vector2(rect.position.x + rect.size.x - 70.0, rect.position.y + rect.size.y - 3.0), str(value), HORIZONTAL_ALIGNMENT_RIGHT, 64.0, 16, text_color)
