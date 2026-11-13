extends Control
var arena: Node
var _epoch := -1
var _pending := false
var _offer: Array = []
var _card_styles: Array[StyleBoxFlat] = []
@onready var column = $Center/Panel/Margin/Column

func _ready() -> void:
	var ancestor := get_parent()
	while ancestor:
		if ancestor.has_node("Arena"):
			arena = ancestor.get_node("Arena")
			break
		ancestor = ancestor.get_parent()
	visible = arena == null
	for i in range(3):
		column.get_node("Cards/Card%d/Column/Choose" % (i + 1)).pressed.connect(_choose.bind(i))
		var panel = column.get_node("Cards/Card%d" % (i + 1))
		var style := panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		panel.add_theme_stylebox_override("panel", style)
		_card_styles.append(style)
	column.get_node("Leave").pressed.connect(Session.leave)

func _process(_delta: float) -> void:
	var center := $Center
	var minimum: Vector2 = $Center/Panel.get_combined_minimum_size() + Vector2(40, 40)
	var screen_size := get_viewport_rect().size
	var factor := minf(1.0, minf(screen_size.x / minimum.x, screen_size.y / minimum.y))
	center.pivot_offset = center.size * 0.5
	center.scale = Vector2.ONE * factor
	if not arena: return
	visible = Session.started and arena.round_state == RoundState.DRAFTING
	if not visible:
		_pending = false
		return
	var progression = arena.progression
	var peer := multiplayer.get_unique_id()
	if _epoch != arena.round_serial:
		_epoch = arena.round_serial
		_pending = false
		if not Session.overlay_active and DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_offer = progression.offers.get(peer, [])
	var picked: bool = progression.chosen.has(peer)
	var trial: bool = arena.is_trial()
	var owned: Array = progression.picks.get(peer, [])
	if trial:
		column.get_node("Title").text = "Upgrade chosen" if picked else "Wave %d cleared  ·  choose a Blood upgrade" % progression.wave
		column.get_node("Subtitle").text = "NEXT: WAVE %d / %d  ·  Each upgrade changes an ability or defense for this run.\n◆ %s: own one KNIGHT and one DEFENSE upgrade. %s" % [progression.wave + 1, arena.wave_count, CardCatalog.COVENANT_TITLE.to_upper(), CardCatalog.COVENANT_TEXT]
	else:
		column.get_node("Title").text = "Awakening chosen" if picked else "Choose an Awakening"
		column.get_node("Subtitle").text = "%s RELIC  ·  WAVE %d CLEARED  ·  NEXT %d / %d  ·  Lasts this run" % [arena.relic_for(peer).display_name().to_upper(), progression.wave, progression.wave + 1, arena.wave_count]
	for i in range(3):
		var card = column.get_node("Cards/Card%d/Column" % (i + 1))
		var available := i < _offer.size()
		var id: String = str(_offer[i]) if available else ""
		var accent := CardCatalog.accent(id) if available else Color("e5bd79")
		card.get_node("Category").text = CardCatalog.label(id) if available else "UPGRADE"
		card.get_node("Category").modulate = accent
		_card_styles[i].border_color = accent
		card.get_parent().modulate = Color(1, 1, 1, 0.45) if picked and progression.chosen[peer] != id else Color.WHITE
		card.get_node("Title").text = CardCatalog.title(id) if available else "Receiving offer…"
		card.get_node("Description").text = CardCatalog.text(id) if available else "Waiting for the host."
		var stacks: int = progression.stacks(peer, id)
		var side := CardCatalog.side(id) if available else ""
		if not side.is_empty():
			var before := owned.filter(func(card): return card != id)
			var completes := not CardCatalog.has_covenant(before) and CardCatalog.has_covenant(before + [id])
			card.get_node("Stacks").text = "%s UPGRADE" % side.to_upper() + ("\n◆ COMPLETES THE COVENANT" if completes else "")
			card.get_node("Stacks").modulate = Color("ffb36b") if completes else Color.WHITE
		else:
			card.get_node("Stacks").text = ("OWNED ×%d" % stacks if picked and progression.chosen[peer] == id else "STACK %d → %d" % [stacks, stacks + 1]) if available else ""
			card.get_node("Stacks").modulate = Color.WHITE
		card.get_node("Choose").disabled = not available or picked or _pending
		card.get_node("Choose").text = "Chosen" if picked and progression.chosen[peer] == id else "Choose [%d]" % (i + 1)
	var ready := 0
	for id in arena.actors:
		if progression.chosen.has(id): ready += 1
	column.get_node("Status").text = "%d / %d ready  ·  " % [ready, arena.actors.size()] + ("Waiting for the party" if picked else ("Confirming choice…" if _pending else "Choose one card to continue"))
	var summary: String = progression.summary(peer)
	column.get_node("Owned").text = "Your run: " + (summary if not summary.is_empty() else "No upgrades yet")
	if trial and CardCatalog.has_covenant(owned): column.get_node("Owned").text += "  ·  ◆ BLOOD COVENANT ACTIVE"

func _choose(index: int) -> void:
	if not arena or arena.round_state != RoundState.DRAFTING or _pending or index >= _offer.size(): return
	if arena.progression.chosen.has(multiplayer.get_unique_id()): return
	_pending = true
	arena.progression.choose_local(str(_offer[index]))

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not arena or Session.overlay_active: return
	if event is InputEventKey and event.pressed and not event.echo:
		var index: int = event.physical_keycode - KEY_1
		if index >= 0 and index < 3:
			_choose(index)
			get_viewport().set_input_as_handled()
