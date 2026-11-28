# Death relic and the Blood + Death reaction

Prototype, 27 November 2026. This is the second relic and the first cross-relic reaction from [Relic synergy and loot](relic-synergy-and-loot.md). Its purpose is to answer one question in a playtest: **does a Blood + Death party feel better than either relic alone?**

## Play it

On the home screen, choose **KNIGHT** and **DEATH**, then **Play solo** or host. Each player picks their own relic. A party can mix Blood and Death, and the host sees each player's choice in the lobby roster. The mode formerly called Blood Trial is now **RELIC TRIAL**: same three waves and two lanes, with each player's upgrade pool coming from their own relic.

To test alone, open `scenes/test_scenes/combat_sandbox.tscn` and press F6. **Minus** switches your relic between Blood and Death mid-session. **5** fills the current meter, and **0** turns on all of that relic's upgrades.

## Kit

| Input | Ability | Effect |
| --- | --- | --- |
| — | **Reap** (passive) | Sword hits apply **Doom** for 4 s (pale green ring). Any enemy that dies carrying **any** mark, such as Doom or a Blood ally's Bleed, drops a green **Soul**. Walk near it to collect: +5 in the Relic Trial, +10 in the full siege, max 100. Every death also leaves a corpse for 10 s. |
| Right mouse | **Raise Dead** | Up to 2 of the freshest corpses within 8 m rise as **Thralls**. Costs no Souls; 8 s cooldown. Refused when no corpse is near. |
| E | **Haunt** | Spend **25 Souls** to haunt the nearest defense within 6 m for 12 s. An enemy that dies within 6 m of it rises as a Thrall, at most one every 1.5 s per defense. |
| Q | Shockwave | Unchanged Knight ability. |

Death has no Shift or R ability yet. Sanguine Charge stays with Blood.

In the Relic Trial, Souls also pay for defenses: barricade 15, ballista 30, starting at 60 and topped up to 30 each build phase. This works exactly as Essence does for Blood.

### Thralls

Thralls belong to the party, not to one relic (`scripts/relics/thralls.gd`). A Thrall hunts the nearest enemy within 14 m and strikes every 0.9 s. Enemies ignore Thralls, so they never take a defense slot or pull enemies off the lane. The party can have at most 10 at once.

| Kind | Damage | Lasts | Extra |
| --- | --- | --- | --- |
| Death Thrall (green) | 14 | 10 s | — |
| Blood Thrall (red) | 10 | 8 s | Each hit applies the Blood player's Bleed |

Thrall damage is recorded as the `thrall` source in wave stats and the sandbox readout.

## Exsanguinate (Blood + Death)

A **bleeding** enemy dies within **6 m of a Death player's defense or Thrall**. Instead of leaving a corpse, it rises as a **Blood Thrall**:

- It spreads Bleed credited to the Blood player whose wound it carried. Those wounds pay that player Essence when the enemies die.
- The Blood player keeps the Essence mote from the bleeding death.
- The Death player gets the usual Soul for a marked death **plus one extra Soul**.
- Red and green rings mark the moment. Wave stats count it under `reactions.exsanguinate`.

The rule lives in `scripts/relics/reactions.gd`. It runs before the relics hear about a death, so a corpse used by a reaction cannot be raised again.

Solo play is not affected. A solo Death player still collects Souls from their own Doom, and a solo Blood player never sees a reaction.

## Awakenings

| Upgrade | Relic | Side | Effect |
| --- | --- | --- | --- |
| Bone Bolts | Death | Defense | Your ballistas' bolts apply Doom, so ballista kills drop Souls. |
| Gravewarden | Death | Defense | Haunt lasts twice as long and haunts every defense within 6 m. |
| Legion | Death | Knight | Raise Dead raises up to 2 more corpses. |
| Hemomancy | Death | Reaction (needs Blood) | Blood Thralls you raise last twice as long. |
| Gravecall | Blood | Reaction (needs Death) | Exsanguinate also triggers within 6 m of a Death player. |
| Lingering Dead | Death | Full siege, stackable | Thralls you raise last 4 s longer. |

**Reaction** upgrades appear in a Relic Trial draft only when a partner with the required relic is in the party. They never count toward the Blood Covenant. In the full siege, each player is now offered only general Awakenings and their own relic's cards.

## Code map

| File | Role |
| --- | --- |
| `scripts/sentinel.gd` | Shared marks (`marks`, `apply_mark`, `has_any_mark`, `mark_peer`); a ring per mark; `died` signal |
| `scripts/relics/relic.gd` | Base hooks: `serves`, `peers`, `on_enemy_death`, plus the HUD contract (`accent`, `meter`, `ability_slots`) |
| `scripts/relics/death_relic.gd` | The Death kit: Souls, corpses, Raise Dead, Haunt |
| `scripts/relics/thralls.gd` | Party-wide Thralls: host simulation, snapshot, placeholder visuals |
| `scripts/relics/reactions.gd` | Cross-relic rules (Exsanguinate) and their effect |
| `scripts/arena.gd` | One instance per relic; `relic_for(peer)`; sends deaths to reactions and then to every relic |
| `scripts/session.gd` | `relic` in each lobby entry; `set_relic` while in a lobby; protocol `defenders-relics-1` |
| `scripts/ui/combat_hud.gd` | Draws any relic from its HUD contract (orb, slots, marks on the target) |

To add a relic: extend `Relic`, register it in `Arena.RELIC_SCRIPTS` and `Session.RELICS`, add its cards to `CardCatalog`, and add a home-screen entry in `loadout_select.gd`.

## Checks

- `tests/death_relic.gd`: 46 checks covering relic assignment, Doom, Souls, corpses, Raise Dead, Haunt, Thralls, Exsanguinate, Gravecall, replication mirrors, HUD contract, reaction-aware drafts and lifecycle.
- `python tests/run_network_tests.py --godot <executable> --relics [--impaired]`: a real Death host and Blood client. The client's Crimson Sweep bleeds an enemy, the host kills it beside the host's defense, and both peers see the Blood Thrall and the reaction.

## Placeholders and limits

- Thralls are glowing capsules that slide toward enemies. They don't pathfind and can pass through walls.
- Death has no ultimate or combo, and no new art or audio.
- The classic boxed HUD (toggle in game) shows no Death panel; the drawn HUD does.
- The tuning is untested. The playtest question is whether Exsanguinate happens often enough to notice, and whether it feels like the two players' combined doing.
