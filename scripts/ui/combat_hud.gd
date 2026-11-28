extends Control
## Drawn dark-fantasy HUD: relic crest, ability bar with the Essence orb, and upgrade sockets.
## Presentation only; every value is read from the existing host-owned state.
## Replaces the boxed panels while it is enabled (GameHud.modern).

const IRON := Color("120e0c")
const IRON_LIGHT := Color("2a221c")
const BRONZE := Color("b48a4f")
const BRONZE_DIM := Color("5e4a32")
const BONE := Color("eadfc8")
const MUTED := Color("9b8f7b")
const BLOOD := Color("d6233f")
const BLOOD_DARK := Color("4a0510")
const BLOOD_BRIGHT := Color("ff4a5f")
const STEEL := Color("9fd3f5")
const RELIC := Color("86d4e3")
const DEFENSE := Color("e0a35a")
const SLOT := 62.0
const ORB := 54.0

var arena: Node
var title_font: Font
var body_font: Font
var _ready_flash := {} # ability -> seconds of "ready" flash left
var _was_ready := {}
var _time := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Constantia", "Palatino Linotype", "Book Antiqua", "Georgia", "serif"])
	serif.font_weight = 600
	# Lining figures: the serif's default old-style digits read poorly for numbers.
	var lining := FontVariation.new()
	lining.base_font = serif
	var server := TextServerManager.get_primary_interface()
	lining.opentype_features = {server.name_to_tag("lnum"): 1, server.name_to_tag("tnum"): 1}
	title_font = lining
	body_font = get_theme_default_font()

func _process(delta: float) -> void:
	_time += delta
	for key in _ready_flash.keys(): _ready_flash[key] = maxf(0.0, _ready_flash[key] - delta)
	queue_redraw()

func _draw() -> void:
	if not arena or not Session.started: return
	var peer := multiplayer.get_unique_id()
	var actor = arena.actors.get(peer)
	if actor == null: return
	var size_now := get_viewport_rect().size
	var building: bool = arena.round_state == RoundState.BUILDING
	_draw_crest(Vector2(size_now.x * 0.5, 62.0), building)
	_draw_corner_title()
	if not building:
		_draw_target(Vector2(size_now.x * 0.5, 150.0), actor)
		_draw_bar(Vector2(size_now.x * 0.5, size_now.y - 66.0), actor, peer)
	elif arena.is_trial():
		_draw_build_purse(Vector2(size_now.x * 0.5 + 270.0, size_now.y - 124.0), peer)
	_draw_sockets(Vector2(46.0, size_now.y - 92.0), peer)

# --- Shapes ----------------------------------------------------------------

func _octagon(center: Vector2, half: float, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(-half + cut, -half), center + Vector2(half - cut, -half), center + Vector2(half, -half + cut), center + Vector2(half, half - cut),
		center + Vector2(half - cut, half), center + Vector2(-half + cut, half), center + Vector2(-half, half - cut), center + Vector2(-half, -half + cut)])

func _diamond(center: Vector2, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([center + Vector2(0, -h), center + Vector2(w, 0), center + Vector2(0, h), center + Vector2(-w, 0)])

func _outline(points: PackedVector2Array, color: Color, width: float) -> void:
	var closed := points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, color, width, true)

func _text(pos: Vector2, text: String, size: int, color: Color, font: Font = null, align := HORIZONTAL_ALIGNMENT_CENTER, width := -1.0) -> void:
	var f: Font = font if font else body_font
	var w := width if width > 0 else 400.0
	var x := pos.x - (w * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else (w if align == HORIZONTAL_ALIGNMENT_RIGHT else 0.0))
	draw_string_outline(f, Vector2(x, pos.y), text, align, w, size, 4 if size >= 18 else 2, Color(0, 0, 0, 0.55 if size >= 18 else 0.4))
	draw_string(f, Vector2(x, pos.y), text, align, w, size, color)

