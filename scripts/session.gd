extends Node
## Connection/lobby lifecycle only. Gameplay authority lives in Arena.
signal changed
signal message_changed(text: String)
signal match_started
signal ended
signal invite_picker_requested

const MAX_PLAYERS := 4
const PROTOCOL := "defenders-bestiary-1"
## Keep the wire field "relic" for the loadout slot, now a Warrior path.
const WarriorPath = preload("res://scripts/warrior_path.gd")
const DEFAULT_PORT := 7777
var loadout_ids := WarriorPath.PATHS.keys()

var players: Dictionary = {}
var active := false
var started := false
var transport := ""
var player_name := "Defender"
# Local loadout from the home screen. Each player's relic travels in their lobby entry.
var character := "warrior"
var relic := "knight"
## "trial": the three-wave, two-lane Warrior Trial prototype. "" keeps the full five-wave siege.
var scenario := ""
var message := "Gather your party. Defend together."
var lobby_id := 0
var steam: Object
var steam_ready := false
var overlay_active := false
var _mouse_before_overlay := Input.MOUSE_MODE_VISIBLE
var busy := false
var _creating_lobby := false
var _joining_lobby := 0
var _deadline := 0.0
var _unregistered: Dictionary = {}

func _ready() -> void:
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_connection_failed)
	multiplayer.server_disconnected.connect(_server_left)
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_left)
	if Engine.has_singleton("Steam"):
		steam = Engine.get_singleton("Steam")
		steam.connect("lobby_created", _lobby_created)
		steam.connect("lobby_joined", _lobby_joined)
		steam.connect("join_requested", _invite_accepted)
		steam.connect("overlay_toggled", _overlay_toggled)
		# GodotSteam initializes at extension/core startup, before the graphics device.
		var initial: Dictionary = steam.call("get_steam_init_result")
		steam_ready = int(initial.get("status", -1)) == 0
	call_deferred("_check_launch_invite")

func _process(_delta: float) -> void:
	if steam_ready:
		steam.call("run_callbacks")
	if busy and _deadline > 0.0 and Time.get_ticks_msec() * 0.001 > _deadline:
		leave("Connection timed out. Please try again.")
	if is_host():
		for id in _unregistered.keys():
			if Time.get_ticks_msec() * 0.001 > float(_unregistered[id]):
				_unregistered.erase(id)
				multiplayer.multiplayer_peer.disconnect_peer(id)

func is_host() -> bool:
	return active and multiplayer.is_server()

func is_solo() -> bool:
	return transport == "Solo"

func set_message(text: String) -> void:
	message = text
	message_changed.emit(text)
	print("SESSION: ", text)

func _clean_name(value: String) -> String:
	var clean := value.strip_edges().replace("\n", " ").replace("\r", " ").replace("\t", " ").left(24)
	return clean if not clean.is_empty() else "Defender"

func _clean_relic(value: String) -> String:
	return value if loadout_ids.has(value) else "knight"

## Choose this player's relic. In a lobby that has not started, the host's roster updates too.
func set_relic(value: String) -> void:
	relic = _clean_relic(value)
	if not active or started: return
	if is_host():
		var id := multiplayer.get_unique_id()
		if players.has(id):
			players[id].relic = relic
			_broadcast_lobby()
	else:
		_update_relic.rpc_id(1, relic)

