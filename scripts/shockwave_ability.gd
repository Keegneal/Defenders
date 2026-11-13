extends Node3D
## Q sword cast. Host owns cooldowns, cast impacts and travelling wave hits.
const ANIMATION_SPEED := 1.4
const CAST_TIME := 2.9666667 / ANIMATION_SPEED
const IMPACT_TIME := (50.0 / 30.0) / ANIMATION_SPEED
const RANGE := 10.0
const SPEED := 16.0
const HALF_ARC := 35.0
const PUSH_SPEED := 8.5
const STAGGER_TIME := 0.7
const WAVE_SEGMENTS := 24
# Radial offset, height and color of the trail, crest and front edge.
const WAVE_PROFILE := [
	[-1.9, 0.10, Color(0.10, 0.35, 1.0, 0.0)],
	[-0.95, 0.16, Color(0.15, 0.50, 1.0, 0.32)],
	[-0.35, 0.30, Color(0.28, 0.80, 1.0, 0.68)],
	[0.0, 0.95, Color(0.78, 0.96, 1.0, 0.97)],
	[0.25, 0.14, Color(0.45, 0.86, 1.0, 0.0)],
]
var ready_at: Dictionary = {}
var casts: Dictionary = {}
var waves: Dictionary = {}
var effects: Dictionary = {}
var _wave_material: StandardMaterial3D
var serial := 0
var client_cooldown := 0.0
@onready var arena = get_parent()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_Q:
		if not Session.overlay_active and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
			cast_local()
			get_viewport().set_input_as_handled()

func cast_local() -> void:
	if arena.builder.is_building() or not Session.started or arena.round_state!=RoundState.DEFENDING: return
	if Session.is_host(): accept(multiplayer.get_unique_id(),arena.player_camera.yaw+PI,arena.round_serial)
	else: request_cast.rpc_id(1,arena.player_camera.yaw+PI,arena.round_serial)

@rpc("any_peer","call_remote","reliable")
func request_cast(yaw: float, epoch: int) -> void:
	if Session.is_host(): accept(multiplayer.get_remote_sender_id(),yaw,epoch)

func accept(peer: int,yaw: float,epoch: int) -> bool:
	if not Session.is_host() or not Session.started or arena.round_state!=RoundState.DEFENDING or epoch!=arena.round_serial or not is_finite(yaw): return false
	var actor=arena.actors.get(peer)
	if not actor or actor.health<=0 or not actor.grounded or actor.attack_remaining>0 or actor.cast_remaining>0 or arena.now()<float(ready_at.get(peer,0)): return false
	serial+=1
	ready_at[peer]=arena.now()+arena.progression.stats_for(peer).shockwave_cooldown
	casts[peer]={"start":arena.now(),"yaw":wrapf(yaw,-PI,PI),"serial":serial,"fired":false}
	arena.cancel_buffered_attack(peer)
	actor.show_cast(serial,wrapf(yaw,-PI,PI),CAST_TIME)
	return true

func simulate(delta: float) -> void:
	if not Session.is_host(): return
	if arena.round_state!=RoundState.DEFENDING:
		cancel_active()
		return
	for peer in casts.keys():
		var actor=arena.actors.get(peer)
		var cast:Dictionary=casts[peer]
		if not actor or actor.health<=0:
			casts.erase(peer)
			if actor: actor.cast_remaining=0
			continue
		var age:float=arena.now()-float(cast.start)
		if not cast.fired and age>=IMPACT_TIME:
			cast.fired=true
			var origin:Vector3=actor.global_position
			waves[str(cast.serial)]={"origin":origin,"yaw":cast.yaw,"age":0.0,"hits":{},"peer":peer}
		if age>=CAST_TIME: casts.erase(peer)
	for key in waves.keys():
		var wave:Dictionary=waves[key]
		var previous:float=float(wave.age)*SPEED
		wave.age+=delta
		var radius:float=minf(RANGE,float(wave.age)*SPEED)
		var direction:=Vector3(sin(wave.yaw),0,cos(wave.yaw))
		for enemy in arena.enemies.values():
			if not enemy.active or enemy.health<=0 or wave.hits.has(str(enemy.name)): continue
			var offset:Vector3=enemy.global_position-wave.origin
			var flat:=Vector3(offset.x,0,offset.z)
			var distance:=flat.length()
			if distance>radius+0.65 or distance<maxf(0,previous-0.65) or absf(offset.y)>3 or distance<0.01: continue
			if direction.dot(flat/distance)<cos(deg_to_rad(HALF_ARC)): continue
			var query:=PhysicsRayQueryParameters3D.create(wave.origin+Vector3.UP,enemy.global_position+Vector3.UP,1)
			if not get_world_3d().direct_space_state.intersect_ray(query).is_empty(): continue
			wave.hits[str(enemy.name)]=true
			var damage: int = arena.progression.stats_for(wave.peer).shockwave_damage
			enemy.damage(damage)
			arena.relic_for(wave.peer).on_shockwave_hit(enemy, wave.peer)
			enemy.knockback(flat / distance, STAGGER_TIME, PUSH_SPEED)
			arena.report_hit(wave.peer, enemy, enemy.global_position + Vector3.UP, damage)
		if float(wave.age)>RANGE/SPEED: waves.erase(key)

