extends SceneTree
## Real scenes, fixed positions and host clocks. No Steam lobby or save required.
var checks := {}
var arena: Node
var session: Node
var builder: Node

func _initialize() -> void:
	call_deferred("run")

func spawn_enemy(enemy, pos: Vector3) -> void:
	enemy.position = pos
	enemy.velocity = Vector3.ZERO
	enemy.active = true
	enemy.health = 120
	enemy.clear_marks()
	enemy.update_collision()

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	arena = main.get_node("Arena")
	session = root.get_node("Session")
	builder = arena.builder
	session.scenario = "trial"
	session.host_local(17901, true)
	session.players[2] = {"name":"Leader", "relic":"warlord"}
	session.players[3] = {"name":"Sustain", "relic":"blood_knight"}
	arena._sync_roster()
	session.start_match()
	arena.set_physics_process(false)
	var skill = arena.abilities
	var epoch: int = arena.round_serial
	checks.trial = arena.wave_count == 3 and arena.active_lanes().size() == 2
	checks.no_relic = session._clean_relic("death") == "knight"
	checks.no_cast_during_build = not skill.accept(1, 0.0, epoch)
	for peer in [1,2,3]:
		var path = arena.relic_for(peer)
		path.begin_build_phase()
		checks["funds%d"%peer] = path.balance(peer) == 60 and path.build_cost("barricade") == 15 and path.build_cost("ballista") == 30
		path.pay(peer, 30)
		path.refund(peer, 15)
		checks["refund%d"%peer] = path.balance(peer) == 45
	var origin := Vector3(-32, 0.05, 14)
	var knight = arena.actors[1]
	knight.position = origin
	arena.actors[2].position = origin + Vector3(3,0,0)
	var medic = arena.actors[3]
	medic.position = origin + Vector3(5,0,0)
	for i in range(4): await physics_frame
	arena.skip_build()
	for peer in [1,2,3]: checks["charge%d"%peer] = arena.command_buffer.can_charge(peer)
	checks.reject_stale = not skill.accept(1, 0.0, epoch - 1) and not skill.accept(1, NAN, epoch)
	checks.wall = skill.accept(1, 0.0, epoch)
	if not checks.wall: print("wall failure: ",skill.feedback)
	if checks.wall:
		var wall = builder.placed.Shield1
		checks.real_shield = wall.is_shield and wall.collision_layer == 9 and wall.health == 250 and wall.snapshot().shield
		checks.wall_cooldown = not skill.accept(1, 0.0, epoch) and skill.snapshot()[1] > 11.9
		checks.shield_free = arena.relic_for(1).balance(1) == 45
		skill.simulate(6.1)
		checks.expiry = not builder.placed.has("Shield1")
	var enemies: Array = arena.enemies.values()
	var a = enemies[0]
	var b = enemies[1]
	var c = enemies[2]
	var d = enemies[3]
	for i in range(4): spawn_enemy(enemies[i], origin + Vector3(0, 0, 4 + i * 2))
	knight.position = origin + Vector3(-4,0,0)
	var gun = builder._spawn("First", "ballista", origin, 0.0, 2)
	for i in range(3): await physics_frame
	checks.invalid_focus = not skill.accept(2, PI, epoch, str(c.name)) and not skill.accept(2, 0.0, epoch, "missing")
	checks.focus = skill.accept(2, 0.0, epoch, str(c.name)) and c.has_mark("focus") and c.snapshot().m.has("focus")
	gun.simulate(arena.enemies,0.016)
	for i in range(30): gun.simulate(arena.enemies,1.0/60.0)
	print("pierce hp ",[a.health,b.health,c.health,d.health])
	checks.pierce_three = a.health == 80 and b.health == 80 and c.health == 80 and d.health == 120
	# Separate the focused target from the nearest and verify an ally's aim.
	c.position.x += 2
	for i in range(2): await physics_frame
	builder._erase("First")
	var harpoon = builder._spawn("Second","ballista",origin,0.0,1)
	for i in range(2): await physics_frame
	harpoon.simulate(arena.enemies, 0.016)
	checks.team_focus = harpoon.aim > 0.2
	for i in range(30): harpoon.simulate(arena.enemies, 1.0/60.0)
	checks.harpoon = c.has_mark("pinned") and c.health == 40
	var pos: Vector3 = c.position
	c.simulate(arena.actors,0.1,arena.objective,10)
	checks.pinned_stops_motion = pos.is_equal_approx(c.position)
	c.tick_marks(1.3)
	checks.pin_expires = not c.has_mark("pinned") and c.has_mark("focus")
	var barrier = builder._spawn("Wall", "barricade", origin + Vector3(5,0,3),0.0,3)
	for i in range(2): await physics_frame
	checks.no_waste = not skill.accept(3, 0.0, epoch) and medic.health == 100
	barrier.health = 200
	medic.set_health(15)
	checks.nonlethal = not skill.accept(3, 0.0, epoch) and medic.health == 15
	medic.set_health(100)
	checks.pact = skill.accept(3, 0.0, epoch) and medic.health == 85 and barrier.health == 350
	checks.no_double_cost = not skill.accept(3, 0.0, epoch) and medic.health == 85
	arena._on_melee_hit(b,3)
	arena.relic_by_id("blood").simulate(0.51)
	checks.bleed = b.has_mark("bleed") and b.mark_peer("bleed") == 3 and b.health == 78
	barrier.receive_damage(10,b)
	checks.heals = barrier.health == 365
	barrier.receive_damage(10,a)
	checks.normal_hit = barrier.health == 355
	arena._finish_round(RoundState.CLEARED)
	checks.next_build = arena.round_state == RoundState.BUILDING and arena.progression.wave == 2 and arena.progression.offers.is_empty()
	checks.carried = arena.relic_for(1).balance(1) == 75 and builder.placed.has("Wall")
	checks.cleaned = not c.has_mark("focus") and not b.has_mark("bleed") and skill.cooldown(1) == 0.0
	arena.skip_build()
	arena._finish_round(RoundState.CLEARED)
	arena.skip_build()
	arena._finish_round(RoundState.CLEARED)
	checks.final_clear = arena.round_state == RoundState.CLEARED
	arena.restart_round()
	checks.restart = arena.relic_for(3).balance(3) == 60 and builder.placed.is_empty()
	session.leave("Warrior test complete")
	var passed := checks.values().all(func(ok): return ok)
	print("WARRIOR_TEST ",JSON.stringify({"checks":checks,"passed":passed}))
	quit(0 if passed else 1)
