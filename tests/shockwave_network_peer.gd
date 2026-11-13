extends SceneTree
## Real two-peer cast request, animation/cooldown replication and host-only hits.
var role := "host"
var report := ""
var port := 17877
var session: Node
var arena: Node
var elapsed := 0.0
var since_match := 0.0
var arranged := false
var finishing := false
var saw_cast := false
var saw_wave := false
var saw_cooldown := false
var last_request := -10.0
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
		if arg.begins_with("--report="): report=arg.trim_prefix("--report=")
		if arg.begins_with("--port="): port=int(arg.trim_prefix("--port="))
	call_deferred("setup")
func setup() -> void:
	var main=load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	main.get_node("Arena").build_duration=0
	main.get_node("Arena").wave_size=3
	root.add_child(main)
	current_scene=main
	arena=main.get_node("Arena")
	arena.command_buffer.input_source=func():return {"motion":Vector2.ZERO,"yaw":0.0,"jump":false}
	session=root.get_node("Session")
	if role=="host": session.host_local(port)
	else: session.join_local("127.0.0.1",port)
func _process(delta: float) -> bool:
	if finishing: return false
	elapsed+=delta
	if elapsed>18:
		finish(false,"timeout")
		return false
	if not session:return false
	if role=="host" and session.players.size()==2 and not session.started:session.start_match()
	if not session.started:return false
	since_match+=delta
	var peer:int=1
	for id in arena.actors:
		if id!=1:peer=id
	if peer==1:return false
	if role=="host" and not arranged:
		arranged=true
		arena.actors[peer].position=Vector3(-32,0.05,17)
		arena.actors[1].position=Vector3(-26,0.05,17)
		var points:=[Vector3(-32,0.05,21),Vector3(-31,0.05,23),Vector3(-32,0.05,11)]
		for i in range(3):
			var enemy=arena.enemies.values()[i]
			enemy.position=points[i]
			enemy.route_points=PackedVector3Array([points[i]])
			enemy.waypoint=0
			enemy.move_speed=0
			enemy.start_delay=0
			enemy.player_damage=0
			enemy.attack_damage=0
	if role=="client" and since_match>0.8 and since_match-last_request>0.2 and since_match<3.5:
		last_request=since_match
		arena.abilities.request_cast.rpc_id(1,0.0,arena.round_serial)
	var actor=arena.actors[peer]
	saw_cast=saw_cast or actor.cast_remaining>0
	saw_wave=saw_wave or not arena.abilities.waves.is_empty()
	saw_cooldown=saw_cooldown or (arena.abilities.client_cooldown>0 if role=="client" else float(arena.abilities.ready_at.get(peer,0))>arena._now)
	if since_match > 5.5:
		var enemies:Array=arena.enemies.values()
		var push_distance: float = enemies[1].position.z - 23.0
		var passed:bool=push_distance >= 2.0 and saw_cast and saw_wave and saw_cooldown and actor.cast_serial==1 and enemies[0].health==90 and enemies[1].health==90 and enemies[2].health==120
		finish(passed,"cast=%s wave=%s cooldown=%s serial=%d hp=%s push=%.2f m"%[saw_cast,saw_wave,saw_cooldown,actor.cast_serial,str(enemies.map(func(e):return e.health)),push_distance])
	return false
func finish(passed: bool, detail: String) -> void:
	finishing = true
	var file:=FileAccess.open(report,FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"role":role,"detail":detail}))
	file.close()
	print("SHOCKWAVE_NETWORK ",passed," ",detail)
	# Keep sending snapshots while the impaired client completes its checks.
	if role == "host" and passed: await create_timer(2.0).timeout
	quit(0 if passed else 1)
