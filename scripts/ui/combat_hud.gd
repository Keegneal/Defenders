extends Control
## Warrior HUD: shared objective, path ability, health and construction supplies.
## Presentation only; every value is read from the existing host-owned state.
## Replaces the boxed panels while it is enabled (GameHud.modern).

const Path = preload("res://scripts/warrior_path.gd")
const IRON := Color("120e0c")
const BRONZE := Color("b48a4f")
const BRONZE_DIM := Color("5e4a32")
const BONE := Color("eadfc8")
const MUTED := Color("9b8f7b")
const BLOOD := Color("d6233f")
const BLOOD_BRIGHT := Color("ff4a5f")
const STEEL := Color("9fd3f5")
const RELIC := Color("86d4e3")

var arena: Node
var title_font: Font
var body_font: Font
var _ready_flash := {} # ability -> seconds of "ready" flash left
var _was_ready := {}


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
	_lane_time -= delta
	for key in _ready_flash.keys(): _ready_flash[key] = maxf(0.0, _ready_flash[key] - delta)
	queue_redraw()

const GLYPHS := preload("res://assets/grim_hud/sigils.svg")
const PORTRAIT := preload("res://assets/grim_hud/hud-warrior.png")
const FOES := [
	preload("res://assets/grim_hud/hud-skeleton.png"),
	preload("res://assets/grim_hud/hud-imp.png"),
	preload("res://assets/grim_hud/hud-puglin.png")]
const BUILDS := {
	"barricade": preload("res://assets/grim_hud/hud-barricade.png"),
	"ballista": preload("res://assets/grim_hud/hud-ballista.png")}
const GOLD := Color("f5ce82")
const INK := Color("100e17")
const FIRE := Color("ff9f59")
const CRITICAL := 0.25
var build_message := ""
var invalid_build := false
var _lane_time := 0.0
var _walls := {}

func _draw() -> void:
	if not arena or not Session.started: return
	var peer := multiplayer.get_unique_id()
	var actor = arena.actors.get(peer)
	if actor == null: return
	var screen := get_viewport_rect().size
	var building: bool = arena.round_state == RoundState.BUILDING
	var path: Dictionary = Path.PATHS.get(arena.relic_id_for(peer), Path.PATHS.knight)
	_objective()
	_wave(screen.x, building)
	_hero(Vector2(76, screen.y - 82), actor, path)
	if building:
		_construction(screen, peer)
	else:
		_draw_target(Vector2(screen.x * 0.5, 112), actor)
		_draw_skill_target(peer)
		_combat(screen, actor, peer, path)
	if not arena.is_trial() and not arena.progression.picks.get(peer, []).is_empty():
		_text(Vector2(28, screen.y - 155), arena.progression.summary(peer), 14, BONE, body_font, HORIZONTAL_ALIGNMENT_LEFT, 460)

func _paint(p: Vector2, w: float, h: float, tint := INK) -> void:
	# Broken edges keep the backing legible on both grass and stone.
	var strip := PackedVector2Array()
	for v in [Vector2(-5,3), Vector2(w*0.37,0), Vector2(w-17,2), Vector2(w+8,-1),
			Vector2(w-5,6), Vector2(w,5), Vector2(w-12,h*0.54), Vector2(w+2,h*0.4),
			Vector2(w-16,h-4), Vector2(w-1,h-2), Vector2(w*0.6,h), Vector2(12,h-1),
			Vector2(-4,h+2), Vector2(5,h-5), Vector2(-3,h*0.7), Vector2(3,8)]:
		strip.append(p + v)
	draw_colored_polygon(strip, Color(tint,0.92))
	draw_line(p + Vector2(6,h+3), p + Vector2(w*0.65,h+1),Color(tint,0.72),1.4,true)

func _meter(p: Vector2, w: float, h: float, ratio: float, tint: Color) -> void:
	var fill := clampf(ratio,0,1) * w
	draw_rect(Rect2(p,Vector2(w,h)).grow(2),INK)
	draw_rect(Rect2(p,Vector2(w,h)),Color("382735"))
	if fill <= 0: return
	draw_rect(Rect2(p,Vector2(fill,h)),tint.darkened(0.36))
	draw_rect(Rect2(p,Vector2(fill,h*0.72)),tint)
	draw_rect(Rect2(p,Vector2(fill,1.5)),tint.lightened(0.52))

