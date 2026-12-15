extends SceneTree
## Check the live build display and lane readings without graphics or network peers.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var arena = main.get_node("Arena")
	var session = root.get_node("Session")
	var hud = main.get_node("Interface/Root/HUD")
	var view = hud.get_node("CombatHud")
	session.scenario = "trial"
	session.host_local(17932, true)
	session.start_match()
	arena.set_physics_process(false)
	var lanes = arena.active_lanes()
	var checks := {}
	view._scan_walls()
	checks.empty = view._walls == {"Mill": -1.0, "Orchard": -1.0}
	for i in range(3):
		var lane = lanes[i%2]
		var p = lane.to_global(lane.curve.sample_baked(lane.curve.get_baked_length()*0.4))
		var wall = arena.builder._spawn("Wall%d" % i, "barricade", p, 0, 1)
		if i == 2: wall.health = int(wall.max_health*0.2)
	view._scan_walls()
	checks.weakest = view._walls.Mill <= view.CRITICAL and view._walls.Mill > 0 and view._walls.Orchard == 1.0
	arena.builder.placed.Wall2.is_shield = true
	view._scan_walls()
	checks.ignores_shield = view._walls.Mill == 1.0
	arena.builder.placed.Wall0.health = 0
	view._scan_walls()
	checks.destroyed = view._walls.Mill == -1.0
	var passed := not checks.values().has(false)
	print("GRIM_HUD ", checks)
	session.leave("HUD test complete")
	quit(0 if passed else 1)