func _pie(center: Vector2, radius: float, fraction: float, color: Color) -> void:
	# Cooldown shade: covers the remaining fraction, clockwise from 12 o'clock.
	if fraction <= 0.02: return
	var points := PackedVector2Array([center])
	var steps := maxi(3, int(40 * fraction))
	for i in range(steps + 1):
		var a := -PI / 2 + TAU * fraction * float(i) / steps
		points.append(center + Vector2(cos(a), sin(a)) * radius)
	draw_colored_polygon(points, color)

func _rule(from: Vector2, to: Vector2) -> void:
	# Thin bronze rule with diamond end caps.
	draw_line(from, to, BRONZE_DIM, 1.5, true)
	draw_colored_polygon(_diamond(to, 4, 4), BRONZE)
	draw_colored_polygon(_diamond(from, 4, 4), BRONZE)

# --- Relic crest, wave and target ---------------------------------------------

func _draw_crest(c: Vector2, building: bool) -> void:
	var objective = arena.objective
	var fraction := clampf(float(objective.health) / maxf(1.0, objective.max_health), 0.0, 1.0)
	var ring := RELIC.lerp(BLOOD_BRIGHT, clampf((0.4 - fraction) / 0.3, 0.0, 1.0))
	_rule(c + Vector2(-58, 0), c + Vector2(-250, 0))
	_rule(c + Vector2(58, 0), c + Vector2(250, 0))
	_text(c + Vector2(-150, -8), "RELIC  %d" % objective.health, 15, ring, title_font)
	var wave_text := "WAVE %d / %d" % [arena.progression.wave, arena.wave_count]
	_text(c + Vector2(150, -8), wave_text, 15, BONE, title_font)
	# Health ring around the crest, open at the bottom.
	var start := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)
	draw_arc(c, 46, start, start + sweep, 48, Color(0, 0, 0, 0.6), 7, true)
	draw_arc(c, 46, start, start + sweep * fraction, 48, ring, 5, true)
	var shield := PackedVector2Array([c + Vector2(0, -38), c + Vector2(30, -24), c + Vector2(26, 14), c + Vector2(0, 38), c + Vector2(-26, 14), c + Vector2(-30, -24)])
	draw_colored_polygon(shield, IRON)
	_outline(shield, BRONZE, 2.0)
	var inner := PackedVector2Array()
	for p in shield: inner.append(c + (p - c) * 0.8)
	_outline(inner, BRONZE_DIM, 1.0)
	var glow := 0.75 + 0.25 * sin(_time * 2.0)
	draw_colored_polygon(_diamond(c + Vector2(0, -2), 11, 17), Color(ring, 0.9 * glow))
	draw_colored_polygon(_diamond(c + Vector2(-3, -6), 4, 7), Color(1, 1, 1, 0.35))
	var under := c + Vector2(0, 66)
	if building:
		var seconds := ceili(arena.build_remaining)
		_text(under, "BUILD  %d:%02d" % [seconds / 60, seconds % 60], 20, BONE, title_font)
		_text(under + Vector2(0, 20), "%d skeletons incoming" % arena.progression.enemy_count, 13, MUTED)
	elif arena.round_state == RoundState.DEFENDING:
		_text(under, "%d  REMAIN" % arena.enemy_wave.living_enemies(), 20, BONE, title_font)

func _draw_corner_title() -> void:
	_text(Vector2(28, 40), arena.level_name().split("/")[0].strip_edges().to_upper(), 16, BONE, title_font, HORIZONTAL_ALIGNMENT_LEFT)
	var own = arena.relic_for(multiplayer.get_unique_id())
	_text(Vector2(28, 60), own.hud_status(multiplayer.get_unique_id()).replace(own.display_name().to_upper() + "  ·  ", ""), 12, MUTED, null, HORIZONTAL_ALIGNMENT_LEFT)
	if Session.players.size() > 1:
		_text(Vector2(28, 78), "%d defenders" % Session.players.size(), 12, MUTED, null, HORIZONTAL_ALIGNMENT_LEFT)