func _seal(c: Vector2, r: float, accent: Color) -> void:
	draw_circle(c,r+5,INK,true,-1,true)
	draw_circle(c,r,accent.darkened(0.79),true,-1,true)
	draw_arc(c,r,0,TAU,64,BRONZE,2,true)
	draw_arc(c,r-4,0,TAU,64,accent.darkened(0.29),1,true)
	for i in range(20):
		var dir := Vector2.RIGHT.rotated(i*TAU/20.0)
		if i%5 == 0:
			draw_colored_polygon(_diamond(c+dir*(r+1),4,4),GOLD)
		else:
			draw_line(c+dir*(r+1),c+dir*(r+3),BRONZE,1.5,true)

func _glyph(index: int, c: Vector2, radius: float, color := Color.WHITE) -> void:
	draw_texture_rect_region(GLYPHS,Rect2(c-Vector2.ONE*radius,Vector2.ONE*radius*2),
		Rect2(index*128,0,128,128),color)

# Report the weakest permanent wall nearest each active enemy route.
func _scan_walls() -> void:
	_walls.clear()
	var lanes: Array = arena.active_lanes()
	for lane in lanes: _walls[str(lane.name).trim_suffix("Lane")] = -1.0
	for wall in arena.builder.placed.values():
		if wall.kind != "barricade" or wall.is_shield or wall.health <= 0: continue
		var nearest := INF
		var key := ""
		for lane in lanes:
			if not lane is Path3D or not lane.curve: continue
			var p: Vector3 = lane.to_local(wall.global_position)
			var d := p.distance_squared_to(lane.curve.get_closest_point(p))
			if d < nearest:
				nearest = d
				key = str(lane.name).trim_suffix("Lane")
		if key.is_empty(): continue
		var ratio := float(wall.health) / maxf(1,wall.max_health)
		if _walls[key] < 0 or ratio < _walls[key]: _walls[key] = ratio

func _objective() -> void:
	var obj = arena.objective
	var life := float(obj.health) / maxf(1,obj.max_health)
	var tint := FIRE if life <= CRITICAL else RELIC
	_paint(Vector2(37,26),290,62)
	_meter(Vector2(100,64),195,10,life,tint)
	_text(Vector2(101,54),"RELIC",19,tint,title_font,HORIZONTAL_ALIGNMENT_LEFT)
	_text(Vector2(295,54),"%d / %d" % [obj.health,obj.max_health],18,BONE,body_font,HORIZONTAL_ALIGNMENT_RIGHT)
	_seal(Vector2(60,57),32,tint)
	_glyph(4,Vector2(60,57),26)
	if _lane_time <= 0:
		_scan_walls()
		_lane_time = 0.15
	var y := 102.0
	for lane in _walls:
		var ratio: float = _walls[lane]
		var critical := ratio >= 0 and ratio <= CRITICAL
		var color := FIRE if critical else BONE
		_paint(Vector2(32,y),238,31,Color("791e1e") if critical else INK)
		draw_colored_polygon(_diamond(Vector2(46,y+16),5,7),color if ratio >= 0 else MUTED)
		_text(Vector2(60,y+21),str(lane).to_upper(),15,color,title_font,HORIZONTAL_ALIGNMENT_LEFT,95)
		var label := "NO WALL" if ratio < 0 else ("!  " if critical else "") + "%d%%" % ceili(ratio*100)
		_text(Vector2(246,y+21),label,15,color if ratio>=0 else Color("c6bbae"),body_font,HORIZONTAL_ALIGNMENT_RIGHT)
		if ratio >= 0: _meter(Vector2(61,y+26),183,3,ratio,color if critical else BRONZE)
		y += 37

func _wave(w: float, building: bool) -> void:
	var right := HORIZONTAL_ALIGNMENT_RIGHT
	_paint(Vector2(w-252,24),230,77)
	_text(Vector2(w-46,51),"WAVE  %d / %d" % [arena.progression.wave,arena.wave_count],20,GOLD,title_font,right)
	var seconds := maxi(0,ceili(arena.build_remaining))
	var phase := "BUILD   %d:%02d" % [seconds/60,seconds%60] if building else "%d LEFT" % arena.enemy_wave.living_enemies()
	_text(Vector2(w-46,87),phase,30,FIRE if building and seconds<=5 else BONE,title_font,right)
	if building:
		_paint(Vector2(w-304,109),279,49)
		for i in range(3):
			var p := Vector2(w-300+87*i,110)
			draw_texture_rect(FOES[i],Rect2(p,Vector2(44,44)),false)
			_text(p+Vector2(60,30),str(arena.progression.roster.count(i)),19,BONE)
	else:
		_text(Vector2(w-43,127),arena.level_name().split("/")[0].strip_edges().to_upper(),16,BONE,title_font,right)
	if Session.players.size()>1:
		_text(Vector2(w-38,182 if building else 151),"%d DEFENDERS" % Session.players.size(),14,BONE,title_font,right)

