extends SceneTree
## Real host/client check of the Blood kit: client Red Harvest and Blood Oath requests,
## host-owned Blood, and mote collection replicated back to the client.
class Handshake extends Node:
	var confirmed := false
	@rpc("any_peer", "call_remote", "reliable")
	func done() -> void:
		if multiplayer.is_server(): confirmed = true
var role := "host"
var port := 17904
var report := ""
var arena: Node
var session: Node
var handshake: Node
var elapsed := 0.0
var arranged := false
var harvested := false
var oathed := false
var killed := false
var confirmed := false
var saw_sweep := false
var saw_mote := false
var finish_wait := 0.0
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
	handshake.name = "BloodKitHandshake"
	main.add_child(handshake)
	if role == "host": session.host_local(port)
	else: session.join_local("127.0.0.1", port)

func _process(delta: float) -> bool:
	elapsed += delta
	if elapsed > 24:
		finish(false)
		return false
	if not session: return false
	if role == "host" and session.players.size() == 2 and not session.started: session.start_match()
	if not session.started: return false
	var peer: int = session.multiplayer.get_unique_id()
	var enemy = arena.enemies.values()[0]
	var relic = arena.relic_for(peer)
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
			arena.actors[1].position = Vector3(14, 2.05, -32)
			arena.actors[peer].position = Vector3(8, 2.05, -32)
			enemy.position = Vector3(8, 2.05, -30)
			enemy.active = true
			enemy.update_collision()
			arena.builder._spawn("KitBarricade", "barricade", Vector3(8, 2, -35.5), 0, peer)
			relic.blood[peer] = 40.0
		if arranged and not harvested and relic.harvests.has(peer) and relic.harvests[peer].fired:
			harvested = true
			checks.host_applies_client_harvest = enemy.health < 120 and enemy.bleed_remaining > 0.0
		var barricade = arena.builder.placed.get("KitBarricade")
		if harvested and not oathed and barricade and barricade.oath_remaining > 0.0:
			oathed = true
			checks.host_binds_client_oath = barricade.oath_peer == peer and is_equal_approx(relic.blood_for(peer), 10.0)
		if oathed and not killed and enemy.bleed_remaining > 0.0:
			killed = true
			enemy.damage(999)
		if killed and relic.blood_for(peer) >= 20.0: checks.client_collects_mote_on_host = true
		if handshake.confirmed and session.players.size() == 1:
			checks.client_collects_mote_on_host = checks.get("client_collects_mote_on_host", false)
			finish(true)
	else:
		var own = arena.actors.get(peer)
		var barricade = arena.builder.placed.get("KitBarricade")
		if not relic.motes.is_empty(): saw_mote = true
		if int(relic._shown_harvests.get(peer, 0)) > 0: saw_sweep = true
		if not harvested and own and barricade and enemy.active and is_equal_approx(relic.blood_for(peer), 40.0) and own.position.distance_to(Vector3(8, 2.05, -32)) < 0.2:
			harvested = true
			arena.player_camera.yaw = PI # Face +Z, toward the enemy.
			relic.harvest_local()
		if harvested and not oathed and relic.client_harvest_cooldown > 3.0:
			oathed = true
			checks.client_sees_harvest_cooldown = true
			relic.oath_local()
		if oathed and not confirmed and saw_mote and relic.blood_for(peer) >= 20.0:
			confirmed = true
			checks.client_sees_blood_spent_and_refilled = is_equal_approx(relic.blood_for(peer), 20.0)
			checks.client_sees_oath = barricade.oath_remaining > 0.0 and barricade.get_node("OathRing").visible
			checks.client_sees_sweep = saw_sweep
			checks.client_sees_mote = saw_mote
			handshake.done.rpc_id(1)
		if confirmed:
			finish_wait += delta
			if finish_wait > 0.7: finish(true)
	return false

func finish(ok: bool) -> void:
	var passed: bool = ok and checks.size() > 0 and checks.values().all(func(value): return bool(value))
	var result := {"role": role, "passed": passed, "checks": checks}
	FileAccess.open(report, FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print("BLOOD_KIT_NETWORK_TEST ", JSON.stringify(result))
	if session and session.active: session.leave("Blood kit network check complete")
	quit(0 if passed else 1)
