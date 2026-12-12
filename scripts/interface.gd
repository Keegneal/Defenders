extends CanvasLayer
var root: Control
var menu: PanelContainer
var header: Control
var loadout: PanelContainer
var name_input: LineEdit
var room_input: LineEdit
var address_input: LineEdit
var status: Label
var roster: Label
var lobby_label: Label
var online_controls: VBoxContainer
var party_controls: VBoxContainer
var local_controls: VBoxContainer
var local_toggle: Button
var start_button: Button
var invite_button: Button
var copy_button: Button
var lobby_id_field: LineEdit
var invite_dialog: AcceptDialog
var invite_list: VBoxContainer
var invite_status: Label
var overlay_button: Button
var friend_buttons: Dictionary = {}
var resume_button: Button
var hud: Label
var target_hud: Label
var reticle: Label
var objective_hud: Label
var build_hud: Label
var controls_hud: Label
var round_hud: Label
var restart_button: Button
var _local_open := false
var _message_until := 0.0

func _ready() -> void:
	_bind_scene()
	Session.changed.connect(_refresh)
	Session.message_changed.connect(func(text: String):
		status.text = text
		_message_until = Time.get_ticks_msec() * 0.001 + 3.0)
	Session.match_started.connect(_refresh)
	Session.invite_picker_requested.connect(_open_invite_picker)
	Session.ended.connect(func(): invite_dialog.hide())
	_refresh()

