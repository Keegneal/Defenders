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
	"blood_tide": {"title": "Blood Tide", "text": "Shockwave also inflicts bleed.\nFurther stacks add 1.5 seconds to its bleed duration.", "category": "ability", "relic": "blood"},
}
const CATEGORY_ACCENTS := {"sword": "e5bd79", "ability": "bda4e4", "defense": "8bc5be", "bleed": "e5bd79"}
const RELIC_ACCENTS := {"blood": "ee8497"}

static func has(id: String) -> bool:
	return CARDS.has(id)

static func title(id: String) -> String:
	return str(CARDS[id].title)

static func text(id: String) -> String:
	return str(CARDS[id].text)

static func relic_cards(relic: String) -> Array:
	var ids: Array = []
	for id in CARDS:
		if CARDS[id].relic == relic: ids.append(id)
	return ids

static func label(id: String) -> String:
	var card: Dictionary = CARDS[id]
	var category := str(card.category).to_upper()
	return category if card.relic.is_empty() else "%s · %s" % [str(card.relic).to_upper(), category]

static func accent(id: String) -> Color:
	var card: Dictionary = CARDS[id]
	return Color(RELIC_ACCENTS.get(card.relic, CATEGORY_ACCENTS[card.category]))