@rpc("any_peer", "call_remote", "reliable")
func _update_relic(value: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or started or not players.has(id): return
	players[id].relic = _clean_relic(value)
	_broadcast_lobby()

func host_local(port: int = DEFAULT_PORT, solo: bool = false) -> void:
	if active or busy:
		return
	var peer: MultiplayerPeer
	if solo:
		peer = OfflineMultiplayerPeer.new()
	else:
		var enet := ENetMultiplayerPeer.new()
		var result := enet.create_server(port, MAX_PLAYERS - 1)
		if result != OK:
			set_message("Could not host on port %d: %s" % [port, error_string(result)])
			return
		peer = enet
	transport = "Solo" if solo else "Local / LAN"
	_activate_host(peer)

func join_local(address: String, port: int = DEFAULT_PORT) -> void:
	if active or busy:
		return
	if address.strip_edges().is_empty():
		set_message("Enter a host address, such as 127.0.0.1.")
		return
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_client(address.strip_edges(), port)
	if result != OK:
		set_message("Could not connect: " + error_string(result))
		return
	transport = "Local / LAN"
	_activate_client(peer)

func initialize_steam() -> bool:
	if steam_ready:
		return true
	if steam == null or not ClassDB.class_exists("SteamMultiplayerPeer"):
		set_message("GodotSteam is unavailable. Restart Godot after installing the included extension.")
		return false
	# Reuse native auto-initialization; calling steamInitEx twice emits an error.
	var initial: Dictionary = steam.call("get_steam_init_result")
	if int(initial.get("status", -1)) == 0:
		steam_ready = true
		return true
	var app_id := int(ProjectSettings.get_setting("steam/initialization/app_data/app_id", 480))
	var result: Dictionary = steam.call("steamInitEx", app_id, false)
	if int(result.get("status", -1)) != 0:
		set_message("Steam could not start: %s. Open the Steam client and try again." % result.get("verbal", "unknown error"))
		return false
	steam_ready = true
	if steam.has_method("initRelayNetworkAccess"):
		steam.call("initRelayNetworkAccess")
	player_name = _clean_name(str(steam.call("getPersonaName")))
	return true

func host_steam() -> void:
	if active or busy or not initialize_steam():
		return
	busy = true
	_creating_lobby = true
	_deadline = Time.get_ticks_msec() * 0.001 + 20.0
	set_message("Creating a friends-only Steam lobby…")
	steam.call("createLobby", 1, MAX_PLAYERS) # k_ELobbyTypeFriendsOnly
	changed.emit()

func join_steam(id_text: String) -> void:
	if active or busy:
		return
	id_text = id_text.strip_edges()
	if not id_text.is_valid_int() or id_text.to_int() <= 0:
		set_message("Enter a valid Steam lobby ID, or accept a friend's invite.")
		return
	if not initialize_steam():
		return
	_joining_lobby = id_text.to_int()
	busy = true
	_deadline = Time.get_ticks_msec() * 0.001 + 20.0
	set_message("Joining Steam lobby…")
	steam.call("joinLobby", _joining_lobby)
	changed.emit()

func invite_friends() -> void:
	if not steam_ready or lobby_id <= 0 or transport != "Steam":
		set_message("Host or join a Steam party before inviting friends.")
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	invite_picker_requested.emit()

func get_invitable_friends() -> Array:
	var friends: Array = []
	if not steam_ready or lobby_id <= 0:
		return friends
	const IMMEDIATE_FRIENDS := 4
	for index in range(int(steam.call("getFriendCount", IMMEDIATE_FRIENDS))):
		var id := int(steam.call("getFriendByIndex", index, IMMEDIATE_FRIENDS))
		if id > 0:
			friends.append({"id": id, "name": str(steam.call("getFriendPersonaName", id))})
	friends.sort_custom(func(a, b): return str(a.name).nocasecmp_to(str(b.name)) < 0)
	return friends

func send_friend_invite(friend_id: int, display_name: String) -> bool:
	if not steam_ready or lobby_id <= 0 or transport != "Steam" or friend_id <= 0:
		set_message("The Steam party is no longer available.")
		return false
	var sent := bool(steam.call("inviteUserToLobby", lobby_id, friend_id))
	set_message("Invite sent to %s." % display_name if sent else "Steam could not send that invite. You can share the lobby ID instead.")
	return sent

func overlay_available() -> bool:
	return steam_ready and steam != null and bool(steam.call("isOverlayEnabled"))

func open_invite_overlay() -> void:
	if not steam_ready or lobby_id <= 0:
		set_message("Host or join a Steam party first.")
		return
	if not overlay_available():
		set_message("Steam overlay is unavailable. Invite from the friend list here, or copy the lobby ID.")
		return
	steam.call("activateGameOverlayInviteDialog", lobby_id)
	set_message("Opening Steam's invite dialog…")

func _overlay_toggled(active_overlay: bool, _user_initiated: bool, _app_id: int) -> void:
	overlay_active = active_overlay
	if active_overlay:
		_mouse_before_overlay = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif started and _mouse_before_overlay == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _lobby_created(result: int, id: int) -> void:
	if not _creating_lobby:
		if result == 1:
			steam.call("leaveLobby", id)
		return
	_creating_lobby = false
	if result != 1:
		leave("Steam could not create the lobby (result %d)." % result)
		return
	lobby_id = id
	steam.call("setLobbyData", id, "game", "defenders")
	steam.call("setLobbyData", id, "protocol", PROTOCOL)
	steam.call("setLobbyData", id, "name", player_name + "'s party")
	steam.call("setLobbyData", id, "host", str(steam.call("getSteamID")))
	steam.call("setLobbyData", id, "state", "lobby")
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var error: int = peer.call("create_host", 0)
	if error != OK:
		leave("Steam networking could not host: " + error_string(error))
		return
	transport = "Steam"
	_activate_host(peer)

func _lobby_joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	# Steam also emits this for the host's own createLobby request.
	if id == lobby_id or _creating_lobby:
		return
	if id != _joining_lobby:
		if response == 1 and steam_ready:
			steam.call("leaveLobby", id)
		return
	_joining_lobby = 0
	if response != 1:
		leave("Could not join that Steam lobby (result %d)." % response)
		return
	lobby_id = id
	if str(steam.call("getLobbyData", id, "protocol")) != PROTOCOL:
		leave("This lobby uses a different game version.")
		return
	var host_id := int(str(steam.call("getLobbyData", id, "host")))
	if host_id <= 0 or host_id != int(steam.call("getLobbyOwner", id)):
		leave("The original host has left this lobby.")
		return
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var error: int = peer.call("create_client", host_id, 0)
	if error != OK:
		leave("Steam networking could not connect: " + error_string(error))
		return
	transport = "Steam"
	_activate_client(peer)

func _activate_host(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	active = true
	busy = false
	_deadline = 0.0
	players = {1: {"name": _clean_name(player_name), "relic": _clean_relic(relic)}}
	set_message("Party created. Invite friends or begin the defense.")
	changed.emit()

func _activate_client(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	active = true
	busy = true
	_deadline = Time.get_ticks_msec() * 0.001 + 15.0
	set_message("Connecting to the host…")
	changed.emit()

func _connected() -> void:
	_register.rpc_id(1, _clean_name(player_name), PROTOCOL, _clean_relic(relic))

func _peer_connected(id: int) -> void:
	if is_host():
		_unregistered[id] = Time.get_ticks_msec() * 0.001 + 8.0

@rpc("any_peer", "call_remote", "reliable")
func _register(display_name: String, protocol: String, relic_id: String = "knight") -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if id <= 1 or players.has(id):
		return
	if protocol != PROTOCOL or players.size() >= MAX_PLAYERS or not _is_lobby_member(id):
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	_unregistered.erase(id)
	players[id] = {"name": _clean_name(display_name), "relic": _clean_relic(relic_id)}
	_broadcast_lobby()
	set_message("%s joined the party." % players[id].name)

func _is_lobby_member(id: int) -> bool:
	if transport != "Steam":
		return true
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	var steam_id: int = peer.call("get_steam_id_for_peer_id", id)
	for index in range(int(steam.call("getNumLobbyMembers", lobby_id))):
		if int(steam.call("getLobbyMemberByIndex", lobby_id, index)) == steam_id:
			return true
	return false

func _broadcast_lobby() -> void:
	if not is_solo():
		_sync_lobby.rpc(players, started)
	changed.emit()

@rpc("authority", "call_remote", "reliable")
func _sync_lobby(roster: Dictionary, running: bool) -> void:
	var was_started := started
	players = roster
	started = running
	busy = false
	_deadline = 0.0
	set_message("Connected to the courtyard." if running else "Party ready. Waiting for the host.")
	changed.emit()
	if running and not was_started:
		match_started.emit()

func start_match() -> void:
	if not is_host() or started:
		return
	started = true
	if lobby_id > 0:
		steam.call("setLobbyData", lobby_id, "state", "playing")
	_broadcast_lobby()
	match_started.emit()
	set_message("Build your defenses, then hold the relic against the approaching horde.")

func _peer_left(id: int) -> void:
	_unregistered.erase(id)
	if is_host() and players.has(id):
		var old_name := str(players[id].name)
		players.erase(id)
		_broadcast_lobby()
		set_message(old_name + " left the party.")

func _connection_failed() -> void:
	leave("Connection failed. Check the host and try again.")

func _server_left() -> void:
	leave("The host disconnected. The session has ended.")

func leave(reason: String = "You left the party.") -> void:
	active = false
	busy = false
	started = false
	overlay_active = false
	_creating_lobby = false
	_joining_lobby = 0
	_deadline = 0.0
	_unregistered.clear()
	if lobby_id > 0 and steam_ready:
		steam.call("leaveLobby", lobby_id)
	lobby_id = 0
	var old_peer := multiplayer.multiplayer_peer
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if old_peer != null:
		old_peer.close()
	players.clear()
	transport = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ended.emit()
	set_message(reason)
	changed.emit()

func _invite_accepted(id: int, _friend_id: int) -> void:
	if active or busy:
		leave("Joining the invited party…")
	join_steam(str(id))

func _check_launch_invite() -> void:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for i in range(args.size() - 1):
		if args[i] == "+connect_lobby":
			join_steam(args[i + 1])
			return