func _draw_target(c: Vector2, actor: Node3D) -> void:
	var target = arena.enemy_wave.nearest_enemy(actor.global_position, 6.0) if actor.health > 0 else null
	if target == null: return
	var w := 180.0
	var fraction := clampf(float(target.health) / maxf(1.0, target.max_health), 0.0, 1.0)
	_text(c, target.display_name.to_upper(), 14, BONE, title_font)
	var bar := Rect2(c + Vector2(-w * 0.5, 8), Vector2(w, 5))
	draw_rect(bar.grow(1), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(bar.position, Vector2(w * fraction, 5)), Color("c9a463"))
	var y := 30.0
	for mark in target.marks:
		if not target.has_mark(mark): continue
		_text(c + Vector2(0, y), "BLEEDING" if mark == "bleed" else str(mark).to_upper(), 11, target.MARK_COLORS.get(mark, BONE) if mark != "bleed" else BLOOD_BRIGHT, title_font)
		y += 14.0

# --- Ability bar and Essence orb --------------------------------------------------

func _draw_bar(c: Vector2, actor: Node3D, peer: int) -> void:
	var relic = arena.relic_for(peer)
	var alive: bool = actor.health > 0
	# Backing plate: one iron band with bronze trim that the slots and orb sit in.
	var plate := PackedVector2Array([c + Vector2(-236, -34), c + Vector2(236, -34), c + Vector2(256, 36), c + Vector2(-256, 36)])
	draw_colored_polygon(plate, Color(IRON, 0.88))
	draw_line(plate[0], plate[1], BRONZE, 2.0, true)
	draw_line(plate[0], plate[3], BRONZE_DIM, 1.5, true)
	draw_line(plate[1], plate[2], BRONZE_DIM, 1.5, true)
	# Health: a belt across the top of the plate, behind the orb.
	var health_fraction := clampf(float(actor.health) / maxf(1.0, actor.stats.max_health), 0.0, 1.0)
	var belt := Rect2(c + Vector2(-226, -52), Vector2(452, 9))
	draw_rect(belt.grow(2), Color(0, 0, 0, 0.75))
	draw_rect(Rect2(belt.position, Vector2(belt.size.x * health_fraction, belt.size.y)), Color("b8433a") if health_fraction > 0.3 else BLOOD_BRIGHT.lerp(Color.WHITE, 0.3 * (0.5 + 0.5 * sin(_time * 8.0))))
	draw_rect(Rect2(belt.position, Vector2(belt.size.x * health_fraction, 2)), Color(1, 1, 1, 0.18))
	_text(belt.position + Vector2(0, -6), "%d" % actor.health if alive else "FALLEN", 13, BONE, title_font, HORIZONTAL_ALIGNMENT_LEFT)
	var shock: float = maxf(0.0, float(arena.abilities.ready_at.get(peer, 0)) - arena.now()) if Session.is_host() else arena.abilities.client_cooldown
	var shock_total: float = arena.progression.stats_for(peer).shockwave_cooldown
	var accent: Color = relic.accent()
	var meter: Dictionary = relic.meter(peer)
	_slot("shock", c + Vector2(-176, 4), "Q", shock / shock_total, shock, alive, STEEL)
	# The relic's own slots: the first sits left of the orb, the rest to the right.
	var positions := [Vector2(-104, 4), Vector2(104, 4), Vector2(176, 4)]
	var slots: Array = relic.ability_slots(peer)
	for i in range(mini(slots.size(), positions.size())):
		var slot: Dictionary = slots[i]
		var cooldown := float(slot.get("cooldown", 0.0))
		var total := maxf(0.01, float(slot.get("total", 1.0)))
		var cost := "%d" % roundi(float(slot.cost)) if slot.has("cost") else ""
		_slot(str(slot.kind), c + positions[i], str(slot.key), cooldown / total, cooldown, alive and bool(slot.get("usable", true)), accent, cost)
	if not meter.is_empty(): _orb(c + Vector2(0, -6), relic, peer, float(meter.value), alive)
	if not relic.feedback.is_empty():
		_text(c + Vector2(0, -92), relic.feedback, 15, accent.lightened(0.25), title_font)

