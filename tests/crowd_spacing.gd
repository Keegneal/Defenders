extends SceneTree
## Real capsule physics: front-line pressure, open-space swarming and delayed hits.
class TestCore extends StaticBody3D:
	var health := 100000
	func damage(amount: int) -> void: health -= amount

class TestPlayer extends CharacterBody3D:
	var health := 100

func _initialize() -> void: call_deferred("run")

func run() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	box(world, Vector3(0, -0.5, 5), Vector3(16, 1, 60))
	box(world, Vector3(-2.7, 2, 5), Vector3(1, 4, 60))
	box(world, Vector3(2.7, 2, 5), Vector3(1, 4, 60))
	var core := TestCore.new()
	core.position = Vector3(0, 1, 23)
	world.add_child(core)
	var barrier = load("res://scenes/defenses/barricade.tscn").instantiate()
	barrier.position = Vector3(0, 0, 12)
	world.add_child(barrier)
	var beans: Array = []
	for i in range(12):
		var bean = load("res://scenes/actors/bean_enemy.tscn").instantiate()
		bean.name = "Bean%02d" % i
		world.add_child(bean)
		bean.position = Vector3(-0.65 if i % 2 == 0 else 0.65, 0.05, -(i / 2) * 1.4)
		bean.route_points = PackedVector3Array([Vector3(0, 0, 8), Vector3(0, 0, 20)])
		bean.start_delay = 0
		beans.append(bean)
	var minimum_gap := INF
	var maximum_height := 0.0
	var front_attackers := {}
	for tick in range(900):
		for bean in beans: bean.simulate({}, 1.0 / 60.0, core, tick / 60.0)
		for bean in beans:
			if bean._melee.windup_left > 0: front_attackers[str(bean.name)] = true
		await physics_frame
		if tick > 120:
			minimum_gap = minf(minimum_gap, closest_pair(beans))
			for bean in beans: maximum_height = maxf(maximum_height, bean.position.y)
	var checks := {
		"separate_bodies": minimum_gap >= 0.97,
		"no_piling_up": maximum_height < 0.15,
		"multiple_front_attackers": front_attackers.size() >= 3 and barrier.health < barrier.max_health and barrier.health > 0,
		"barrier_holds_queue": beans.all(func(b): return b.position.z < 12.0),
		"barrier_front_only": beans.all(func(b): return b._melee.slot < 0 or b.position.z < 12.0),
	}
	barrier.receive_damage(barrier.max_health)
	for tick in range(900):
		for bean in beans: bean.simulate({}, 1.0 / 60.0, core, (tick + 900) / 60.0)
		await physics_frame
	checks.continue_after_barrier_breaks = beans.all(func(b): return b.position.z > 12.5)
	checks.core_still_attacked = core.health < 100000
	checks.separate_at_core = closest_pair(beans) >= 0.97
	var dead = beans[0]
	dead.damage(dead.max_health)
	checks.dead_body_releases_space = dead.collision_layer == 0 and dead.collision_mask == 0
	# Single-file arrivals must fill the front, sides and rear in open space.
	world.queue_free()
	await physics_frame
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	box(world, Vector3(0, -0.5, 0), Vector3(30, 1, 30))
	core = TestCore.new()
	core.position = Vector3(0, 1.2, 0)
	var core_shape := CollisionShape3D.new()
	var core_box := BoxShape3D.new()
	core_box.size = Vector3(2.4, 2.4, 2.4)
	core_shape.shape = core_box
	core.add_child(core_shape)
	world.add_child(core)
	beans.clear()
	var swarm_attackers := {}
	for i in range(8):
		var bean = load("res://scenes/actors/bean_enemy.tscn").instantiate()
		bean.name = "Swarm%02d" % i
		world.add_child(bean)
		bean.position = Vector3(0, 0.05, -4.0 - i * 1.4)
		bean.route_points = PackedVector3Array([Vector3(0, 0, -3)])
		bean.start_delay = 0
		beans.append(bean)
	for tick in range(1080):
		for bean in beans:
			bean.simulate({}, 1.0 / 60.0, core, tick / 60.0)
			if bean._melee.windup_left > 0: swarm_attackers[str(bean.name)] = true
		await physics_frame
	checks.single_file_becomes_swarm = swarm_attackers.size() == 8 and beans.all(func(b): return b._flat_distance(core.global_position) < 3.0)
	checks.swarm_uses_sides_and_rear = beans.any(func(b): return b.position.z > 0.5) and beans.any(func(b): return absf(b.position.x) > 2.0)
	checks.swarm_bodies_separate = closest_pair(beans) >= 0.97
	# Wind-up protects against immediate contact damage and can be interrupted.
	for i in range(1, beans.size()): beans[i].damage(beans[i].max_health)
	var attacker = beans[0]
	attacker.reset_for_round()
	attacker.position = Vector3(0, 0.05, -2.65)
	attacker.route_points = PackedVector3Array([Vector3(0, 0, -3)])
	attacker.start_delay = 0
	var before: int = core.health
	attacker.simulate({}, 1.0 / 60.0, core, 0)
	checks.no_contact_damage = core.health == before and attacker._melee.windup_left > 0
	for tick in range(10):
		attacker.simulate({}, 1.0 / 60.0, core, 0)
		await physics_frame
	checks.windup_delays_damage = core.health == before
	attacker.stagger(Vector3.ZERO)
	for tick in range(10):
		attacker.simulate({}, 1.0 / 60.0, core, 0)
		await physics_frame
	checks.stagger_interrupts_hit = core.health == before and attacker._melee.windup_left == 0
	attacker._stagger = 0
	for tick in range(25):
		attacker.simulate({}, 1.0 / 60.0, core, 0)
		await physics_frame
	checks.hit_after_windup = core.health == before - attacker.attack_damage
	var player := TestPlayer.new()
	player.position = Vector3(7, 0, 0)
	world.add_child(player)
	attacker._melee.reset()
	attacker.cooldown = 0
	attacker.position = Vector3(7, 0.05, 1.3)
	attacker.struck_player.connect(func(victim, amount): victim.health -= amount)
	attacker._melee.set_target(player, "player")
	attacker._melee.approach()
	attacker._melee.tick(0.15)
	checks.player_hit_delayed = player.health == 100 and attacker._melee.windup_left > 0
	player.position.z -= 4.0
	attacker._melee.tick(0.3)
	checks.moving_out_of_reach_cancels_hit = player.health == 100 and attacker._melee.windup_left == 0
	var passed: bool = checks.values().all(func(v): return bool(v))
	if not passed: print("CROWD_POSITIONS ", beans.map(func(b): return str(b.position)))
	print("CROWD_SPACING_TEST ", JSON.stringify({"passed": passed, "checks": checks, "minimum_center_spacing": minimum_gap, "maximum_height": maximum_height}))
	quit(0 if passed else 1)

func closest_pair(beans: Array) -> float:
	var nearest := INF
	for i in range(beans.size()):
		for j in range(i):
			var offset: Vector3 = beans[i].position - beans[j].position
			nearest = minf(nearest, Vector2(offset.x, offset.z).length())
	return nearest

func box(parent: Node3D, location: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	body.position = location
	parent.add_child(body)
