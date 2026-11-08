extends SceneTree
## 50 production beans; shorter build fixture keeps real peer checks quick.
var role:="host"
var port:=17881
var report:=""
var session:Node
var arena:Node
var builder:Node
var elapsed:=0.0
var phase:=0
var phase_time:=0.0
var checks:={}
var _first_position:=Vector3.ZERO
var _old_build_left:=8.1
var _clock_monotonic:=true
var _early_spawn:=false
var _max_packet:=0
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
	main.get_node("Arena").build_duration=8.0
	root.add_child(main)
	current_scene=main
	arena=main.get_node("Arena")
	builder=arena.builder
	session=root.get_node("Session")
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
	return {"motion":Vector2(offset.x,offset.z).normalized() if Vector2(offset.x,offset.z).length()>0.18 else Vector2.ZERO,"yaw":0.0}
func advance(next: int) -> void:
	phase=next
	phase_time=0
func _process(delta: float) -> bool:
	elapsed+=delta
	phase_time+=delta
	if elapsed>40:
		_finish(false,"Timeout phase %d state %s spawned %d"%[phase,arena.round_state,arena.enemy_wave.spawned_enemies()])
		return false
	if not session:return false
	if role=="client" and phase==5 and phase_time>0.5 and not session.active and not session.busy:
		session.join_local("127.0.0.1",port)
		advance(6)
	if not session.started:return false
	if arena.round_serial==1 and arena.round_state=="building":
		_clock_monotonic=_clock_monotonic and arena.build_remaining<=_old_build_left+0.05
		_old_build_left=arena.build_remaining
		_early_spawn=_early_spawn or arena.enemies.values().any(func(e):return e.active)
	if role=="host":
		_max_packet=maxi(_max_packet,arena._snapshot_payload({},arena.world_snapshot()).size())
		if phase==0 and phase_time>0.3:
			builder._accept(1,"barricade",Vector3(-7.5,2,-29),0,arena.round_serial,1)
			checks.host_builds=builder.placed.size()==1
			advance(1)
		elif phase==1 and arena.round_state=="defending":
			checks.two_defenses_retained=builder.placed.size()==2
			checks.no_early_spawn=not _early_spawn
			checks.timer_monotonic=_clock_monotonic
			advance(2)
		elif phase==2 and arena.enemies["SentinelWest"].active:
			arena.enemies["SentinelWest"].damage(30)
			advance(3)
		elif phase==3 and arena.enemy_wave.spawned_enemies()==50 and session.players.size()==1:
			checks.fifty_deployed=true
			checks.host_crowd_separate=_crowd_separate()
			advance(4)
		elif phase==4 and session.players.size()==2:
			checks.rejoin_during_wave=true
			advance(5)
		elif phase==5 and phase_time>1.5:
			for enemy in arena.enemies.values():enemy.damage(enemy.MAX_HEALTH)
			advance(6)
		elif phase==6 and arena.round_state=="cleared" and phase_time>0.9:
			checks.wave_clear=true
			arena.restart_round()
			checks.restart_build_timer=arena.round_state=="building" and arena.build_remaining==8
			checks.restart_resets_fifty=arena.enemies.values().all(func(e):return e.health==e.max_health and not e.active)
			advance(7)
		elif phase==7 and session.players.size()==1 and phase_time>0.7:
			checks.no_duplicate_enemies=arena.enemies.size()==50
			_finish(true)
	else:
		var own=arena.actors.get(session.multiplayer.get_unique_id())
		if not own:return false
		if phase==0 and arena._received_tick>0 and arena.round_state=="building":
			checks.late_join_build_phase=arena.enemies.size()==50 and arena.enemy_wave.spawned_enemies()==0 and arena.build_remaining>0 and arena.build_remaining<8
			_first_position=own.position
			arena._begin_wave()
			checks.client_cannot_skip_build=arena.round_state=="building"
			advance(1)
		elif phase==1 and own.position.distance_to(Vector3(5.5,2,-30))<0.4 and builder.placed.size()==1:
			checks.build_movement_prediction=own.position.distance_to(_first_position)>3
			builder.select("barricade")
			builder.candidate=Vector3(4,2,-25)
			builder.candidate_yaw=0
			builder.placement_reason=""
			builder.place_local()
			advance(2)
		elif phase==2 and builder.placed.size()==2:
			checks.client_builds_during_timer=builder.placed.values().any(func(d):return d.owner_peer==session.multiplayer.get_unique_id())
			advance(3)
		elif phase==3 and arena.round_state=="defending":
			checks.wave_transition=arena.build_remaining==0 and arena.round_serial==1
			checks.no_early_spawn=not _early_spawn
			checks.timer_monotonic=_clock_monotonic
			checks.preview_cancelled=not builder.is_building()
			builder._request_place.rpc_id(1,"ballista",Vector3(4,2,-35),0.0,arena.round_serial,builder._request+1)
			advance(4)
		elif phase==4 and arena.enemy_wave.spawned_enemies()==50 and arena.enemies["SentinelWest"].health==arena.enemies["SentinelWest"].max_health-30:
			checks.fifty_replicated=arena.enemies.size()==50
			checks.client_crowd_separate=_crowd_separate()
			checks.individual_health_replicated=true
			checks.combat_placement_rejected=builder.placed.size()==2
			checks.all_fifty_moving=arena.enemies.values().all(func(e):return e.active and e.waypoint>0)
			session.leave("Reconnect during the wave")
			checks.disconnect_cleans=builder.placed.is_empty()
			advance(5)
		elif phase==6 and arena._received_tick>0 and arena.round_state=="defending" and arena.enemy_wave.spawned_enemies()==50:
			checks.late_join_wave_state=arena.enemies.size()==50 and arena.enemies["SentinelWest"].health==arena.enemies["SentinelWest"].max_health-30 and builder.placed.size()==2
			advance(7)
		elif phase==7 and arena.round_state=="cleared":
			checks.wave_clear_replicated=arena.enemy_wave.living_enemies()==0
			advance(8)
		elif phase==8 and arena.round_serial==2 and arena.round_state=="building":
			checks.restart_replicated=arena.build_remaining>0 and arena.enemy_wave.spawned_enemies()==0 and arena.enemies.size()==50 and builder.placed.is_empty()
			_finish(true)
	return false

func _crowd_separate() -> bool:
	var beans: Array = arena.enemies.values().filter(func(e): return e.active and e.health>0)
	for i in range(beans.size()):
		for j in range(i):
			var offset: Vector3 = beans[i].position-beans[j].position
			# Allow small differences from client presentation interpolation.
			if absf(offset.y)<0.5 and Vector2(offset.x,offset.z).length()<0.85: return false
	return true

func _finish(ok: bool,error: String="") -> void:
	var passed:bool=ok and checks.values().all(func(v):return bool(v))
	var result:={"role":role,"passed":passed,"checks":checks,"error":error,"seconds":elapsed,"max_world_packet_bytes":_max_packet}
	FileAccess.open(report,FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print("BEAN_WAVE_NETWORK_TEST ",JSON.stringify(result))
	if session.active:session.leave("Wave network check complete")
	quit(0 if passed else 1)