func cancel_active() -> void:
	casts.clear()
	waves.clear()
	for actor in arena.actors.values(): actor.cast_remaining=0
	for mesh in effects.values(): mesh.queue_free()
	effects.clear()

func reset() -> void:
	cancel_active()
	ready_at.clear()
	client_cooldown=0

func snapshot() -> Dictionary:
	var players:Dictionary={}
	for peer in arena.actors:
		var actor=arena.actors[peer]
		players[peer]={"serial":actor.cast_serial,"left":actor.cast_remaining,"yaw":actor.cast_yaw,"cooldown":maxf(0,float(ready_at.get(peer,0))-arena.now())}
	var visible_waves:Dictionary={}
	for key in waves:
		var wave:Dictionary=waves[key]
		visible_waves[key]={"origin":wave.origin,"yaw":wave.yaw,"age":wave.age}
	return {"players":players,"waves":visible_waves}

func apply_snapshot(state: Dictionary) -> void:
	waves=state.get("waves",{}).duplicate(true)
	for peer in state.get("players",{}):
		var actor=arena.actors.get(peer)
		if not actor: continue
		var cast:Dictionary=state.players[peer]
		actor.show_cast(int(cast.serial),float(cast.yaw),float(cast.left))
		actor.cast_remaining=float(cast.left)
		if peer==multiplayer.get_unique_id(): client_cooldown=float(cast.cooldown)

func hint() -> String:
	if arena.round_state!=RoundState.DEFENDING: return "Q  Shockwave • available during combat"
	var remaining:float=maxf(0,float(ready_at.get(multiplayer.get_unique_id(),0))-arena.now()) if Session.is_host() else client_cooldown
	return "Q  Shockwave • Ready" if remaining<=0 else "Q  Shockwave • %.1f s"%remaining

func _process(delta: float) -> void:
	if not Session.is_host():
		client_cooldown=maxf(0,client_cooldown-delta)
		for wave in waves.values(): wave.age+=delta
	for key in effects.keys():
		if not waves.has(key):
			effects[key].queue_free()
			effects.erase(key)
	for key in waves:
		if not effects.has(key):
			effects[key] = _create_wave_effect()
		_draw_wave(effects[key].mesh, waves[key])

func _create_wave_effect() -> MeshInstance3D:
	if not _wave_material:
		_wave_material = StandardMaterial3D.new()
		_wave_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_wave_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_wave_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_wave_material.vertex_color_use_as_albedo = true
	var instance := MeshInstance3D.new()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.material_override = _wave_material
	instance.mesh = ImmediateMesh.new()
	add_child(instance)
	return instance

func _draw_wave(mesh: ImmediateMesh, wave: Dictionary) -> void:
	var radius := minf(RANGE, float(wave.age) * SPEED)
	var fade := 1.0 - smoothstep(RANGE - 2.5, RANGE + 0.5, radius)
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for i in range(WAVE_SEGMENTS + 1):
		var fraction := float(i) / WAVE_SEGMENTS
		var angle: float = wave.yaw + deg_to_rad(lerpf(-HALF_ARC, HALF_ARC, fraction))
		var direction := Vector3(sin(angle), 0, cos(angle))
		var edge_fade := smoothstep(0.0, 0.18, minf(fraction, 1.0 - fraction))
		for row in WAVE_PROFILE:
			var distance := maxf(0.05, radius + float(row[0]))
			var point: Vector3 = wave.origin + direction * distance
			var height: float = arena.builder._terrain_height(point)
			point.y = (height if is_finite(height) else point.y) + float(row[1])
			points.append(to_local(point))
			var color: Color = row[2]
			color.a *= fade * edge_fade
			colors.append(color)
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := WAVE_PROFILE.size()
	for i in range(WAVE_SEGMENTS):
		for row in range(rows - 1):
			var a := i * rows + row
			var b := a + rows
			for index in [a, a + 1, b + 1, a, b + 1, b]:
				mesh.surface_set_color(colors[index])
				mesh.surface_add_vertex(points[index])
	mesh.surface_end()
