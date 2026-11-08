extends SceneTree
## Real peers: host builds before join; client moves and builds through RPCs.
var role:="host"
var port:=17880
var report:=""
var arena:Node
var session:Node
var builder:Node
var elapsed:=0.0
var phase:=0
var phase_time:=0.0
var checks:={}
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):role=arg.trim_prefix("--role=")
		if arg.begins_with("--port="):port=int(arg.trim_prefix("--port="))
		if arg.begins_with("--report="):report=arg.trim_prefix("--report=")
	call_deferred("_setup")
func _setup() -> void:
	var main=load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	main.get_node("Arena").wave_size=3
	main.get_node("Arena").enemy_health=180
	root.add_child(main)
	current_scene=main
	arena=main.get_node("Arena")
	builder=arena.builder
	session=root.get_node("Session")
	for enemy in arena.enemies.values():enemy.start_delay=1000
	arena.command_buffer.input_source=_input
	if role=="host":
		session.host_local(port)
		session.start_match()
		arena.actors[1].position=Vector3(-13.5,2.05,-33)
	else:session.join_local("127.0.0.1",port)
func _input() -> Dictionary:
	if role=="host" or not session.started:return {"motion":Vector2.ZERO,"yaw":0.0}
	var own=arena.actors.get(session.multiplayer.get_unique_id())
	if not own:return {"motion":Vector2.ZERO,"yaw":0.0}
	var target:=Vector3(5.5,2,-35) if own.position.x<5.25 else Vector3(5.5,2,-30)
	var offset:Vector3=target-own.position
	var motion:=Vector2(offset.x,offset.z).normalized() if Vector2(offset.x,offset.z).length()>0.18 else Vector2.ZERO
	return {"motion":motion,"yaw":0.0}
func advance(next: int) -> void:
	phase=next
	phase_time=0
func request_local(kind: String,p: Vector3) -> void:
	builder.cancel()
	builder.select(kind)
	builder.candidate=p
	builder.candidate_yaw=0
	builder.placement_reason=""
	builder.place_local()
func _process(delta: float) -> bool:
	elapsed+=delta
	phase_time+=delta
	if elapsed>32:
		_finish(false,"Timeout phase %d; placed %d"%[phase,builder.placed.size() if builder else -1])
		return false
	if not session or not session.started:return false
	if role=="host":
		if phase==0 and phase_time>0.2:
			builder._accept(1,"barricade",Vector3(-7.5,2,-29),0,arena.round_serial,1)
			advance(1)
		elif phase==1 and phase_time>0.2:
			builder._accept(1,"ballista",Vector3(-7.5,2,-34),0,arena.round_serial,2)
			checks.host_can_place=builder.placed.size()==2
			advance(2)
		elif phase==2 and builder.placed.size()==4:
			arena._begin_wave()
			checks.client_requests_reach_host=builder.placed.values().filter(func(d):return d.owner_peer!=1).size()==2
			for defense in builder.placed.values():
				if defense.owner_peer!=1 and defense.kind=="barricade":defense.receive_damage(60)
			var enemy=arena.enemies["SentinelWest"]
			enemy.position=Vector3(4,2,-19)
			enemy.route_points=PackedVector3Array([enemy.position])
			enemy.waypoint=1
			enemy.move_speed=0
			enemy.active=true
			enemy.start_delay=0
			enemy.update_collision()
			advance(3)
		elif phase==3 and builder.placed.size()==3:
			checks.client_reclaim_authoritative=true
			advance(4)
		elif phase==3 and phase_time>2 and arena.round_state=="defending":
			# Controlled fixture phase for reclaim checks, without discarding towers.
			# The production timed cycle is exercised by bean_wave_network_peer.gd.
			arena.round_state="building"
			arena.build_remaining=arena.build_duration
			arena._round_started_at=arena._now
		elif phase==4 and phase_time>0.8:
			arena._start_round()
			checks.restart_clears_host=builder.placed.is_empty()
			advance(5)
		elif phase==5 and session.players.size()==1 and phase_time>1:
			checks.client_disconnect_clean=true
			_finish(true)
	else:
		var own=arena.actors.get(session.multiplayer.get_unique_id())
		if not own:return false
		if phase==0 and builder.placed.size()==2 and own.position.distance_to(Vector3(5.5,2,-30))<0.4:
			checks.late_join_receives_placements=builder.placed.values().all(func(d):return d.owner_peer==1 and d.health==d.max_health)
			request_local("barricade",Vector3(4,2,-25))
			advance(1)
		elif phase==1 and builder.placed.size()==3 and not builder._waiting:
			checks.client_placement_confirmed=true
			# Replay of the last reliable request must never create another object.
			builder._request_place.rpc_id(1,"barricade",Vector3(4,2,-25),0.0,arena.round_serial,builder._request)
			advance(2)
		elif phase==2 and phase_time>0.45:
			checks.replay_is_idempotent=builder.placed.size()==3
			request_local("ballista",Vector3(4,2,-35))
			advance(3)
		elif phase==3 and builder.placed.size()==4:
			var ours=builder.placed.values().filter(func(d):return d.owner_peer==session.multiplayer.get_unique_id())
			var damaged:bool=ours.any(func(d):return d.kind=="barricade" and d.health==d.max_health-60)
			var fired:bool=builder.placed.values().any(func(d):return d.shot_serial>0)
			if damaged and fired and arena.enemies["SentinelWest"].health<180:
				checks.health_replicated=true
				checks.shots_and_damage_replicated=true
				checks.client_ownership_replicated=ours.size()==2
				builder._request_remove.rpc_id(1,"Defense1",arena.round_serial)
				advance(4)
		elif phase==4 and phase_time>0.4 and arena.round_state=="building":
			checks.cannot_reclaim_another_player=builder.placed.has("Defense1")
			for id in builder.placed:
				if builder.placed[id].owner_peer==session.multiplayer.get_unique_id() and builder.placed[id].kind=="ballista":
					builder._request_remove.rpc_id(1,id,arena.round_serial)
					break
			advance(5)
		elif phase==5 and builder.placed.size()==3:
			checks.reclaim_replicated=true
			advance(6)
		elif phase==6 and arena.round_serial==2:
			checks.restart_clears_client=builder.placed.is_empty()
			_finish(true)
	return false
func _finish(ok: bool,error: String="") -> void:
	var passed:bool=ok and checks.values().all(func(v):return bool(v))
	var result:={"role":role,"passed":passed,"checks":checks,"error":error,"seconds":elapsed}
	FileAccess.open(report,FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print("PLACEMENT_NETWORK_TEST ",JSON.stringify(result))
	if session.active:session.leave("Placement network check complete")
	quit(0 if passed else 1)