func _hero(c: Vector2, actor: Node, path: Dictionary) -> void:
	var ratio := float(actor.health)/maxf(1,actor.stats.max_health)
	_paint(c+Vector2(-7,-39),286,83)
	_seal(c,46,Color(path.accent))
	draw_texture_rect(PORTRAIT,Rect2(c-Vector2(40,42),Vector2(80,80)),false)
	_text(c+Vector2(58,-12),path.title.to_upper(),19,Color(path.accent),title_font,HORIZONTAL_ALIGNMENT_LEFT)
	_meter(c+Vector2(58,-3),192,14,ratio,BLOOD_BRIGHT if ratio<=CRITICAL else BLOOD)
	_text(c+Vector2(58,33),"%d / %d  HP" % [actor.health,actor.stats.max_health] if actor.health>0 else "FALLEN",16,BONE,body_font,HORIZONTAL_ALIGNMENT_LEFT)

func _construction(s: Vector2, peer: int) -> void:
	var mid := Vector2(s.x*0.5,s.y-93)
	var purse: float = arena.relic_for(peer).balance(peer)
	if arena.is_trial(): _defense_slots(mid, int(purse), false)
	for i in range(0 if arena.is_trial() else 2):
		var kind := "barricade" if i==0 else "ballista"
		var p := mid + Vector2(-210+218*i,-33)
		var cost: int = arena.builder.cost_of(kind)
		var selected: bool = arena.builder.selected == kind
		var tint := FIRE if purse < cost else (GOLD if selected else BONE)
		_paint(p,207,65,Color("613423") if selected else INK)
		draw_texture_rect(BUILDS[kind],Rect2(p+Vector2(3,3),Vector2(58,58)),false,Color.WHITE if purse>=cost else Color("a68a80"))
		_text(p+Vector2(64,27),kind.to_upper(),17,tint,title_font,HORIZONTAL_ALIGNMENT_LEFT)
		_key_plate(p+Vector2(76,46),str(i+1),true)
		_text(p+Vector2(99,51),"%d" % cost if cost else "Free",16,tint,body_font,HORIZONTAL_ALIGNMENT_LEFT)
		if selected: _rule(p+Vector2(5,64),p+Vector2(189,64))
	var rows := build_message.split("\n")
	for i in range(rows.size()):
		_text(mid+Vector2(0,-51-(rows.size()-1-i)*22),rows[i],16,FIRE if invalid_build else BONE)
	_text(mid+Vector2(0,69),"WASD  Move     X  Reclaim     H  Controls     Esc  Menu",15,BONE)
	var right := HORIZONTAL_ALIGNMENT_RIGHT
	_paint(Vector2(s.x-295,s.y-126),274,91)
	var cost_now: int = arena.builder.cost_of(arena.builder.selected) if arena.builder.is_building() else 0
	var label := "%d / %d DEFENSES" % [arena.builder.placed.size(),arena.builder.LIMIT]
	if arena.is_trial():
		label = "%d SUPPLIES" % int(purse)
		if cost_now>0: label = "%d → %d" % [int(purse),int(purse)-cost_now] if purse>=cost_now else "NEED %d MORE" % (cost_now-int(purse))
	_text(Vector2(s.x-50,s.y-90),label,22,FIRE if purse<cost_now else GOLD,title_font,right)
	_text(Vector2(s.x-50,s.y-55),"[ G ]   START WAVE" if Session.is_host() else "WAITING FOR HOST",17,BONE,title_font,right)

func _combat(s: Vector2, actor: Node, peer: int, path: Dictionary) -> void:
	var origin := s-Vector2(246,90)
	var id: String = arena.relic_id_for(peer)
	var alive: bool = actor.health>0
	var q: float = arena.abilities.cooldown(peer)
	var charge: float = actor.charge_cooldown
	var blood := id=="blood_knight"
	var usable: bool = alive and (not blood or actor.health>15)
	_skill(origin,id,{"warlord":1,"blood_knight":2}.get(id,0),path.skill,"Q",q,path.cooldown,Color(path.accent),usable)
	_skill(origin+Vector2(159,0),"charge",3,"Charge","SHIFT",charge,actor.CHARGE_COOLDOWN,STEEL,alive)
	if blood: _text(origin-Vector2(0,52),"15 HP",15,BONE if usable else FIRE)
	if arena.builder.field_enabled() and alive:
		_field_controls(s, peer)
	elif not arena.abilities.feedback.is_empty():
		_text(Vector2(s.x/2,s.y-85),arena.abilities.feedback,17,BONE,title_font,HORIZONTAL_ALIGNMENT_CENTER,520)