func _slot(kind: String, c: Vector2, key: String, fraction: float, seconds: float, usable: bool, accent: Color, cost := "") -> void:
	var ready := usable and seconds <= 0.0
	if ready and not _was_ready.get(kind, true): _ready_flash[kind] = 0.45
	_was_ready[kind] = ready
	var half := SLOT * 0.5
	var shape := _octagon(c, half, 10)
	draw_colored_polygon(shape, IRON_LIGHT if ready else IRON)
	_outline(_octagon(c, half - 5, 7), BRONZE_DIM, 1.0)
	var icon_color := accent if ready else Color(accent.lerp(MUTED, 0.6), 0.55)
	_icon(kind, c + Vector2(0, -3), icon_color)
	_pie(c, half - 3, clampf(fraction, 0.0, 1.0), Color(0, 0, 0, 0.62))
	if seconds > 0.0: _text(c + Vector2(0, 7), "%d" % ceili(seconds) if seconds >= 1.0 else "%.1f" % seconds, 20, BONE, title_font)
	var flash: float = _ready_flash.get(kind, 0.0)
	_outline(shape, BRONZE.lerp(accent, 0.6) if ready else BRONZE_DIM, 2.0 + flash * 6.0)
	if flash > 0.0: _outline(_octagon(c, half + 6 * (1.0 - flash / 0.45), 12), Color(accent, flash / 0.45), 2.0)
	_key_plate(c + Vector2(0, half + 1), key, ready)
	if not cost.is_empty():
		draw_circle(c + Vector2(half - 6, -half + 6), 9, BLOOD_DARK if not usable else BLOOD)
		_text(c + Vector2(half - 6, -half + 10), cost, 10, BONE, title_font)

func _key_plate(c: Vector2, key: String, lit: bool) -> void:
	var w := 14.0 + key.length() * 7.0
	var rect := Rect2(c - Vector2(w * 0.5, 9), Vector2(w, 16))
	draw_rect(rect, Color("1c1612"))
	draw_rect(rect, BRONZE if lit else BRONZE_DIM, false, 1.0)
	_text(c + Vector2(0, 4), key, 10, BONE if lit else MUTED, title_font)

## Build phase (Blood Trial): the Essence orb beside the build panel, previewing what the selected defense drains.
func _draw_build_purse(c: Vector2, peer: int) -> void:
	var relic = arena.relic_for(peer)
	var meter: Dictionary = relic.meter(peer)
	if meter.is_empty(): return
	var essence := float(meter.value)
	var cost := float(arena.builder.cost_of(arena.builder.selected)) if arena.builder.is_building() else 0.0
	_orb(c, relic, peer, essence, true, cost)
	var label := str(meter.name)
	var color := MUTED
	if cost > 0.0:
		label = "−%d  →  %d" % [roundi(cost), roundi(essence - cost)] if essence >= cost else "NEED %d" % roundi(cost)
		color = BONE if essence >= cost else BLOOD_BRIGHT
	_text(c + Vector2(0, ORB + 26), label, 14, color, title_font)

