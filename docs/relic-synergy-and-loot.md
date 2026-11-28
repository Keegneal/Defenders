# Relic synergy and loot

Proposal: 27 November 2026. This document builds on [Character, Relic, Awakenings](character-relic-awakenings.md). The numbers are starting points for playtests.

**Status, 27 November 2026:** prototype steps 1–4 are implemented: shared marks, a relic for each player, the Death relic and Exsanguinate. Step 5, the two-player playtest, is next. Loot and saved progression are not started. See [Death relic](death-relic.md) for what was built and how to play it.

## The problem

Blood works on its own, but it is a closed loop. Bleed, Essence and the Blood Covenant only read Blood's own state and one player's own cards. A second relic has nothing to connect to, so co-op relic synergy cannot happen with the current structure.

The code reflects this: `sentinel.gd` stores `bleed_remaining` directly on the enemy, and relic hooks only fire for the owning player.

## Goals

1. **Choose a hero and a relic, then build both up over time.** The class sets how you fight and what you build. The relic transforms both.
2. **Relics in co-op combine into something neither does alone.**
3. **The game stays a tower defense.** Synergies happen mainly at defenses, so where players build together is the co-op decision.
4. **Solo is never worse.** Every relic is complete by itself. Synergy is a bonus, not a requirement.
5. **Progress you earn** through relic mastery and loot that changes how you play, without inflating stats.

## Layers

| Layer | Owns | Lasts | Example |
|---|---|---|---|
| **Class** | Weapon, abilities, defense set | Permanent choice | Knight: sword combo, Shockwave, barricade, ballista |
| **Relic** | Resource, marks, how defenses and abilities are transformed | Permanent choice, levels up | Blood: Bleed, Essence, Oath, Tide |
| **Awakenings** | Variation in each run | One run | Red Harvest, Barbed Bolts |
| **Loot** | Behavior modifiers for defenses and the relic | Permanent, collected | "Bolts pierce one bleeding enemy" |
| **Mastery** | New options: Awakenings, defense variants, item slots | Permanent | Blood level 4 unlocks Blood Echo |

### Class × relic without building every combination

Three classes and four relics would mean twelve hand-built kits. To avoid that, relic effects are written against **generic hooks**: hits, kills, defense hits, ability casts and marks. They are never written against a specific class. The `Relic` base class already works this way.

Each class × relic pair can later get **one signature touch**, such as a Knight-only Blood ability. This is optional extra content. Every relic must work on every class without it.

## Shared marks

Every relic has two sides:

- **Produces:** a mark on enemies, a resource, or an object on the battlefield.
- **Exploits:** bonus effects against marks or states, including other relics' marks.

Marks live in one generic status system on enemies, not inside a relic. Any relic can read any mark.

| Relic | Produces | Exploits | Status |
|---|---|---|---|
| **Blood** | Bleed, Essence motes | Wounded and pinned enemies | Implemented (closed loop) |
| **Death** | Doom, Souls from marked deaths, raised Thralls | Enemies that die while carrying any mark | Prototype implemented |
| **Storm** | Charge, links between defenses | Grouped or stationary enemies | Idea |
| **Frost** | Chill, building to Frozen | Slowed and pinned enemies | Idea |

The general states (pinned, wounded, grouped) already exist in the game or are easy to read, such as `PlacedDefense.pinned()`. Every relic can therefore exploit barricade play from day one.

## Reactions

A reaction happens when one relic's mark meets another relic's effect. Rules:

1. **Both players benefit.** Each player involved gets credit (Essence, Souls, kill credit and stats), so pairing feels cooperative rather than one player feeding the other.
2. **Reactions mostly trigger at or through defenses.** This makes building next to each other the main co-op decision.
3. **Few reactions, and each one clear.** Start with one reaction per relic pair. Each needs one distinct, readable effect within the visual-effects budget.
4. **No reaction is needed to clear content.** Waves are tuned for solo strength plus co-op scaling. Reactions are the reward for coordinating.

### First reaction set (draft)

| Pair | Reaction | Trigger | Effect |
|---|---|---|---|
| Blood + Death | **Exsanguinate** | A bleeding enemy dies within 6 m of a Death player's defense or Thrall | Rises as a **Blood Thrall** for 8 s. It hunts nearby enemies and spreads the Blood player's Bleed with each hit. The Blood player keeps the Essence mote from the bleeding death; the Death player gets an extra Soul. |
| Blood + Storm | **Arc Vein** | A Storm chain hits a bleeding enemy | The chain jumps an extra time, only between bleeding enemies |
| Death + Frost | **Shatter** | A Frozen enemy dies | Bursts into soul shards that damage and Chill nearby enemies |
| Storm + Frost | **Brittle Current** | A charged enemy becomes Frozen | Takes extra damage from defenses until it thaws |

Only Blood + Death is planned for the first prototype.

### Reaction Awakenings

Some Awakenings enter the draft only when a partner has a matching relic. They intensify a reaction instead of adding raw power. For example:

- *Hemomancy* (Death, needs Blood in the party): Blood Thralls last twice as long.
- *Gravecall* (Blood, needs Death in the party): Exsanguinate also triggers near a Death player, not only near their defenses and Thralls.

Solo players never see these. Their pool is the normal relic pool.

## Death relic (prototype scope)

Death is the minimum needed to test the co-op claim on the Knight. Implemented as follows. Full numbers are in [death-relic.md](death-relic.md).

