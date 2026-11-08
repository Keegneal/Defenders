extends SceneTree
var role := "host"
var port := 17879
var report := ""
var elapsed := 0.0
var running := 0.0
var arena: Node
var session: Node
var checks: Dictionary = {}
var records: Dictionary = {}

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
	# Small fixture keeps this focused regression independent of wave pacing.
	main.get_node("Arena").build_duration = 0.0
	main.get_node("Arena").wave_size = 3
	main.get_node("Arena").enemy_health = 180
	main.get_node("Arena/Courtyard/DefenseCore").max_health = 300
	root.add_child(main)
	current_scene = main
	arena = main.get_node("Arena")
	session = root.get_node("Session")
	arena.command_buffer.input_source = func():
		var start := 0.4 if role == "host" else 2.0
		return arena.command_buffer.movement_command(Vector2.ZERO, running >= start and running < start + 1.2)
	if role == "host": session.host_local(port)
	else: session.join_local("127.0.0.1", port)

func _process(delta: float) -> bool:
	if not session: return false
	elapsed += delta
	if elapsed > 20.0:
		_finish(false, "Timeout")
		return false
	if role == "host" and not session.started and session.players.size() == 2:
		session.start_match()
	if not session.started: return false
	running += delta
	for sentinel in arena.enemies.values(): sentinel.start_delay = 1000.0
	for id in arena.actors:
		var actor = arena.actors[id]
		if not records.has(id): records[id] = {"launches":0, "up":false, "max_y":0.0, "landed":false, "jump_animation":false}
		var record: Dictionary = records[id]
		var up: bool = actor.velocity.y > 3.0
		if up and not record.up: record.launches += 1
		record.up = up
		var terrain = arena.get_node("Courtyard/Terrain")
		var clearance: float = actor.position.y - terrain.data.get_height(actor.position)
		record.max_y = maxf(record.max_y, clearance)
		if str(actor.animation.current_animation) == "Jump_Up": record.jump_animation = true
		if running > 4.0: record.landed = actor.grounded and clearance < 0.04
	if role == "client":
		var own = arena.actors.get(session.multiplayer.get_unique_id())
		if own and own.velocity.y > 3.0 and arena.command_buffer._pending.any(func(c): return c.get("jump", false)):
			checks.client_predicts_before_ack = true
	if running > (5.1 if role == "host" else 4.7):
		checks.both_players_observed = records.size() == 2
		checks.both_jumps_replicated = records.values().all(func(r): return r.max_y > 1.1 and r.max_y < 1.6)
		checks.holding_does_not_repeat_or_replay_jump = records.values().all(func(r): return r.launches == 1)
		checks.both_land = records.values().all(func(r): return r.landed)
		checks.both_show_jump_animation = records.values().all(func(r): return r.jump_animation)
		_finish(true)
	return false

func _finish(ok: bool, error: String = "") -> void:
	var passed := ok
	for value in checks.values(): passed = passed and bool(value)
	var result := {"role":role, "passed":passed, "checks":checks, "records":records, "error":error}
	FileAccess.open(report, FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print("JUMP_NETWORK_TEST ", JSON.stringify(result))
	if session.active: session.leave("Jump network test complete")
	quit(0 if passed else 1)
