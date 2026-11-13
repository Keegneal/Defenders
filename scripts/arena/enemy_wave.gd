class_name EnemyWave
extends Node
## Owns the stable enemy pool and its simulation and replication state.

var arena: Node
var enemies: Dictionary = {}

func prepare(lanes: Array[Node], container: Node3D, on_player_struck: Callable) -> void:
	# All peers create the same stable nodes; only the host simulates them.
	var batch_size: int = clampi(arena.spawn_batch_size,1,8)
	var reserve_multiplier: float = 1.0 + arena.extra_player_enemies * (Session.MAX_PLAYERS - 1) if arena.scale_with_players else 1.0
	var pool_size := maxi(1, roundi(clampi(arena.wave_size,1,100) * reserve_multiplier))
	for i in range(pool_size):
		var lane: int = i % lanes.size()
		var row: int = i / lanes.size()
		var batch: int = row / batch_size
		var slot: int = row % batch_size
		var enemy = arena.enemy_scene.instantiate()
		enemy.name = ["SentinelWest","SentinelCenter","SentinelEast"][i] if i<3 else "Bean%03d"%(i+1)
		enemy.route_path = NodePath("../../Courtyard/Routes/"+str(lanes[lane].name))
		enemy.start_delay = batch*arena.spawn_batch_interval
		enemy.move_speed = arena.enemy_speed
		enemy.max_health = arena.enemy_health
		enemy.struck_player.connect(on_player_struck)
		enemy.lane_offset = ([-0.7,0.7][slot%2] if batch_size>1 else 0.0)
		enemy.spawn_back_offset = (slot/2)*1.35
		enemy.body_color = [Color("779d97"),Color("b09070"),Color("9681b1")][lane]
		container.add_child(enemy)
		enemies[str(enemy.name)] = enemy

## Host: spread the pool over the routes in use, keeping the batch layout of prepare().
func assign_lanes(lanes: Array[Node]) -> void:
	var batch_size: int = clampi(arena.spawn_batch_size,1,8)
	var i := 0
	for enemy in enemies.values():
		var lane: int = i % lanes.size()
		var slot: int = (i / lanes.size()) % batch_size
		enemy.route_path = NodePath("../../Courtyard/Routes/"+str(lanes[lane].name))
		enemy.lane_offset = ([-0.7,0.7][slot%2] if batch_size>1 else 0.0)
		enemy.spawn_back_offset = (slot/2)*1.35
		i += 1

func reset() -> void:
	for enemy in enemies.values(): enemy.reset_for_round()

func stop_combat() -> void:
	for enemy in enemies.values(): enemy.stop_combat()

func simulate(actors: Dictionary, delta: float, objective: Node3D, elapsed: float) -> void:
	for enemy in enemies.values(): enemy.simulate(actors, delta, objective, elapsed)

func snapshot() -> Dictionary:
	var states := {}
	for id in enemies: states[id] = enemies[id].snapshot()
	return states

func apply_snapshot(states: Dictionary) -> void:
	for id in states:
		if enemies.has(id): enemies[id].apply_snapshot(states[id])

func spawned_enemies() -> int:
	return enemies.values().filter(func(enemy): return enemy.active).size()

func living_enemies() -> int:
	var count := 0
	for sentinel in enemies.values():
		if sentinel.health > 0: count += 1
	return count

func first_deployment_time() -> float:
	var earliest := INF
	for sentinel in enemies.values(): earliest = minf(earliest, sentinel.start_delay)
	return earliest if is_finite(earliest) else 0.0

func nearest_enemy(origin: Vector3, maximum: float = INF) -> CharacterBody3D:
	var target: CharacterBody3D
	for sentinel in enemies.values():
		var distance := origin.distance_to(sentinel.global_position)
		if sentinel.active and sentinel.health > 0 and distance < maximum:
			target = sentinel
			maximum = distance
	return target
