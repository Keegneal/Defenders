class_name CardCatalog
extends RefCounted
## Awakening definitions: text, category and owning relic. Effects stay with their systems.
## Order matters: drafts draw from this order, so append new cards at the end.

const CARDS := {
	"edge": {"title": "Tempered Edge", "text": "+20% sword damage.", "category": "sword", "relic": ""},
	"cleave": {"title": "Sweeping Blows", "text": "Sword swings hit one additional enemy.", "category": "sword", "relic": ""},
	"echo": {"title": "Resonant Shockwave", "text": "+25% shockwave damage.", "category": "ability", "relic": ""},
	"focus": {"title": "Quickening", "text": "−15% base shockwave cooldown.", "category": "ability", "relic": ""},
	"bolts": {"title": "Heavy Bolts", "text": "+20% ballista damage.\nApplies to defenses you own.", "category": "defense", "relic": ""},
	"masonry": {"title": "Reinforced Frames", "text": "+25% defense maximum health.\nAdds the extra health to your existing defenses.", "category": "defense", "relic": ""},
	"deep_wounds": {"title": "Deep Wounds", "text": "+2 bleed damage per second.\nApplies to wounds you inflict.", "category": "bleed", "relic": "blood"},
	"crimson_bolts": {"title": "Crimson Bolts", "text": "+15 percentage points to your ballistas' damage bonus against bleeding enemies.", "category": "defense", "relic": "blood"},
	"blood_tide": {"title": "Bleeding Shockwave", "text": "Shockwave also inflicts bleed.\nFurther stacks add 1.5 seconds to its bleed duration.", "category": "ability", "relic": "blood"},
	# Blood Trial upgrades: each is taken once and changes how a Knight ability or a defense plays.
	# "side" counts toward the Blood Covenant combo: one knight-side plus one defense-side upgrade.
	"barbed_bolts": {"title": "Barbed Bolts", "text": "Your ballistas' bolts apply Bleed, so a ballista lane keeps producing Blood Essence.", "category": "ballista", "relic": "blood", "side": "defense"},
	"sanguine_barrier": {"title": "Sanguine Barrier", "text": "When a bleeding enemy dies within 6 m of your barricade, the barricade recovers 25 health.", "category": "barricade", "relic": "blood", "side": "defense"},
	"oathkeeper": {"title": "Oathkeeper", "text": "Blood Oath binds every defense within 6 m instead of only the nearest one.", "category": "blood oath", "relic": "blood", "side": "defense"},
	"red_harvest": {"title": "Red Harvest", "text": "Every enemy Crimson Sweep hits spreads Bleed to up to 2 more enemies within 3 m of it.", "category": "crimson sweep", "relic": "blood", "side": "knight"},
	"blood_echo": {"title": "Blood Echo", "text": "Bleeding enemies burst when they die, dealing 15 damage and Bleed to enemies within 2.5 m. Bursts can chain.", "category": "blood mark", "relic": "blood", "side": "knight"},
	"crimson_wake": {"title": "Crimson Wake", "text": "Sanguine Charge applies Bleed, and each already-bleeding enemy you charge through cuts its cooldown by 1.5 s.", "category": "sanguine charge", "relic": "blood", "side": "knight"},
	# Death relic. Full siege: stackable. Relic Trial: one pick each, same "side" rules.
	"lingering_dead": {"title": "Lingering Dead", "text": "Thralls you raise last 4 s longer.", "category": "thralls", "relic": "death"},
	"bone_bolts": {"title": "Bone Bolts", "text": "Your ballistas' bolts apply Doom, so ballista kills drop Souls.", "category": "ballista", "relic": "death", "side": "defense"},
	"gravewarden": {"title": "Gravewarden", "text": "Haunt lasts twice as long and haunts every defense within 6 m instead of only the nearest one.", "category": "haunt", "relic": "death", "side": "defense"},
	"legion": {"title": "Legion", "text": "Raise Dead raises up to 2 more corpses.", "category": "raise dead", "relic": "death", "side": "knight"},
	# Reaction Awakenings: offered only when a partner with the "requires" relic is in the party.
	# Their "reaction" side never counts toward a relic's own combo.
	"hemomancy": {"title": "Hemomancy", "text": "Exsanguinate: Blood Thralls you raise from a Blood ally's bleeding enemies last twice as long.", "category": "reaction", "relic": "death", "side": "reaction", "requires": "blood"},
	"gravecall": {"title": "Gravecall", "text": "Exsanguinate: bleeding enemies that die within 6 m of a Death ally also rise as Blood Thralls, not only near their defenses and Thralls.", "category": "reaction", "relic": "blood", "side": "reaction", "requires": "death"},
}
## Owning one knight-side and one defense-side Blood upgrade forms the Blood Covenant.
const COVENANT_TITLE := "Blood Covenant"
const COVENANT_TEXT := "Your defenses deal +75% (not +25%) to bleeding enemies, and bleeding enemies they kill drop an extra Essence mote."
const CATEGORY_ACCENTS := {"sword": "e5bd79", "ability": "bda4e4", "defense": "8bc5be", "bleed": "e5bd79"}
const SIDE_ACCENTS := {"knight": "ee8497", "defense": "e0a35a", "reaction": "c79bf2"}
const RELIC_ACCENTS := {"blood": "ee8497", "death": "8fe3b5"}

static func has(id: String) -> bool:
	return CARDS.has(id)

static func title(id: String) -> String:
	return str(CARDS[id].title)

static func text(id: String) -> String:
	return str(CARDS[id].text)

static func relic_cards(relic: String) -> Array:
	var ids: Array = []
	for id in CARDS:
		if CARDS[id].relic == relic and not CARDS[id].has("side"): ids.append(id)
	return ids

## Stackable Awakenings for the full siege draft (Blood Trial upgrades are excluded).
static func awakening_cards() -> Array:
	return CARDS.keys().filter(func(id): return not CARDS[id].has("side"))

## The relic's single-pick, build-changing upgrades (the Blood Trial pool).
static func upgrade_cards(relic: String) -> Array:
	var ids: Array = []
	for id in CARDS:
		if CARDS[id].relic == relic and CARDS[id].has("side"): ids.append(id)
	return ids

## The partner relic a reaction Awakening needs in the party ("" for every other card).
static func requires(id: String) -> String:
	return str(CARDS[id].get("requires", "")) if CARDS.has(id) else ""

static func side(id: String) -> String:
	return str(CARDS[id].get("side", "")) if CARDS.has(id) else ""

static func has_covenant(cards: Array) -> bool:
	var knight := false
	var defense := false
	for id in cards:
		knight = knight or side(str(id)) == "knight"
		defense = defense or side(str(id)) == "defense"
	return knight and defense

static func label(id: String) -> String:
	var card: Dictionary = CARDS[id]
	var category := str(card.category).to_upper()
	return category if card.relic.is_empty() else "%s · %s" % [str(card.relic).to_upper(), category]

static func accent(id: String) -> Color:
	var card: Dictionary = CARDS[id]
	if card.has("side"): return Color(SIDE_ACCENTS[card.side])
	return Color(RELIC_ACCENTS.get(card.relic, CATEGORY_ACCENTS[card.category]))
