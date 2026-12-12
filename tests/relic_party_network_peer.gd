extends SceneTree
## Real host/client check of a mixed-relic party: the host equips Death, the client Blood.
## The client's Crimson Sweep bleeds an enemy, the host kills it beside the host's own defense,
## and Exsanguinate raises a Blood Thrall that both peers see.
class Handshake extends Node:
	var confirmed := false
	@rpc("any_peer", "call_remote", "reliable")
	func done() -> void:
		if multiplayer.is_server(): confirmed = true
var role := "host"
var port := 17906
var report := ""
var arena: Node
var session: Node
var handshake: Node
var elapsed := 0.0
var arranged := false
var swept := false
var killed := false
var confirmed := false
var saw_thrall_node := false
var saw_reaction := false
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
	handshake.name = "RelicPartyHandshake"
	main.add_child(handshake)
	session.relic = "death" if role == "host" else "blood"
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
	var blood = arena.relic_by_id("blood")
	var death = arena.relic_by_id("death")
	if role == "host":
		var client := 0
		for id in arena.actors:
			if id != 1: client = id
		if not arranged and arena.round_state == "defending" and client != 0:
			arranged = true
			checks.roster_carries_relics = arena.relic_for(1) == death and arena.relic_for(client) == blood
			for bean in arena.enemies.values():
				bean.active = false
				bean.start_delay = 1000.0
				bean.move_speed = 0.0
				bean.route_points.clear()
				bean.update_collision()
			arena.actors[1].position = Vector3(14, 2.05, -32)
			arena.actors[client].position = Vector3(8, 2.05, -32)
			enemy.position = Vector3(8, 2.05, -30)
			enemy.health = 120
			enemy.active = true
			enemy.update_collision()
			# The Death player's own defense, close enough to the enemy for Exsanguinate.
			arena.builder._spawn("DeathBarricade", "barricade", Vector3(8, 2, -35.5), 0, 1)
		if arranged and not swept and blood.harvests.has(client) and blood.harvests[client].fired:
			swept = true
			checks.host_applies_client_sweep = enemy.health < 120 and enemy.has_mark("bleed") and enemy.mark_peer("bleed") == client
		if swept and not killed and enemy.has_mark("bleed"):
			killed = true
			enemy.damage(999)
			checks.host_raises_blood_thrall = arena.thralls.count("blood") == 1
			var thrall: Dictionary = arena.thralls.thralls.values()[0] if arena.thralls.count() > 0 else {}
			checks.thrall_credits_both_players = int(thrall.get("peer", 0)) == 1 and int(thrall.get("bleed_peer", 0)) == client
			checks.host_counts_reaction = int(arena.wave_stats._reactions.get("exsanguinate", 0)) == 1
			checks.death_player_gets_souls = death.wisps.size() >= 1
		if handshake.confirmed and session.players.size() == 1: finish(true)
	else:
		var own = arena.actors.get(peer)
		checks.client_equips_blood = arena.relic_for(peer) == blood and arena.relic_for(1) == death
		if arena.thralls._nodes.size() > 0: saw_thrall_node = true
		if arena.reactions._shown > 0: saw_reaction = true
		if not swept and own and enemy.active and arena.builder.placed.has("DeathBarricade") and own.position.distance_to(Vector3(8, 2.05, -32)) < 0.2:
			swept = true
			arena.player_camera.yaw = PI # Face +Z, toward the enemy.
			blood.harvest_local()
		if swept and not confirmed and saw_thrall_node and saw_reaction:
			confirmed = true
			var thrall: Dictionary = arena.thralls.thralls.values()[0]
			checks.client_sees_blood_thrall = thrall.kind == "blood"
			checks.client_sees_reaction_burst = saw_reaction
			checks.client_draws_thrall = saw_thrall_node
			handshake.done.rpc_id(1)
		if confirmed:
			finish_wait += delta
			if finish_wait > 0.7: finish(true)
	return false

func finish(ok: bool) -> void:
	var passed: bool = ok and checks.size() > 0 and checks.values().all(func(value): return bool(value))
	var result := {"role": role, "passed": passed, "checks": checks}
	FileAccess.open(report, FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print("RELIC_PARTY_NETWORK_TEST ", JSON.stringify(result))
	if session and session.active: session.leave("Relic party network check complete")
	quit(0 if passed else 1)