func _orb(c: Vector2, relic: Node, peer: int, essence: float, alive: bool, build_cost := -1.0) -> void:
	var build := build_cost >= 0.0
	var meter: Dictionary = relic.meter(peer)
	var top_value := maxf(1.0, float(meter.get("max", 100.0)))
	var tide: float = float(meter.get("active", 0.0)) if not build else 0.0
	var tide_total: float = maxf(0.01, float(meter.get("active_max", 1.0)))
	var threshold: float = float(meter.get("threshold", -1.0))
	var has_ultimate := threshold >= 0.0
	var level := clampf(tide / tide_total if tide > 0.0 else essence / top_value, 0.0, 1.0)
	var ready := has_ultimate and alive and tide <= 0.0 and level >= threshold and not build
	# Liquid colours follow the relic: Blood stays as drawn, other relics tint from their accent.
	var liquid: Color = BLOOD if relic.id() == "blood" else relic.accent()
	var liquid_dark: Color = BLOOD_DARK if relic.id() == "blood" else relic.accent().darkened(0.8)
	var liquid_bright: Color = BLOOD_BRIGHT if relic.id() == "blood" else relic.accent().lightened(0.3)
	if not build:
		if ready and not _was_ready.get("tide", true): _ready_flash["tide"] = 0.6
		_was_ready["tide"] = ready
	if ready or tide > 0.0:
		var pulse := 0.5 + 0.5 * sin(_time * (6.0 if tide > 0.0 else 3.0))
		for i in range(4): draw_circle(c, ORB + 4 + i * 4, Color(liquid_bright, (0.12 - i * 0.025) * (0.6 + 0.4 * pulse)))
	draw_circle(c, ORB + 5, IRON)
	draw_circle(c, ORB, Color("0b0507"))
	# Liquid: horizontal strips clipped to the glass, darker toward the bottom, under a moving surface line.
	var surface := c.y + ORB - 2.0 * ORB * level
	var top := liquid_bright if tide > 0.0 else liquid
	if level > 0.01:
		_orb_fill(c, surface, c.y + ORB, func(y: float) -> Color: return liquid_dark.lerp(top, clampf(1.0 - (y - (c.y - ORB)) / (2.0 * ORB), 0.0, 1.0) * 0.9 + 0.1))
		var line := PackedVector2Array()
		var half := _orb_half(c, surface)
		for i in range(25):
			var x := lerpf(c.x - half, c.x + half, i / 24.0)
			var edge := 1.0 - pow(absf(x - c.x) / maxf(1.0, half), 4.0) # calm at the glass
			var wave := (sin(x * 0.09 + _time * 2.4) * 2.2 + sin(x * 0.05 - _time * 1.7) * 1.4) * edge
			line.append(Vector2(x, minf(surface + wave, c.y + ORB - 2.0)))
		if line.size() >= 2: draw_polyline(line, top.lerp(Color.WHITE, 0.25), 2.0, true)
	if build and build_cost > 0.0:
		# The slice the selected defense would spend: pale and pulsing when affordable, a red rim when not.
		var after := clampf((essence - build_cost) / top_value, 0.0, 1.0)
		if essence >= build_cost: _orb_band(c, after, level, Color(1.0, 0.86, 0.8, 0.28 + 0.14 * sin(_time * 5.0)))
		else: draw_arc(c, ORB + 2, 0, TAU, 72, Color(BLOOD_BRIGHT, 0.55 + 0.45 * sin(_time * 7.0)), 5.0, true)
	if tide > 0.0:
		for i in range(3):
			var a := _time * (2.0 + i) + i * 2.1
			draw_arc(c, ORB * (0.35 + i * 0.2), a, a + 1.4, 16, Color(1, 0.75, 0.6, 0.35), 2.0, true)
	# Threshold notches where the ultimate becomes available.
	if has_ultimate:
		var notch_y := c.y + ORB - 2.0 * ORB * threshold
		var dx := sqrt(maxf(0.0, ORB * ORB - pow(notch_y - c.y, 2)))
		draw_line(Vector2(c.x - dx - 7, notch_y), Vector2(c.x - dx + 5, notch_y), BRONZE, 2.0)
		draw_line(Vector2(c.x + dx - 5, notch_y), Vector2(c.x + dx + 7, notch_y), BRONZE, 2.0)
		draw_line(Vector2(c.x - dx + 6, notch_y), Vector2(c.x + dx - 6, notch_y), Color(BRONZE, 0.18), 1.0)
	# Glass and rim.
	draw_arc(c, ORB - 9, deg_to_rad(200), deg_to_rad(250), 12, Color(1, 1, 1, 0.22), 4.0, true)
	var flash: float = _ready_flash.get("tide", 0.0)
	draw_arc(c, ORB + 2, 0, TAU, 72, BRONZE.lerp(liquid_bright, 0.5) if ready else BRONZE, 4.0 + flash * 8.0, true)
	draw_arc(c, ORB + 7, 0, TAU, 72, BRONZE_DIM, 1.5, true)
	if tide > 0.0:
		_text(c + Vector2(0, 2), str(meter.get("active_name", "")), 13, BONE, title_font)
		_text(c + Vector2(0, 22), "%.1f" % tide, 18, BONE, title_font)
	else:
		_text(c + Vector2(0, 10), "%d" % roundi(essence), 26, BONE, title_font)
	if not build and has_ultimate: _key_plate(c + Vector2(0, ORB + 6), "R", ready)
	elif not build: _text(c + Vector2(0, ORB + 10), str(meter.get("name", "")), 10, MUTED, title_font)