func _field_controls(s: Vector2, peer: int) -> void:
	var b = arena.builder
	var purse := int(arena.relic_for(peer).balance(peer))
	var mid := Vector2(s.x * 0.5, s.y - 64)
	_paint(mid + Vector2(-108,-79),216,34)
	_text(mid + Vector2(0,-55),"%d SUPPLIES" % purse,18,GOLD,title_font)
	_defense_slots(mid, purse, true)
	if not b.is_building():
		var feedback: String = b.message if b._message_left > 0 else arena.abilities.feedback
		if not feedback.is_empty(): _text(mid+Vector2(0,-96),feedback,16,BONE,title_font)
		return
	var repair: bool = b.selected == "repair"
	var cost: int = b.cost_of(b.selected)
	var panel := Vector2(s.x-188,maxf(244, s.y*0.31))
	_paint(panel-Vector2(156,90),324,184)
	_rule(panel+Vector2(-143,-87),panel+Vector2(144,-87))
	_text(panel+Vector2(0,-54),"REPAIR WALL" if repair else SLOT_NAMES[b.selected],22,GOLD,title_font)
	var budget := "%d → %d supplies" % [purse,purse-cost] if purse>=cost else "Need %d more supplies" % (cost-purse)
	_text(panel+Vector2(0,-25),budget,16,BONE)
	if b.working:
		var progress: float = clampf(b.work_elapsed/b.WORK_SECONDS,0,1)
		_text(panel+Vector2(0,5),("Repairing" if repair else "Building")+"   %.1fs" % maxf(0,b.WORK_SECONDS-b.work_elapsed),16,GOLD)
		_meter(panel+Vector2(-121,17),242,9,progress,RELIC)
		_text(panel+Vector2(0,48),"Damage interrupts work",14,FIRE)
	elif not b.placement_reason.is_empty():
		var reason: String = b.placement_reason
		var cut := reason.rfind(" ",29) if reason.length()>30 else -1
		_text(panel+Vector2(0,8),reason.left(cut) if cut>0 else reason,15,FIRE)
		if cut>0: _text(panel+Vector2(0,30),reason.substr(cut+1),15,FIRE)
	else:
		_text(panel+Vector2(0,10),"LMB   %s   ·   %ds" % ["Repair" if repair else "Build",b.WORK_SECONDS],19,RELIC,title_font)
		if not repair: _text(panel+Vector2(0,39),b.zone_hint if b.selected in ["spikes","tar"] else "R   Rotate",15,BONE)
		else:
			var target = b.placed.get(b.repair_id)
			if target: _text(panel+Vector2(0,39),"%d → %d HP" % [target.health,target.max_health],15,BONE)
	_text(panel+Vector2(0,73),"Right click   Cancel",15,BONE)

const SLOT_NAMES := {"barricade":"BARRICADE","ballista":"BALLISTA","spikes":"SPIKE TRAP","tar":"TAR PIT","repair":"REPAIR"}

