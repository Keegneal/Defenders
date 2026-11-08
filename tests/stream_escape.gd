extends SceneTree
## Actual character falls and walks out; optional host/client mode checks prediction.
var role := "solo"
var report := ""
var port := 17912
var arena: Node
var session: Node
var level: Node3D
var elapsed := 0.0
var running := 0.0
var lows := {}
var checks := {}
var recorded := false
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
		if arg.begins_with("--report="): report = arg.trim_prefix("--report=")
	call_deferred("_run")
func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene = main
	arena = main.get_node("Arena")
	level = arena.get_node("Courtyard")
	session = root.get_node("Session")
	for enemy in arena.enemies.values(): enemy.start_delay = 1000.0
	if role == "solo":
		session.host_local(port,true)
		session.start_match()
		arena.set_physics_process(false)
		await _check_banks()
		_finish()
	else:
		level.get_node("Spawns/Player1").position = Vector3(10,1.8,-52)
		level.get_node("Spawns/Player2").position = Vector3(12,1.8,-39.5)
		arena.command_buffer.input_source = func():
			var own = arena.actors.get(session.multiplayer.get_unique_id())
			var motion := Vector2.ZERO
			if own and running>1.2:
				if role=="host" and own.position.x>2.0: motion = Vector2(-1,0)
				if role=="client" and own.position.x<19.5: motion = Vector2(1,0)
			return {"motion":motion,"yaw":-PI*0.5 if role=="host" else PI*0.5}
		if role=="host": session.host_local(port)
		else: session.join_local("127.0.0.1",port)
func _check_banks() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4
	var actor = arena.actors[1]
	var bed = level.get_node("MillStream/StreamBed")
	var length: float = bed.curve.get_baked_length()
	var cases := 0
	for fraction in [0.12,0.32,0.57,0.73,0.83]:
		var distance: float = length*fraction
		var center: Vector3 = bed.to_global(bed.curve.sample_baked(distance))
		var tangent: Vector3 = bed.curve.sample_baked(distance+0.3)-bed.curve.sample_baked(distance-0.3)
		var side := Vector3(tangent.z,0,-tangent.x).normalized()
		var down := PhysicsRayQueryParameters3D.create(center+Vector3.UP*2,center+Vector3.DOWN*2,1)
		await physics_frame
		var floor_hit := level.get_world_3d().direct_space_state.intersect_ray(down)
		if floor_hit.is_empty() or floor_hit.collider != bed.get_node("Body"): continue
		for direction in [-1,1]:
			var target: Vector3 = center+side*direction*8.0
			var line := PhysicsRayQueryParameters3D.create(center+Vector3.UP*1.4,target+Vector3.UP*1.4,1)
			# Buildings and bridge parapets are intentional obstacles; sample open shore.
			if not level.get_world_3d().direct_space_state.intersect_ray(line).is_empty(): continue
			actor.position = center+Vector3.UP*2
			actor.velocity = Vector3.ZERO
			actor.reset_jump()
			for tick in range(80):
				actor.simulate(Vector2.ZERO,0,1.0/60.0)
				await physics_frame
			var landed: bool = actor.grounded and actor.position.y < -0.5 and actor.position.y > -0.95
			for tick in range(140):
				var offset := Vector2(target.x-actor.position.x,target.z-actor.position.z)
				if offset.length()<0.25: break
				var motion := offset.normalized()
				actor.simulate(motion,atan2(motion.x,motion.y),1.0/60.0)
				await physics_frame
			var escaped: bool = actor.position.y >= -0.06 and Vector2(actor.position.x-target.x,actor.position.z-target.z).length()<0.4
			checks["fall_and_walk_out_%s_%d" % [fraction,direction]] = landed and escaped
			if not landed or not escaped: print("STREAM_STUCK center=",center," end=",actor.position," target=",target," landed=",landed)
			cases += 1
	checks.sampled_multiple_banks = cases >= 6
func _process(delta: float) -> bool:
	if role=="solo" or not session: return false
	elapsed += delta
	if elapsed>18:
		checks.no_timeout = false
		_finish()
		return false
	if role=="host" and not session.started and session.players.size()==2: session.start_match()
	if not session.started: return false
	running += delta
	for id in arena.actors:
		var actor = arena.actors[id]
		lows[id] = minf(float(lows.get(id,10.0)),actor.position.y)
	if running>4.3 and not recorded:
		checks.two_players_fell_into_stream = lows.size()==2 and lows.values().all(func(y): return y < -0.5 and y > -0.95)
		checks.both_players_reach_dry_ground = arena.actors.size()==2 and arena.actors.values().all(func(a): return a.position.y > -0.06)
		checks.both_banks_reached = arena.actors.values().all(func(a): return a.position.x<2.5 if a.peer_id==1 else a.position.x>19.0)
		recorded = true
	if running>(6.0 if role=="host" else 5.6):
		_finish()
	return false
func _finish() -> void:
	var passed := not checks.is_empty() and checks.values().all(func(v): return bool(v))
	var result := {"role":role,"passed":passed,"checks":checks,"lowest_positions":lows}
	if not report.is_empty(): FileAccess.open(report,FileAccess.WRITE).store_string(JSON.stringify(result))
	print("STREAM_ESCAPE ",JSON.stringify(result))
	if session.active: session.leave("Stream check complete")
	quit(0 if passed else 1)
