extends SceneTree
var host := false
var arena: Node
var session: Node
var t := 0.0
var step := 0
var done := false
func _initialize():
	host = OS.get_cmdline_user_args().has("host")
	call_deferred("setup")
func setup():
	var main=load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene=main
	arena=main.get_node("Arena")
	arena.command_buffer.input_source=func():return {"motion":Vector2.ZERO,"yaw":0.0,"jump":false}
	session=root.get_node("Session")
	session.scenario="trial"
	if host:session.host_local(17996)
	else:session.join_local("127.0.0.1",17996)
func _process(delta):
	if not session or done:return false
	if host and session.players.size()==2 and not session.started:session.start_match()
	if not session.started:return false
	t+=delta
	var peer=1
	for id in arena.actors:
		if id!=1:peer=id
	if peer==1:return false
	var b=arena.builder
	if host and step==0:
		arena.actors[peer].position=Vector3(-27,0.05,17)
		arena.actors[1].position=Vector3(-23,0.05,17)
		arena.skip_build()
		for e in arena.enemies.values():
			e.start_delay=1000.0
			e.active=false
			e.update_collision()
		step=1
	if not host and t>0.9 and step==0:
		b.select("barricade")
		b.candidate=Vector3(-32,0,20)
		b.placement_reason=""
		b.place_local()
		step=1
	if host and step==1 and b.placed.size()==1:
		b.placed.values()[0].health=40
		step=2
	if not host and step==1 and b.placed.size()==1 and b.placed.values()[0].health==40 and not b.working:
		b.select("repair")
		b.repair_id=str(b.placed.keys()[0])
		b.placement_reason=""
		b.place_local()
		step=2
	if t>6.7:
		var money=arena.relic_for(peer).balance(peer)
		var ok=step==2 and money==35 and b.placed.size()==1 and b.placed.values()[0].health==b.placed.values()[0].max_health
		print("FIELD_PEER ",ok," step ",step," purse ",money," message ",b.message)
		done=true
		if host: get_tree_delay(ok)
		else: quit(0 if ok else 1)
	return false
func get_tree_delay(ok):
	await create_timer(1.5).timeout
	quit(0 if ok else 1)