## Half the width of the orb's glass at height y.
func _orb_half(c: Vector2, y: float) -> float:
	var r := ORB - 2.0
	return sqrt(maxf(0.0, r * r - pow(clampf(y - c.y, -r, r), 2.0)))

## Fills the glass between two heights with one-pixel strips (robust at any level, unlike a polygon).
func _orb_fill(c: Vector2, from_y: float, to_y: float, color_at: Callable) -> void:
	var y := maxf(from_y, c.y - ORB + 2.0)
	var last := minf(to_y, c.y + ORB - 2.0)
	while y <= last:
		var half := _orb_half(c, y)
		if half > 0.5: draw_rect(Rect2(c.x - half, y, half * 2.0, 1.0), color_at.call(y))
		y += 1.0

## Fills the part of the orb between two levels (0 = empty, 1 = full).
func _orb_band(c: Vector2, low: float, high: float, color: Color) -> void:
	if high - low < 0.02: return
	var top := c.y + ORB - 2.0 * ORB * high
	var bottom := c.y + ORB - 2.0 * ORB * low
	_orb_fill(c, top, bottom, func(_y: float) -> Color: return color)
	var half := _orb_half(c, top)
	draw_line(Vector2(c.x - half, top), Vector2(c.x + half, top), Color(color, 0.9), 1.5)

func _icon(kind: String, c: Vector2, color: Color) -> void:
	match kind:
		"shock":
			for i in range(3):
				var r := 7.0 + i * 6.0
				draw_arc(c + Vector2(0, 10), r, deg_to_rad(-140), deg_to_rad(-40), 12, Color(color, 1.0 - i * 0.22), 3.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-3, 12), c + Vector2(3, 12), c + Vector2(0, 4)]), color)
		"sweep":
			draw_arc(c + Vector2(2, 4), 15, deg_to_rad(150), deg_to_rad(390), 24, color, 5.0, true)
			draw_arc(c + Vector2(2, 4), 9, deg_to_rad(170), deg_to_rad(370), 18, Color(color, 0.5), 2.0, true)
			draw_colored_polygon(_diamond(c + Vector2(-12, -6), 3, 3), color)
		"oath":
			var shield := PackedVector2Array([c + Vector2(-13, -13), c + Vector2(13, -13), c + Vector2(12, 3), c + Vector2(0, 15), c + Vector2(-12, 3)])
			_outline(shield, color, 2.5)
			var drop := PackedVector2Array([c + Vector2(0, -8)])
			for i in range(13):
				var a := deg_to_rad(-30 + 240.0 * i / 12.0)
				drop.append(c + Vector2(0, 3) + Vector2(cos(a), sin(a)) * 6.0)
			draw_colored_polygon(drop, color)
		"raise":
			# A hand rising from a grave line.
			draw_line(c + Vector2(-14, 12), c + Vector2(14, 12), color, 3.0, true)
			draw_rect(Rect2(c + Vector2(-5, -2), Vector2(10, 13)), color)
			for i in range(4):
				var x := -5.0 + i * 3.3
				draw_line(c + Vector2(x + 1, -2), c + Vector2(x + 1 + (i - 1.5) * 1.2, -12 + absf(i - 1.5) * 2.5), color, 2.5, true)
		"haunt":
			var ward := PackedVector2Array([c + Vector2(-13, -13), c + Vector2(13, -13), c + Vector2(12, 3), c + Vector2(0, 15), c + Vector2(-12, 3)])
			_outline(ward, color, 2.5)
			draw_circle(c + Vector2(0, -2), 6.5, color)
			draw_circle(c + Vector2(-2.4, -3), 1.6, IRON)
			draw_circle(c + Vector2(2.4, -3), 1.6, IRON)
		"charge":
			for i in range(3):
				var x := -12.0 + i * 9.0
				draw_polyline(PackedVector2Array([c + Vector2(x, -11), c + Vector2(x + 9, 0), c + Vector2(x, 11)]), Color(color, 0.5 + i * 0.25), 3.5, true)

