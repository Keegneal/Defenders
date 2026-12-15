extends SceneTree
## Real peers: independent drafts, owner-only upgrades, five waves and restart.
class Handshake extends Node:
	var win_seen := false
	var reset_seen := false
	@rpc("any_peer", "call_remote", "reliable")
	func confirm_win() -> void:
		var session = get_node("/root/Session")
		if session.is_host() and session.players.has(multiplayer.get_remote_sender_id()): win_seen = true
	@rpc("any_peer", "call_remote", "reliable")
	func confirm_reset() -> void:
		var session = get_node("/root/Session")
		if session.is_host() and session.players.has(multiplayer.get_remote_sender_id()): reset_seen = true

var role := "host"
var report := ""
var port := 17901
var session: Node
var arena: Node
var handshake: Node
var elapsed := 0.0
var phase_time := 0.0
var state_key := ""
var checks := {}
var arranged := false
var selected := {}
var checked_waves := {}
var first_defense_id := 0
var sent_win := false
var sent_reset := false
var reset_wait := 0.0
const CLIENT_CARDS := ["edge", "bolts", "cleave", "cleave"]

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--report="): report = arg.trim_prefix("--report=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
	call_deferred("setup")

func setup() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").build_duration = 0.3
	root.add_child(main)
	current_scene = main
	arena = main.get_node("Arena")
	arena.command_buffer.input_source = func(): return {"motion": Vector2.ZERO, "yaw": 0.0, "jump": false}
	handshake = Handshake.new()
	handshake.name = "RunTestHandshake"
	main.add_child(handshake)
	session = root.get_node("Session")
	if role == "host": session.host_local(port)
	else: session.join_local("127.0.0.1", port)

func _process(delta: float) -> bool:
	elapsed += delta
	if elapsed > 28:
		finish(false, "Timeout at " + state_key)
		return false
	if not session: return false
	if role == "host" and session.players.size() == 2 and not session.started: session.start_match()
	if not session.started: return false
	var progression = arena.progression
	var key := "%d:%d:%s" % [progression.serial, progression.wave, arena.round_state]
	if key != state_key:
		state_key = key
		phase_time = 0.0
	phase_time += delta
	var client: int = session.multiplayer.get_unique_id()
	if role == "host":
		for id in arena.actors:
			if id != 1: client = id
		if not arranged and arena.actors.size() == 2:
			arranged = true
			var barrier = arena.builder._spawn("HostDefense", "barricade", Vector3(-7.5, 2, -29), 0, 1)
			barrier.receive_damage(100)
			arena.builder._spawn("ClientDefense", "ballista", Vector3(8, 2, -35), 0, client)
			arena.objective.damage(50)
		if progression.serial == 1 and arena.round_state == "defending" and phase_time > 0.65:
			for enemy in arena.enemies.values():
				enemy.health = 0
				enemy.update_collision()
			arena._finish_round("cleared")
			if arena.round_state == "drafting":
				progression.offers[1] = ["masonry", "cleave", "edge"]
				if CLIENT_CARDS[progression.wave - 1] not in progression.offers[client]: progression.offers[client][0] = CLIENT_CARDS[progression.wave - 1]
				checks["host_pick_%d" % progression.wave] = progression.choose(1, "masonry", arena.round_serial)
		if progression.serial == 1 and arena.round_state == "cleared" and handshake.win_seen:
			checks.five_wave_win = progression.wave == 5 and progression.picks[1] == ["masonry", "masonry", "masonry", "masonry"]
			arena.restart_round()
			checks.host_restart = progression.serial == 2 and progression.picks[1].is_empty() and arena.builder.placed.is_empty()
		if handshake.reset_seen and session.players.size() == 1: finish(true)
	else:
		if progression.serial == 1 and arena.builder.placed.has("HostDefense"):
			var defense = arena.builder.placed.HostDefense
			if first_defense_id == 0: first_defense_id = defense.get_instance_id()
			if arena.round_state == "defending" and progression.wave > 1 and not checked_waves.has(progression.wave):
				checked_waves[progression.wave] = true
				var n: int = progression.wave - 1
				checks["personal_cards_%d" % n] = progression.picks[client] == CLIENT_CARDS.slice(0, n) and progression.picks[1].size() == n
				checks["defenses_persist_%d" % n] = defense.get_instance_id() == first_defense_id and defense.max_health == 600 + 150 * n and defense.health == defense.max_health - 100 and arena.objective.health == 850
				checks["owner_stats_%d" % n] = arena.builder.placed.ClientDefense.shot_damage == (48 if n >= 2 else 40) and arena.builder.placed.ClientDefense.max_health == 400 and arena.actors[client].stats.melee_damage == 36
				var mixed: bool = progression.roster.size() == progression.enemy_count
				for species in [1, 2]:
					var index: int = progression.roster.find(species)
					if index < 0:
						mixed = false
						continue
					var mob = arena.enemies.values()[index]
					mixed = mixed and mob.species == species and mob.max_health == roundi(progression.scaled_health * [1.0, 0.5, 2.25][species]) and mob._clips.has("fall")
				checks["mixed_wave_%d" % n] = mixed
				checks["wave_stats_%d" % n] = arena.enemies.values()[0].max_health == roundi((120 + 10 * n) * 1.1) and progression.enemy_count == 42 + 7 * n and progression.party_size == 2
		if arena.round_state == "drafting" and not selected.has(arena.round_serial) and progression.offers.has(client):
			selected[arena.round_serial] = true
			var wanted: String = CLIENT_CARDS[progression.wave - 1]
			checks["client_offer_%d" % progression.wave] = wanted in progression.offers[client]
			checks.client_cannot_award_cards = not progression.choose(client, wanted, arena.round_serial)
			progression.choose_local(wanted)
			progression.request_card.rpc_id(1, wanted, arena.round_serial) # Duplicate must not stack twice.
			progression.request_card.rpc_id(1, "masonry", arena.round_serial - 1)
		if progression.serial == 1 and arena.round_state == "cleared" and not sent_win:
			sent_win = true
			checks.client_victory = progression.wave == 5 and progression.picks[client] == CLIENT_CARDS and arena.actors[client].stats.cleave_targets == 3 and is_equal_approx(progression.stats_for(client).ballista_damage_mult, 1.2)
			handshake.confirm_win.rpc_id(1)
		if progression.serial == 2 and not sent_reset:
			sent_reset = true
			checks.client_restart = progression.wave == 1 and progression.picks[client].is_empty() and arena.builder.placed.is_empty() and arena.objective.health == 900 and arena.actors[client].stats.melee_damage == 30
			handshake.confirm_reset.rpc_id(1)
		if sent_reset:
			reset_wait += delta
			if reset_wait > 0.7: finish(true)
	return false

func finish(ok: bool, error: String = "") -> void:
	var passed: bool = ok and checks.values().all(func(v): return bool(v))
	var result := {"role": role, "passed": passed, "checks": checks, "error": error}
	FileAccess.open(report, FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print("RUN_NETWORK_TEST ", JSON.stringify(result))
	if session and session.active: session.leave("Run network check complete")
	quit(0 if passed else 1)
