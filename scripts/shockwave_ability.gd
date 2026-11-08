extends Node3D
## Q sword cast. Host owns cooldowns, cast impacts and travelling wave hits.
const DAMAGE := 30
const COOLDOWN := 12.0
const ANIMATION_SPEED := 1.4
const CAST_TIME := 2.9666667 / ANIMATION_SPEED
const IMPACT_TIME := (50.0 / 30.0) / ANIMATION_SPEED
const RANGE := 10.0
const SPEED := 16.0
const HALF_ARC := 35.0
var ready_at: Dictionary = {}
var casts: Dictionary = {}
var waves: Dictionary = {}
var effects: Dictionary = {}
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
	if Session.is_host(): accept(multiplayer.get_unique_id(),arena.camera_yaw+PI,arena.round_serial)
	else: request_cast.rpc_id(1,arena.camera_yaw+PI,arena.round_serial)

@rpc("any_peer","call_remote","reliable")
func request_cast(yaw: float, epoch: int) -> void:
	if Session.is_host(): accept(multiplayer.get_remote_sender_id(),yaw,epoch)

func accept(peer: int,yaw: float,epoch: int) -> bool:
	if not Session.is_host() or not Session.started or arena.round_state!=RoundState.DEFENDING or epoch!=arena.round_serial or not is_finite(yaw): return false
	var actor=arena.actors.get(peer)
	if not actor or actor.health<=0 or not actor.grounded or actor.attack_remaining>0 or actor.cast_remaining>0 or arena._now<float(ready_at.get(peer,0)): return false
	serial+=1
	ready_at[peer]=arena._now+arena.progression.shockwave_cooldown(peer)
	casts[peer]={"start":arena._now,"yaw":wrapf(yaw,-PI,PI),"serial":serial,"fired":false}
	arena._attack_buffers.erase(peer)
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
		var age:float=arena._now-float(cast.start)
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
			var damage: int = arena.progression.shockwave_damage(wave.peer)
			enemy.damage(damage)
			arena.blood.on_shockwave_hit(enemy, wave.peer)
			enemy.stagger(flat/distance)
			enemy._stagger=0.45
			enemy._push=flat/distance*3.0
			if Session.transport=="Solo": arena._confirm_hit(wave.peer,str(enemy.name),enemy.global_position+Vector3.UP,damage,arena.round_serial)
			else: arena._confirm_hit.rpc(wave.peer,str(enemy.name),enemy.global_position+Vector3.UP,damage,arena.round_serial)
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
		players[peer]={"serial":actor.cast_serial,"left":actor.cast_remaining,"yaw":actor.cast_yaw,"cooldown":maxf(0,float(ready_at.get(peer,0))-arena._now)}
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
	var remaining:float=maxf(0,float(ready_at.get(multiplayer.get_unique_id(),0))-arena._now) if Session.is_host() else client_cooldown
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
		var wave:Dictionary=waves[key]
		if not effects.has(key):
			var instance:=MeshInstance3D.new()
			instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var material:=StandardMaterial3D.new()
			material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_color=Color(0.45,0.8,1,0.75)
			material.emission_enabled=true
			material.emission=Color(0.3,0.6,1)
			material.cull_mode=BaseMaterial3D.CULL_DISABLED
			instance.material_override=material
			add_child(instance)
			effects[key]=instance
		var mesh:=ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var radius:float=minf(RANGE,float(wave.age)*SPEED)
		for i in range(20):
			var a:float=float(wave.yaw)+deg_to_rad(-HALF_ARC+2*HALF_ARC*i/20)
			var b:float=float(wave.yaw)+deg_to_rad(-HALF_ARC+2*HALF_ARC*(i+1)/20)
			var points:Array[Vector3]=[]
			for data in [[a,maxf(0.1,radius-0.6)],[a,radius+0.25],[b,radius+0.25],[b,maxf(0.1,radius-0.6)]]:
				var p:Vector3=wave.origin+Vector3(sin(data[0]),0,cos(data[0]))*data[1]
				var h:float=arena.builder._terrain_height(p)
				p.y=(h if is_finite(h) else p.y)+0.16
				points.append(p)
			for index in [0,1,2,0,2,3]: mesh.surface_add_vertex(points[index])
		mesh.surface_end()
		effects[key].mesh=mesh
