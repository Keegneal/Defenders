extends SceneTree
class Handshake extends Node:
	var confirmed := false
	@rpc("any_peer", "call_remote", "reliable")
	func done() -> void:
		if multiplayer.is_server(): confirmed = true
var role := "host"
var port := 17903
var report := ""
var arena: Node
var session: Node
var handshake: Node
var elapsed := 0.0
var arranged := false
var attacked := false
var armed := false
var drafted := false
var picked := false
var confirmed := false
var finish_wait := 0.0
var saw_bleed := false
var damage_values: Array = []
var checks := {}

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
		if arg.begins_with("--report="): report = arg.trim_prefix("--report=")
	call_deferred("run")

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	arena = main.get_node("Arena")
	arena.build_duration = 0.2
	arena.wave_size = 3
	root.add_child(main)
	current_scene = main
	arena.command_buffer.input_source = func(): return {"motion": Vector2.ZERO, "yaw": 0.0, "jump": false}
	session = root.get_node("Session")
	preload("res://tests/legacy_kits.gd").equip(session)
	handshake = Handshake.new()
	handshake.name = "BloodHandshake"
	main.add_child(handshake)
	if role == "host": session.host_local(port)
	else: session.join_local("127.0.0.1", port)

func _process(delta: float) -> bool:
	elapsed += delta
	if elapsed > 22:
		finish(false)
		return false
	if not session: return false
	if role == "host" and session.players.size() == 2 and not session.started: session.start_match()
	if not session.started: return false
	var peer: int = session.multiplayer.get_unique_id()
	var enemy = arena.enemies.values()[0]
	if role == "host":
		for id in arena.actors:
			if id != 1: peer = id
		if not arranged and arena.round_state == "defending":
			arranged = true
			for bean in arena.enemies.values():
				bean.active = false
				bean.start_delay = 1000.0
				bean.move_speed = 0.0
				bean.route_points.clear()
				bean.update_collision()
			arena.actors[1].position = Vector3(12, 2.05, -32)
			arena.actors[peer].position = Vector3(8, 2.05, -32)
			enemy.position = Vector3(8, 2.05, -30)
			enemy.active = true
			enemy.update_collision()
			var defense = arena.builder._spawn("ClientBloodBallista", "ballista", Vector3(8, 2, -36), 0, peer)
			defense._cooldown = 1000.0
			defense.struck.connect(func(_target: Node3D, amount: int): damage_values.append(amount))
		if not drafted and arranged:
			var defense = arena.builder.placed.ClientBloodBallista
			if enemy.bleed_remaining > 0.0 and not armed:
				armed = true
				checks.client_sword_marks_on_host = arena.relic_for(peer).wounds.get(str(enemy.name), {}).has(peer)
				defense._cooldown = 0.0
			if defense.shot_serial > 0: defense._cooldown = 1000.0
			if damage_values.size() > 0 and elapsed > 4.0:
				checks.host_awards_bleed_bonus = damage_values == [50]
				for bean in arena.enemies.values(): bean.health = 0
				arena._finish_round("cleared")
				drafted = true
				for id in arena.actors: arena.progression.offers[id] = ["deep_wounds", "crimson_bolts", "blood_tide"]
				checks.host_awakening = arena.progression.choose(1, "deep_wounds", arena.round_serial)
		if handshake.confirmed and session.players.size() == 1: finish(true)
	else:
		if enemy.bleed_remaining > 0.0:
			saw_bleed = true
			checks.client_sees_bleed_marker = enemy.get_node("BleedMarker").visible
		if not attacked and arena.round_state == "defending" and arena.progression.wave == 1 and arena.builder.placed.has("ClientBloodBallista"):
			var own = arena.actors.get(peer)
			if own and own.position.distance_to(Vector3(8, 2.05, -32)) < 0.2:
				attacked = true
				arena.melee.attack_local()
		if arena.round_state == "drafting" and not picked and arena.progression.offers.has(peer):
			picked = true
			arena.progression.choose_local("crimson_bolts")
		if arena.progression.wave == 2 and not confirmed and arena.builder.placed.has("ClientBloodBallista"):
			confirmed = true
			checks.replicated_bleed_and_damage = saw_bleed
			checks.personal_blood_awakening = arena.progression.picks[peer] == ["crimson_bolts"] and arena.progression.picks[1] == ["deep_wounds"]
			checks.owned_defense_bonus_replicated = is_equal_approx(arena.builder.placed.ClientBloodBallista.relic_damage_bonus, 0.4)
			checks.new_wave_clears_bleed = arena.enemies.values().all(func(bean): return bean.bleed_remaining == 0.0)
			handshake.done.rpc_id(1)
		if confirmed:
			finish_wait += delta
			if finish_wait > 0.7: finish(true)
	return false

func finish(ok: bool) -> void:
	var passed: bool = ok and checks.size() > 0 and checks.values().all(func(value): return bool(value))
	var result := {"role": role, "passed": passed, "checks": checks}
	FileAccess.open(report, FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print("BLOOD_NETWORK_TEST ", JSON.stringify(result))
	if session and session.active: session.leave("Blood network check complete")
	quit(0 if passed else 1)