- **Passive, Reap:** sword hits apply **Doom**, Death's own mark. Any enemy that dies carrying any mark (Doom, or a Blood ally's Bleed) drops a Soul. Souls fill a meter that does the job Essence does for Blood. This gives Death a reason to fight alongside other relics even without a reaction.
- **Raise Dead (RMB):** costs no Souls, 8 s cooldown. Up to 2 of the freshest corpses near you rise as **Thralls** that hunt enemies. They don't take a defense slot, and enemies ignore them.
- **Haunt (E):** 25 Souls. Haunts the nearest defense for 12 s, the counterpart to Blood Oath. Enemies that die near it rise as Thralls.
- **Awakenings:** Bone Bolts (defense), Gravewarden (defense), Legion (Knight) and Hemomancy (reaction, needs Blood). Lingering Dead is the full-siege card.

Out of scope for the prototype, and still not built: an ultimate, a combo like the Covenant, new art. Thralls are glowing capsules.

## Loot

### Direction

Loot changes **behavior**. It does not bring large stat increases. This avoids the stat inflation, loot-beam clutter and grind that the [Dungeon Defenders review study](dungeon-defenders-lessons.html) flagged.

- **Items are Sigils.** Each Sigil slots into either a **defense type** (ballista, barricade, ...) or your **relic**.
- Each Sigil has **one mechanical effect** and, at most, a small stat roll, e.g. ±10%. The effect is the reason to want it.
- Some Sigils are tied to a relic ("Bleed lasts 2 s longer"). Others are neutral ("Barricades slow enemies queued behind them"). Some widen reactions ("Your Thralls count as bleeding").

### Drops

- Drops come at the **end of a wave or run**, as a reward screen or chest. Nothing drops on the lane during combat.
- **Each player gets their own drops.** There is no shared or contested loot.
- Better results (more waves cleared, higher difficulty) improve the odds of better Sigils. Mastery unlocks more Sigil slots.

### Slots (starting point)

| Slot | Count at start | Unlocked by |
|---|---|---|
| Relic | 1 | Relic mastery: up to 3 |
| Each defense type | 1 | Class level: up to 2 |

### Example Sigils

| Sigil | Slot | Effect |
|---|---|---|
| Barbed Fletching | Ballista | Bolts pierce one bleeding enemy |
| Grave Timber | Barricade | Enemies killed while pinned drop a Soul for any Death player |
| Clotting Sigil | Blood relic | Essence motes heal nearby defenses by 10 |
| Restless Dead | Death relic | Thralls explode on expiry, applying every mark they carried |

## Permanent progression (first milestone)

This extends the next step already planned in `character-relic-awakenings.md`:

1. **Class XP and levels:** earned per run. Levels open defense Sigil slots and, later, defense variants.
2. **Relic mastery:** earned with a relic equipped. It unlocks that relic's Awakenings, one at a time, and relic Sigil slots. Players start with a small pool and grow it.
3. **Sigil collection:** saved per player.
4. **Post-run summary:** XP gained, mastery progress, Sigils found, and reactions triggered.

Save data belongs to each player locally. The host checks what clients say they have equipped against the limits it allows, for example the slot counts, at the start of a run. This keeps co-op simple. It does not protect against cheating, which is acceptable for a friends-only game.

## Technical groundwork

What exists now, and what is still open:

1. **Generic mark system on enemies.** Done, in `sentinel.gd`. `marks` maps a mark id to the seconds left and the player who applied it. `bleed_remaining` is now a property over the `bleed` mark, so older code reads it unchanged. Only the seconds left are replicated, in the enemy snapshot as `m`. Stacks are not modelled yet.
2. **Party-wide relic events.** Partly done. Every enemy death reaches every relic through `Relic.on_enemy_death`, whoever caused it (`Arena._on_enemy_died`). Hit and mark-applied events are not broadcast yet. Add them when a reaction needs them.
3. **Reaction registry.** Done for one rule: `scripts/relics/reactions.gd` runs before the relics on each death, so it can claim a corpse first.
4. **Relic loadout for each player.** Done. Each lobby entry carries `relic`. Arena keeps one instance per relic, and `relic_for(peer)` returns the player's. The protocol is now `defenders-relics-1`.
5. **Data-driven defenses.** Not started.

## Prototype plan

| Step | Delivers | Proves | Status |
|---|---|---|---|
| 1 | Generic marks, with Bleed moved over unchanged | Existing Blood tests still pass | Done |
| 2 | Party-wide relic events + one relic per player | A party can contain different relics | Done |
| 3 | Death relic, prototype scope | Death is fun solo | Built; needs a playtest |
| 4 | Exsanguinate reaction | **Blood + Death together feel better than either alone** | Built; needs a playtest |
| 5 | Two-player playtest; wave stats record reactions | Answer step 4's question honestly | Next. Wave stats now record `reactions`, `thralls_raised` and each player's relic |
| 6 | Saved progression and Sigils | Only after step 5 succeeds | Not started |

If step 5 fails, revisit the reaction design before building any loot.

## Open questions

- Can a solo player ever equip two relics, perhaps as a late mastery unlock, to reach reactions? This risks making co-op less special.
- Should two players with the **same** relic have a reaction, or a light benefit for stacking the same marks?
- Thralls: do they count toward enemy-pool limits, take a defense slot, or have their own cap?
- Are Sigils unique by name, or can duplicates stack?
- Is difficulty selectable before a run, and does it affect loot quality?
- How does relic mastery interact with the Awakenings already in the pool? Are all of a relic's Awakenings unlocked at the start for new players, or do they open up over time?