func _defense_slots(mid: Vector2, purse: int, combat: bool) -> void:
	var count := 5 if combat else 4
	var spacing := 110 if combat else 128
	for i in range(count):
		var kind: String = ["barricade","ballista","spikes","tar","repair"][i]
		var cost: int = arena.builder.cost_of(kind)
		var active: bool = arena.builder.selected == kind
		var c := mid + Vector2((i-(count-1)*0.5)*spacing,0)
		var half := spacing*0.5-3
		_paint(c-Vector2(half,40),2*half,82,Color("673d26") if active else INK)
		if active: _rule(c+Vector2(-half+4,40),c+Vector2(half-8,40))
		_key_plate(c+Vector2(-half+15,-21),"R" if kind=="repair" else str(i+1),active or purse>=cost)
		var center := c+Vector2(-2,-10)
		if kind == "repair":
			draw_line(center+Vector2(5,-8),center+Vector2(-12,11),BRONZE,5,true)
			draw_line(center+Vector2(-5,-15),center+Vector2(13,0),STEEL,11,true)
		elif kind == "spikes":
			for x in [-14,0,14]:
				var tip := center+Vector2(x,7)
				draw_colored_polygon(PackedVector2Array([tip+Vector2(-6,0),tip+Vector2(0,-29 if x==0 else -20),tip+Vector2(6,0)]),STEEL)
				draw_line(tip,tip+Vector2(5,0),BONE,3)
			draw_line(center+Vector2(-21,11),center+Vector2(21,11),BRONZE,5,true)
		elif kind == "tar":
			draw_set_transform(center+Vector2(0,8),0,Vector2(1,0.32))
			draw_circle(Vector2.ZERO,21,Color("673783"))
			draw_arc(Vector2.ZERO,19,0,TAU,24,Color("e2acff"),3,true)
			draw_set_transform(Vector2.ZERO)
			draw_colored_polygon(PackedVector2Array([center+Vector2(-8,0),center+Vector2(0,-20),center+Vector2(8,0)]),Color("b778ea"))
			draw_circle(center,8,Color("b778ea"))
			draw_circle(center+Vector2(-3,-2),2,BONE)
		else:
			draw_texture_rect(BUILDS[kind],Rect2(center-Vector2(23,23),Vector2(46,46)),false)
		_text(c+Vector2(half-19,-15),str(cost),15,GOLD if purse>=cost else FIRE)
		_text(c+Vector2(-2,29),SLOT_NAMES[kind],14,FIRE if cost>purse else (GOLD if active else BONE),title_font)

func _skill(c: Vector2, id: String, icon: int, label: String, key: String, left: float, total: float, tint: Color, usable: bool) -> void:
	var ready := usable and left<=0
	if ready and not _was_ready.get(id,true): _ready_flash[id] = 0.45
	_was_ready[id] = ready
	var flash: float = _ready_flash.get(id,0)
	_seal(c,36,tint if ready else MUTED)
	_glyph(icon,c,29,Color.WHITE if ready else Color("887d81"))
	if left>0:
		_pie(c,33,clampf(left/maxf(total,0.01),0,1),Color(INK,0.74))
		_text(c+Vector2(0,8),"%.1f" % left,22,BONE)
	if flash>0: draw_arc(c,41+10*(1-flash/0.45),0,TAU,48,Color(tint,flash/0.45),3,true)
	_key_plate(c+Vector2(0,35),key,ready)
	_text(c+Vector2(0,68),label.to_upper(),16,BONE if ready else Color("d6c9bb"),title_font)


func _diamond(center: Vector2, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([center + Vector2(0, -h), center + Vector2(w, 0), center + Vector2(0, h), center + Vector2(-w, 0)])

func _text(pos: Vector2, text: String, size: int, color: Color, font: Font = null, align := HORIZONTAL_ALIGNMENT_CENTER, width := -1.0) -> void:
	var f: Font = font if font else body_font
	var w := width if width > 0 else 400.0
	var x := pos.x - (w * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else (w if align == HORIZONTAL_ALIGNMENT_RIGHT else 0.0))
	draw_string_outline(f, Vector2(x, pos.y), text, align, w, size, 4, Color(0.035, 0.025, 0.05, 0.92))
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


func _draw_skill_target(peer: int) -> void:
	var target = arena.abilities.preview
	var camera: Camera3D = arena.player_camera.camera
	if not camera or not is_instance_valid(target) or target.health <= 0: return
	var point: Vector3 = target.global_position + Vector3.UP * 1.25
	if camera.is_position_behind(point): return
	var center := camera.unproject_position(point)
	var tint: Color = arena.relic_for(peer).accent()
	for side in [-1, 1]:
		var tip := center + Vector2(15 * side, 0)
		var offset := Vector2(8 * side, 0)
		var bracket := PackedVector2Array([tip + offset + Vector2.UP*8, tip, tip + offset + Vector2.DOWN*8])
		draw_polyline(bracket, IRON, 5.0, true)
		draw_polyline(bracket, tint, 2.5, true)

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


func _key_plate(c: Vector2, key: String, lit: bool) -> void:
	var w := 14.0 + key.length() * 9.0
	var rect := Rect2(c - Vector2(w * 0.5, 9), Vector2(w, 19))
	draw_rect(rect, Color("1c1612"))
	draw_rect(rect, BRONZE if lit else BRONZE_DIM, false, 1.0)
	_text(c + Vector2(0, 5), key, 13, BONE if lit else MUTED, title_font)