# --- Run upgrades and the Covenant ------------------------------------------

func _draw_sockets(origin: Vector2, peer: int) -> void:
	var picks: Array = arena.progression.picks.get(peer, [])
	if not arena.is_trial():
		if not picks.is_empty(): _text(origin + Vector2(0, 40), "%d Awakenings" % picks.size(), 13, MUTED, title_font, HORIZONTAL_ALIGNMENT_LEFT)
		return
	if arena.relic_for(peer).id() != "blood":
		var names: Array[String] = []
		for card in picks: names.append(CardCatalog.title(str(card)))
		_text(origin + Vector2(-2, -6), "UPGRADES", 13, MUTED, title_font, HORIZONTAL_ALIGNMENT_LEFT)
		_text(origin + Vector2(-2, 14), ", ".join(names) if not names.is_empty() else "none yet", 12, BONE if not names.is_empty() else MUTED, title_font, HORIZONTAL_ALIGNMENT_LEFT, 320.0)
		return
	var knight := ""
	var defense := ""
	for card in picks:
		if CardCatalog.side(str(card)) == "knight" and knight.is_empty(): knight = CardCatalog.title(str(card))
		if CardCatalog.side(str(card)) == "defense" and defense.is_empty(): defense = CardCatalog.title(str(card))
	var covenant := not knight.is_empty() and not defense.is_empty()
	var a := origin + Vector2(18, 26)
	var b := origin + Vector2(118, 26)
	_text(origin + Vector2(-2, -6), "BLOOD COVENANT" if covenant else "UPGRADES", 13, BLOOD_BRIGHT if covenant else MUTED, title_font, HORIZONTAL_ALIGNMENT_LEFT)
	var link_color := Color(BLOOD_BRIGHT, 0.6 + 0.4 * sin(_time * 3.0)) if covenant else Color(BRONZE_DIM, 0.7)
	for i in range(5):
		var t := (i + 0.5) / 5.0
		draw_circle(a.lerp(b, t), 3.0 if covenant else 2.0, link_color)
	for entry in [[a, knight, BLOOD, "KNIGHT"], [b, defense, DEFENSE, "DEFENSE"]]:
		var p: Vector2 = entry[0]
		var filled: bool = not str(entry[1]).is_empty()
		var accent: Color = entry[2]
		draw_colored_polygon(_diamond(p, 17, 17), IRON)
		_outline(_diamond(p, 17, 17), BRONZE if filled else BRONZE_DIM, 2.0)
		if filled:
			draw_colored_polygon(_diamond(p, 10, 10), accent)
			draw_colored_polygon(_diamond(p + Vector2(-3, -3), 3, 3), Color(1, 1, 1, 0.45))
		_text(p + Vector2(0, 34), str(entry[1]) if filled else str(entry[3]), 12, BONE if filled else MUTED, title_font)
