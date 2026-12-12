extends SceneTree
## Two real peers select different paths, deploy a shield and mark a target.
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
var saw_focus := false
var request_id := 0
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
	session.relic = "warlord" if role == "host" else "knight"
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
		for enemy in arena.enemies.values():
			enemy.start_delay = 1000.0
			enemy.active = false
			enemy.update_collision()
		var target = arena.enemies.values()[0]
		target.position = Vector3(-26,0.05,26)
		target.active = true
		target.route_points.clear()
		target.move_speed = 0
		target.update_collision()
		arena.builder._spawn("Gun", "ballista", Vector3(-26,0.05,14), 0.0, 1)
	if role == "host" and since_match > 0.5 and not saw_focus:
		arena.abilities.accept(1,0.0,arena.round_serial,str(arena.enemies.values()[0].name))
	if role == "client" and since_match > 0.8 and since_match - last_request > 0.3 and since_match < 2.5:
		last_request = since_match
		request_id += 1
		arena.abilities.request_cast.rpc_id(1,0.0,arena.round_serial,"",request_id)
	var shield = arena.builder.placed.get("Shield%d" % peer)
	saw_cast = saw_cast or (shield != null and shield.is_shield and shield.health == 250)
	saw_focus = saw_focus or arena.enemies.values()[0].has_mark("focus")
	saw_cooldown = saw_cooldown or arena.abilities.cooldown(peer) > 0
	if since_match > 4.0:
		var paths: bool = arena.relic_id_for(1) == "warlord" and arena.relic_id_for(peer) == "knight"
		var passed: bool = paths and saw_cast and saw_focus and saw_cooldown and arena.builder.placed.size() == 2
		finish(passed, "paths=%s shield=%s focus=%s cooldown=%s" % [paths,saw_cast,saw_focus,saw_cooldown])
	return false
func finish(passed: bool, detail: String) -> void:
	finishing = true
	var file:=FileAccess.open(report,FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"role":role,"detail":detail}))
	file.close()
	print("WARRIOR_NETWORK ",passed," ",detail)
	# Keep sending snapshots while the impaired client completes its checks.
	if role == "host" and passed: await create_timer(2.0).timeout
	quit(0 if passed else 1)
