extends SceneTree
## Late join at capacity, host departure, and reconnect after a session reset.
var role := "host"
var report := ""
var port := 17878
var main: Node
var session: Node
var arena: Node
var elapsed := 0.0
var phase := 0
var timer := 0.0
var max_roster := 0
var original_id := 0
var checks: Dictionary = {}
var saw_running := false

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--report="): report = arg.trim_prefix("--report=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
	call_deferred("_setup")

func _setup() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene = main
	session = root.get_node("Session")
	arena = main.get_node("Arena")
	session.player_name = role
	if role == "host":
		session.host_local(port)
		session.start_match()
	else:
		session.join_local("127.0.0.1", port)

func _process(delta: float) -> bool:
	if not session:
		return false
	elapsed += delta
	timer += delta
	max_roster = maxi(max_roster, session.players.size())
	if session.started:
		saw_running = true
	if elapsed > 27.0:
		_finish(false, "Timed out in phase %d" % phase)
		return false
	if role == "host":
		if phase == 0 and max_roster == 4:
			phase = 1
			timer = 0
		elif phase == 1 and timer > 4.5:
			checks.four_player_capacity = session.players.size() == 4 and arena.actors.size() == 4
			session.leave("Host lifecycle test disconnect")
			phase = 2
			timer = 0
		elif phase == 2 and timer > 1.5:
			session.host_local(port)
			session.start_match()
			phase = 3
			timer = 0
		elif phase == 3 and session.players.size() == 2:
			checks.reconnect_after_host_restart = arena.actors.size() == 2
			phase = 4
			timer = 0
		elif phase == 4 and timer > 1.0:
			_finish(true)
	elif role == "overflow":
		if timer > 3.0:
			checks.extra_player_not_registered = session.players.is_empty() and arena.actors.is_empty() and not saw_running
			_finish(true)
	else:
		if phase == 0 and session.started and arena._received_tick > 0 and arena.actors.size() == 4:
			checks.late_join_running_match = true
			checks.initial_state_received = arena.enemies["SentinelWest"].health > 0
			original_id = session.multiplayer.get_unique_id()
			phase = 1
			timer = 0
		elif phase == 1 and not session.active:
			checks.host_disconnect_cleanup = arena.actors.is_empty() and not session.started
			if role == "client1":
				phase = 2
				timer = 0
			else:
				_finish(true)
		elif phase == 2 and timer > 2.0:
			session.join_local("127.0.0.1", port)
			phase = 3
			timer = 0
		elif phase == 3 and session.started and arena._received_tick > 0:
			checks.reconnected_to_new_session = session.players.size() == 2 and arena.actors.size() == 2
			checks.old_peer_removed = not arena.actors.has(original_id) or session.multiplayer.get_unique_id() == original_id
			_finish(true)
	return false

func _finish(ok: bool, error: String = "") -> void:
	var success := ok
	for value in checks.values(): success = success and bool(value)
	var result := {"role": role, "passed": success, "error": error, "checks": checks, "seconds": elapsed}
	var file := FileAccess.open(report, FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "  "))
	print("LIFECYCLE_TEST ", JSON.stringify(result))
	if session.active: session.leave("Lifecycle test complete")
	quit(0 if success else 1)