func _bind_scene() -> void:
	root = $Root
	menu = $Root/MenuCenter/Screen/Layout/Menu
	header = $Root/MenuCenter/Screen/Header
	loadout = $Root/MenuCenter/Screen/Layout/Loadout
	loadout.changed.connect(_refresh)
	var column := $Root/MenuCenter/Screen/Layout/Menu/Content
	name_input = column.get_node("NameInput")
	online_controls = column.get_node("MainMenu")
	party_controls = column.get_node("Lobby")
	status = column.get_node("Status")
	room_input = online_controls.get_node("JoinRow/LobbyInput")
	local_controls = online_controls.get_node("LocalControls")
	address_input = local_controls.get_node("JoinRow/AddressInput")
	local_toggle = online_controls.get_node("LocalToggle")
	lobby_label = party_controls.get_node("PartyInfo")
	lobby_id_field = party_controls.get_node("LobbyID")
	roster = party_controls.get_node("Roster")
	invite_button = party_controls.get_node("InviteFriends")
	copy_button = party_controls.get_node("CopyLobbyID")
	start_button = party_controls.get_node("StartMatch")
	resume_button = party_controls.get_node("Resume")
	hud = $Root/HUD/Margin/Content/PlayerStatus
	target_hud = $Root/HUD/Margin/Content/TargetStatus
	reticle = $Root/HUD/Reticle
	objective_hud = $Root/HUD/Margin/Content/ObjectiveHealth
	build_hud = $Root/HUD/Margin/Content/BuildStatus
	controls_hud = $Root/HUD/Margin/Content/ControlsHint
	round_hud = $Root/HUD/Margin/Content/RoundStatus
	restart_button = party_controls.get_node("RestartDefense")
	invite_dialog = $Root/InviteFriends
	invite_list = invite_dialog.get_node("Content/Scroll/Friends")
	invite_status = invite_dialog.get_node("Content/Status")
	overlay_button = invite_dialog.get_node("Content/OpenOverlay")
	invite_dialog.get_ok_button().text = "Close"
	online_controls.get_node("HostSteam").pressed.connect(func():
		Session.player_name = name_input.text
		Session.scenario = str(loadout.get("mode"))
		Session.host_steam())
	online_controls.get_node("JoinRow/JoinSteam").pressed.connect(func():
		Session.player_name = name_input.text
		Session.join_steam(room_input.text))
	online_controls.get_node("PlaySolo").pressed.connect(func():
		Session.player_name = name_input.text
		Session.scenario = str(loadout.get("mode"))
		Session.host_local(Session.DEFAULT_PORT, true)
		Session.start_match())
	local_toggle.pressed.connect(func():
		_local_open = not _local_open
		_refresh())
	local_controls.get_node("HostLocal").pressed.connect(func():
		Session.player_name = name_input.text
		Session.scenario = str(loadout.get("mode"))
		Session.host_local())
	local_controls.get_node("JoinRow/JoinLocal").pressed.connect(func():
		Session.player_name = name_input.text
		Session.join_local(address_input.text))
	invite_button.pressed.connect(Session.invite_friends)
	copy_button.pressed.connect(_copy_lobby_id)
	start_button.pressed.connect(Session.start_match)
	restart_button.pressed.connect(func():
		var arena = get_parent().get_node_or_null("Arena")
		if arena: arena.restart_round())
	resume_button.pressed.connect(func(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	party_controls.get_node("Leave").pressed.connect(Session.leave)
	column.get_node("CancelConnection").pressed.connect(func(): Session.leave("Connection canceled."))
	overlay_button.pressed.connect(Session.open_invite_overlay)
	invite_dialog.get_node("Content/CopyInstead").pressed.connect(func():
		invite_dialog.hide()
		_copy_lobby_id())

func _copy_lobby_id() -> void:
	if Session.lobby_id <= 0 or Session.transport != "Steam":
		Session.set_message("Host or join a Steam party first.")
		return
	var value := str(Session.lobby_id)
	lobby_id_field.text = value
	lobby_id_field.grab_focus()
	lobby_id_field.select_all()
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(value)
		if DisplayServer.clipboard_get() == value:
			Session.set_message("Lobby ID copied. Send it to your friend; they can paste it into Join.")
			return
	Session.set_message("Lobby ID selected above. Press Ctrl+C to copy it, or send the displayed number.")

func _open_invite_picker() -> void:
	for child in invite_list.get_children():
		invite_list.remove_child(child)
		child.queue_free()
	friend_buttons.clear()
	var friends: Array = Session.get_invitable_friends()
	for friend in friends:
		var row = invite_dialog.get_node("Content/FriendRowTemplate").duplicate()
		invite_list.add_child(row)
		row.show()
		row.get_node("FriendName").text = str(friend.name)
		var button: Button = row.get_node("Invite")
		button.pressed.connect(_send_invite.bind(int(friend.id), str(friend.name)))
		friend_buttons[int(friend.id)] = button
	invite_dialog.get_node("Content/EmptyState").visible = friends.is_empty()
	invite_status.text = "Choose a friend to send an invite."
	overlay_button.disabled = not Session.overlay_available()
	if overlay_button.disabled:
		overlay_button.tooltip_text = "Steam's overlay is unavailable in this session. The Invite buttons above work without it."
	invite_dialog.popup_centered(Vector2i(560, 450))

func _send_invite(id: int, display_name: String) -> void:
	if Session.send_friend_invite(id, display_name):
		invite_status.text = "Invite sent to " + display_name + "."
		var button: Button = friend_buttons.get(id)
		if button:
			button.text = "Sent"
			button.disabled = true
	else:
		invite_status.text = Session.message

func _refresh() -> void:
	if not root:
		return
	online_controls.visible = not Session.active and not Session.busy
	party_controls.visible = Session.active and not Session.players.is_empty()
	name_input.visible = not Session.active and not Session.busy
	menu.get_node("Content/NameLabel").visible = name_input.visible
	local_controls.visible = _local_open
	var cancel = menu.find_child("CancelConnection", true, false)
	if cancel:
		cancel.visible = Session.busy
	invite_button.visible = Session.transport == "Steam"
	copy_button.visible = Session.lobby_id > 0
	lobby_id_field.visible = Session.lobby_id > 0
	lobby_id_field.text = str(Session.lobby_id) if Session.lobby_id > 0 else ""
	start_button.visible = not Session.started
	start_button.disabled = not Session.is_host() or Session.busy
	resume_button.visible = Session.started
	lobby_label.text = "%s  •  %d / 4 players" % [Session.transport, Session.players.size()]
	roster.text = ""
	for id in Session.players:
		roster.text += "•  %s  ·  %s%s\n" % [Session.players[id].name, str(Session.players[id].get("relic", "knight")).capitalize(), "  (host)" if id == 1 else ""]
	status.text = Session.message

func _process(_delta: float) -> void:
	var arena = get_parent().get_node_or_null("Arena")
	var center := root.get_node("MenuCenter") as Control
	var minimum: Vector2 = center.get_node("Screen").get_combined_minimum_size() + Vector2(40, 40)
	var available := root.get_viewport_rect().size
	center.pivot_offset = center.size * 0.5
	center.scale = Vector2.ONE * minf(1.0, minf(available.x / minimum.x, available.y / minimum.y))
	menu.visible = (not Session.started or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED) and (not arena or arena.round_state != RoundState.DRAFTING)
	root.get_node("MenuBackdrop").visible = menu.visible
	# The title and loadout belong to the home screen; lobby and run menus keep the single panel.
	var home := not Session.active and not Session.busy
	header.visible = menu.visible and home
	loadout.visible = menu.visible and home
	root.get_node("HUD").visible = Session.started and arena != null and not menu.visible and arena.round_state in [RoundState.BUILDING, RoundState.DEFENDING]
	var column := menu.get_node("Content")
	var title := column.get_node("Title") as Label
	var subtitle := column.get_node("Subtitle") as Label
	var details := party_controls.get_node("RunDetails") as Label
	details.visible = Session.started
	title.text = "YOUR PARTY" if Session.active else ("CONNECTING" if Session.busy else "READY TO DEFEND")
	subtitle.text = "%s  ·  %s  ·  %s" % [Session.character.to_upper(), Session.relic.capitalize().to_upper(), "WARRIOR TRIAL" if (str(loadout.get("mode")) if not Session.active else Session.scenario) == "trial" else "FULL SIEGE"]
	if not Session.started or not arena:
		restart_button.visible = false
		return
	restart_button.visible = arena.is_round_over()
	restart_button.disabled = not Session.is_host()
	resume_button.visible = not arena.is_round_over()
	title.text = "RUN MENU"
	subtitle.text = "WAVE %d / %d  ·  THE DEFENSE CONTINUES" % [arena.progression.wave, arena.wave_count]
	var upgrades: String = arena.progression.summary(multiplayer.get_unique_id())
	var trial: bool = arena.is_trial()
	if trial:
		var path: Dictionary = Session.WarriorPath.PATHS[arena.relic_id_for(multiplayer.get_unique_id())]
		details.text = "%s   /   Q   %s\n%s\n%s" % [path.title.to_upper(), path.skill, path.action, path.passive]
	else:
		details.text = "YOUR AWAKENINGS\n" + (upgrades if not upgrades.is_empty() else "Clear a wave to choose your first Awakening.")
	var help_text := "The shared world keeps running while this menu is open."
	if arena.round_state == RoundState.LOST:
		title.text = "RELIC LOST"
		subtitle.text = "REACHED WAVE %d / %d" % [arena.progression.wave, arena.wave_count]
		help_text = "Start a new run to try again." if Session.is_host() else "Waiting for the host to start a new run."
	elif arena.round_state == RoundState.CLEARED:
		title.text = "RUN COMPLETE"
		subtitle.text = "%d WAVES DEFENDED" % arena.wave_count
		help_text = "The relic survived. Start another run or try a different path." if Session.is_host() else "The relic survived. Waiting for the host."
	elif arena.round_state == RoundState.BUILDING:
		help_text = "Build defenses before the timer expires. The shared world keeps running while this menu is open."
	if Time.get_ticks_msec() * 0.001 >= _message_until: status.text = help_text
