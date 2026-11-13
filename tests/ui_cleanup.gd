extends SceneTree
## Native UI check; optionally save screenshots with --capture-dir=<folder>.
var output := ""
var checks := {}

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="): output = arg.trim_prefix("--capture-dir=")
	call_deferred("run")

func settle() -> void:
	for i in range(12): await process_frame

func capture(name: String) -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	checks["capture_" + name] = root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK

func run() -> void:
	root.size = Vector2i(1280, 800)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var arena = main.get_node("Arena")
	var ui = main.get_node("Interface")
	var session = root.get_node("Session")
	var hud = ui.get_node("Root/HUD")
	var content = hud.get_node("Margin/Content")
	await settle()
	# These checks cover the classic boxed panels (F3); the drawn CombatHud replaces them by default.
	checks.drawn_hud_present = hud.modern and hud.has_node("CombatHud")
	hud.modern = false
	checks.home_hides_hud = ui.menu.visible and not hud.visible
	checks.blood_explained_before_play = "BLOOD RELIC" in ui.loadout.get_node("Margin/Column/RelicInfo").text
	checks.home_loadout_selects_knight_and_blood = ui.loadout.visible and ui.header.visible and ui.loadout.character == "knight" and ui.loadout.relic == "blood" and session.character == "knight" and session.relic == "blood"
	await capture("ui-home")
	session.host_local(17923, true)
	session.start_match()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await settle()
	checks.build_layout = hud.visible and content.get_node("BuildPanel").visible and not content.get_node("TargetPanel").visible
	checks.game_input_passes_through = hud.mouse_filter == Control.MOUSE_FILTER_IGNORE and content.mouse_filter == Control.MOUSE_FILTER_IGNORE
	checks.no_bottom_panel_overlap = not content.get_node("PlayerPanel").get_global_rect().intersects(content.get_node("BuildPanel").get_global_rect()) and not content.get_node("BuildPanel").get_global_rect().intersects(content.get_node("AbilityPanel").get_global_rect())
	var actor = arena.actors[1]
	actor.set_health(80)
	arena.objective.damage(100)
	await settle()
	checks.health_bars_track_damage = content.get_node("PlayerBar").value == 80 and content.get_node("RelicBar").value == 800
	checks.local_nameplate_hidden = not actor.title.visible
	await capture("ui-build")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_1
	key.keycode = KEY_1
	key.pressed = true
	Input.parse_input_event(key)
	await settle()
	checks.build_shortcut_and_highlight = arena.builder.selected == "barricade" and content.get_node("Slot1").get_theme_stylebox("panel").border_color != content.get_node("Slot2").get_theme_stylebox("panel").border_color
	arena.set_physics_process(false)
	arena._begin_wave()
	var target = arena.enemies.values()[0]
	target.position = actor.position + Vector3(0, 0, 3)
	target.active = true
	target.health = 90
	arena.relic_for(1).apply_bleed(target, 1)
	target.update_collision()
	arena.abilities.ready_at[1] = arena._now + 6.0
	arena.progression.picks[1] = ["edge", "edge", "focus"]
	arena.progression.apply_upgrades()
	await settle()
	checks.combat_layout = not content.get_node("BuildPanel").visible and content.get_node("TargetPanel").visible and content.get_node("TargetBar").value == 90
	checks.cooldown_meter = content.get_node("AbilityStatus").text == "6.0 s" and content.get_node("AbilityBar").value < 1
	checks.blood_hud_and_target = "BLOOD" in content.get_node("RelicStatus").text and "BLEED" in content.get_node("TargetStatus").text
	checks.blood_kit_panel = content.get_node("BloodPanel").visible and "BLOOD" in content.get_node("BloodTitle").text and "Crimson Sweep" in content.get_node("HarvestStatus").text and "Sanguine Charge" in content.get_node("ChargeStatus").text and "Blood Tide" in content.get_node("TideStatus").text and "Blood Oath" in content.get_node("OathStatus").text and not content.get_node("BloodPanel").get_global_rect().intersects(content.get_node("AbilityPanel").get_global_rect())
	await capture("ui-combat")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await settle()
	checks.menu_reviews_upgrades = ui.menu.visible and not hud.visible and "Tempered Edge" in ui.party_controls.get_node("RunDetails").text
	await capture("ui-run-menu")
	session.set_message("Lobby ID copied.")
	await settle()
	checks.menu_keeps_action_feedback = ui.status.text == "Lobby ID copied."
	arena._finish_round("cleared")
	arena.progression.offers[1] = ["deep_wounds", "crimson_bolts", "blood_tide"]
	session.players[42] = {"name": "Other Defender"}
	arena._sync_roster()
	await settle()
	var draft = ui.get_node("Root/CardDraft")
	checks.draft_replaces_hud = draft.visible and not hud.visible and not ui.menu.visible
	checks.blood_awakening_categories = "BLOOD" in draft.column.get_node("Cards/Card2/Column/Category").text
	await capture("ui-cards")
	root.size = Vector2i(960, 600)
	await settle()
	for i in range(3):
		var button = draft.get_node("Center/Panel/Margin/Column/Cards/Card%d/Column/Choose" % (i + 1))
		checks["small_card_%d_fits" % i] = root.get_visible_rect().encloses(button.get_global_rect())
	await capture("ui-cards-small")
	draft.get_node("Center/Panel/Margin/Column/Cards/Card2/Column/Choose").pressed.emit()
	await settle()
	checks.selected_waiting_state = arena.round_state == "drafting" and draft.column.get_node("Cards/Card2/Column/Choose").disabled and "OWNED" in draft.column.get_node("Cards/Card2/Column/Stacks").text and "Waiting" in draft.column.get_node("Status").text
	await capture("ui-cards-waiting")
	arena.progression.choose(42, str(arena.progression.offers[42][0]), arena.round_serial)
	await settle()
	checks.choice_returns_control = arena.round_state == "building" and not draft.visible and hud.visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	checks.small_hud_no_overlap = not content.get_node("PlayerPanel").get_global_rect().intersects(content.get_node("BuildPanel").get_global_rect())
	await capture("ui-build-small")
	session.players.erase(42)
	arena._sync_roster()
	var passed: bool = checks.values().all(func(v): return bool(v))
	print("UI_CLEANUP_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	session.leave("UI check complete")
	quit(0 if passed else 1)
