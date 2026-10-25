extends SceneTree
var session: Node
var elapsed := 0.0
var finished := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	session = root.get_node("Session")
	session.player_name = "Defenders Smoke Test"
	if not session.initialize_steam():
		print("STEAM_SMOKE_UNAVAILABLE: ", session.message)
		quit(2)
		return
	session.host_steam()

func _process(delta: float) -> bool:
	if not session or finished:
		return false
	elapsed += delta
	if session.active and session.lobby_id > 0:
		finished = true
		var peer: MultiplayerPeer = session.multiplayer.multiplayer_peer
		var steam: Object = session.steam
		var id: int = session.lobby_id
		var checks := {
			"steam_initialized": session.steam_ready,
			"steam_peer_created": peer.get_class() == "SteamMultiplayerPeer",
			"host_authority": session.is_host() and session.multiplayer.get_unique_id() == 1,
			"lobby_protocol": str(steam.call("getLobbyData", id, "protocol")) == session.PROTOCOL,
			"lobby_owner": int(steam.call("getLobbyOwner", id)) == int(steam.call("getSteamID")),
			"four_player_limit": int(steam.call("getLobbyMemberLimit", id)) == 4,
		}
		session.leave("Steam smoke test complete")
		checks.cleanup = not session.active and session.lobby_id == 0
		print("STEAM_SMOKE ", JSON.stringify(checks))
		var success := true
		for value in checks.values(): success = success and bool(value)
		quit(0 if success else 1)
	elif elapsed > 25.0:
		finished = true
		print("STEAM_SMOKE_FAILED: ", session.message)
		session.leave("Steam smoke test timed out")
		quit(1)
	return false
