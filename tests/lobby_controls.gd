extends SceneTree
## Test the real UI callbacks with a fake Steam backend. Never sends a real invite.
class FakeSteam extends RefCounted:
	var invites: Array = []
	var overlay := false
	var opened_lobby := 0
	var joined_lobby := 0
	func run_callbacks() -> void: pass
	func leaveLobby(_id: int) -> void: pass
	func getFriendCount(_flags: int) -> int: return 2
	func getFriendByIndex(index: int, _flags: int) -> int: return 1001 + index
	func getFriendPersonaName(id: int) -> String: return "Test Alice" if id == 1001 else "Test Bob"
	func isOverlayEnabled() -> bool: return overlay
	func inviteUserToLobby(lobby: int, friend: int) -> bool:
		invites.append({"lobby": lobby, "friend": friend})
		return true
	func activateGameOverlayInviteDialog(lobby: int) -> void: opened_lobby = lobby
	func joinLobby(lobby: int) -> void: joined_lobby = lobby

var checks: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene = main
	var session = root.get_node("Session")
	var ui = main.get_node("Interface")
	var original_steam: Object = session.steam
	var original_ready: bool = session.steam_ready
	var original_clipboard := DisplayServer.clipboard_get() if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD) else ""
	var fake := FakeSteam.new()
	const LOBBY := 109775241234567890
	session.steam = fake
	session.steam_ready = true
	session.active = true
	session.transport = "Steam"
	session.lobby_id = LOBBY
	session.players = {1: {"name": "Test host"}}
	session.changed.emit()
	await process_frame
	checks.lobby_id_is_visible_selectable_text = ui.lobby_id_field.visible and ui.lobby_id_field.text == str(LOBBY) and not ui.lobby_id_field.editable
	ui.copy_button.pressed.emit()
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		checks.copy_button_writes_exact_64bit_id = DisplayServer.clipboard_get() == str(LOBBY)
		checks.copy_has_confirmation = "copied" in session.message
	else:
		checks.copy_has_manual_fallback = "selected" in session.message
	ui.invite_button.pressed.emit()
	await process_frame
	checks.invite_picker_opens_without_overlay = ui.invite_dialog.visible and ui.friend_buttons.size() == 2 and ui.overlay_button.disabled
	checks.opening_picker_does_not_send_invites = fake.invites.is_empty()
	ui.friend_buttons[1001].pressed.emit()
	checks.first_friend_button_targets_correct_friend = fake.invites.size() == 1 and fake.invites[0].friend == 1001 and fake.invites[0].lobby == LOBBY
	checks.invite_has_confirmation = ui.friend_buttons[1001].disabled and "Test Alice" in ui.invite_status.text
	ui.friend_buttons[1002].pressed.emit()
	checks.second_friend_button_targets_correct_friend = fake.invites.size() == 2 and fake.invites[1].friend == 1002
	session.open_invite_overlay()
	checks.unavailable_overlay_has_feedback = "unavailable" in session.message and fake.opened_lobby == 0
	fake.overlay = true
	session.open_invite_overlay()
	checks.overlay_uses_current_lobby = fake.opened_lobby == LOBBY
	session.leave("Reset lobby UI test")
	session.join_steam("  " + str(LOBBY) + "\n")
	checks.join_accepts_pasted_whitespace = fake.joined_lobby == LOBBY
	session.leave("Lobby UI tests complete")
	session.steam = original_steam
	session.steam_ready = original_ready
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(original_clipboard)
	checks.early_steam_initialization_configured = ProjectSettings.get_setting("steam/initialization/processes/initialize_on_startup", false) and int(ProjectSettings.get_setting("steam/initialization/app_data/app_id", 0)) == 480
	var passed := true
	for value in checks.values(): passed = passed and bool(value)
	print("LOBBY_CONTROLS_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	quit(0 if passed else 1)
