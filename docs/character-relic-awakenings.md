# Character, Relic, Awakenings

Agreed design direction: 4 November 2026.

Defenders is a cooperative tower defense game with active character combat. Defenses are a central part of build identity and progression. The three build layers are **Character → Relic → Awakenings**.

Priority clarified on 6 November 2026: **permanent progression is the foundation, with roguelite layers added around it.** Players invest in characters, relics, defenses, and equipment across sessions. Awakenings add variation and temporary power during each run. Permanent growth should provide earned strength as well as new build options.

## Character

The player chooses a character before a run. The character establishes the combat style, core abilities, and basic defense toolkit. Knight is the current example; the final roster, equipment restrictions, and number of abilities remain to be designed.

## Relic

Each player chooses a personal relic to attune to before the run. It supplies the power family and strategy that reshape the character's defenses and abilities. A relic should change defense behavior and create useful connections between fighting and building, rather than only changing damage color.

The personal attuned relic is a separate design concept from the shared objective the team protects. Players can bring different relics to the same party.

Stormheart, Crimson Chalice, and The Mourning Bell are brainstorming examples, not a finalized collection. Their suggested themes are linked charges, sustain through defeated enemies, and souls or spectral constructs. Relics do not require a negative effect on every upgrade.

## Awakenings

Awakenings are the choices that develop a player's build during a run. The existing personal draft between waves provides the starting structure: each player chooses their own upgrade, and those choices last for the run.

Awakenings can strengthen or transform defenses and abilities, create interactions, and support multiple directions for the same Character + Relic combination. The system supports multiple Awakenings; it is not limited to one defining curse per run. Selection rules, stacking limits, and reward pools still need playtesting.

## Progression and next design work

The intended hybrid prioritizes lasting character/relic investment, defense development, and equipment goals. These establish the build a player brings into the next run; Awakenings develop that build for the current defense. Permanent unlocks, mastery, loot rules, and progression pacing are still open. Equipment should support the three agreed layers.

Develop one complete Character + Relic combination first: its defense strategy, combat contribution, and a small set of meaningful Awakenings. On 6 November 2026, Blood was chosen as the first implementation using the existing Knight.

The next implementation focus is a small permanent progression loop for Knight + Blood, rather than expanding the temporary Awakening pool. A proposed first milestone is saved character XP and levels, a few explicit ability/defense upgrade choices, and a readable post-run progress summary. The exact rewards and upgrade rules need to be defined before implementation. Broader loot and mastery systems can grow from that loop.

The current prototype starts every player as Knight + Blood: sword hits apply bleed, ballistas exploit bleeding targets, and three Blood Awakenings join the personal upgrade pool. See [blood-relic.md](blood-relic.md) for the first slice and [run-and-cards.md](run-and-cards.md) for the wave loop. Character/relic selection and permanent progression are future implementation work.

Relic synergy in co-op (shared marks and reactions), the Death relic prototype, loot (Sigils) and the first progression milestone are proposed in [relic-synergy-and-loot.md](relic-synergy-and-loot.md).
