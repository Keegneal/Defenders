# Blood relic: Knight + Blood kit

Every Knight is attuned to Blood in solo and co-op (the home screen shows the choice; other relics are locked). F5 → Play solo or host a party. The core idea: **the Knight creates Blood by fighting, then spends it to reinforce the lane.**

This is the first slice of the kit design: the passive, Red Harvest and Blood Oath. Sanguine Charge, the Blood Tide ultimate and between-wave kit upgrades come later.

| Input | Ability | Effect |
| --- | --- | --- |
| — | **Blood Price** (passive) | Attacks inflict Bleed. A bleeding enemy that dies drops a **blood mote**; walk near it to collect +10 Blood (meter max 100). |
| Right mouse | **Red Harvest** | Wide sword sweep in front of the Knight. 35 damage, **×1.75 (61) to bleeding enemies**, then bleeds everything it hit. 6-second cooldown. Combat only. |
| E | **Blood Oath** | Spend **30 Blood** to bind the nearest defense within 6 m for 12 seconds. Combat only. |

Q is still the Knight's shockwave, and left mouse is still the sword combo.

## Blood Price (passive)

Sword hits inflict bleed on surviving enemies: **4 damage per second for 3 seconds**, ticking every half second. Repeated hits refresh one wound from that player and preserve its tick cadence; they do not stack copies. Different players each contribute their own wound.

When an enemy dies **while bleeding**, from any source, it drops a glowing red mote. Motes drift toward the nearest living Blood Knight within 4.5 m, are collected within 1.6 m, and vanish after 12 seconds. Enemies that die without bleeding drop nothing, so the loop rewards bleeding first, then finishing.

The **Blood meter** is personal. It carries between waves of a run and resets for a new run. Motes and active oaths end with each wave.

Your ballistas also keep the original Blood bonus: **+25% damage against bleeding enemies**.

## Red Harvest (right mouse)

A wide sweep (160° arc, 3.8 m reach) using the Knight's backhand swing and a red crescent effect. It deals 35 damage, or **61 to enemies that were already bleeding**, then opens a wound on everything it hit and staggers it. It is the Knight's reliable way to clear a group and turn wounds into motes.

## Blood Oath (E)

Spend 30 Blood to bind the nearest placed defense (any owner) within 6 m for 12 seconds. Bound defenses show a turning red ring and **BLOOD OATH** with the time remaining.

- **Barricade:** hits from **bleeding** attackers heal it by 15 instead of damaging it. Clean (non-bleeding) attackers still damage it normally.
- **Ballista:** its bolts inflict Bleed, counted as the oath-giver's wound, so that lane starts producing motes.

Recasting on a bound defense refreshes it. The HUD explains why Blood Oath can't be cast (not enough Blood, no defense nearby, or not in combat).

## HUD

The **BLOOD** panel above the shockwave panel shows the meter, the Red Harvest cooldown and the Blood Oath cost. The top-left relic line still shows bleed damage and the ballista bonus. Bleeding enemies have a red ring and a BLEED label.

## Awakenings (unchanged, deferred)

The existing between-wave Awakenings still work: Deep Wounds (+2 bleed per second), Crimson Bolts (+15 points ballista bonus), and Blood Tide (shockwave inflicts bleed). That card shares its name with the planned ultimate and will be renamed when kit upgrades replace these cards.

## Co-op and authority

The host owns wounds, motes, every Blood meter, cooldowns and oaths. Clients send Red Harvest and Blood Oath requests, which the host validates (round, cooldown, Blood, distance). Snapshots carry each player's Blood, their harvest cooldown, mote positions, the latest sweep for the effect, and each defense's oath time. The protocol is `defenders-blood-kit-1`; every player needs this revision.

## Editing and verification

All kit numbers are constants at the top of `scripts/relics/blood_relic.gd`, the same file as the logic. Defense oath state and visuals are in `scripts/placed_defense.gd`; the HUD panel is in `scenes/ui/hud.tscn` and `scripts/game_hud.gd`. These are first playtest values.

- `tests/blood_kit.gd`: mote drops and collection, meter cap and expiry, Red Harvest arc/bonus/cooldown/stale requests, Blood Oath cost/range/barricade healing/ballista bleed, snapshot replication, and wave/run lifecycle.
- `tests/run_network_tests.py --blood-kit [--impaired]`: a real client casts Red Harvest and Blood Oath, the host applies them, and the client collects a mote and sees its Blood replicated.
- `tests/blood_relic.gd` and `--blood --impaired` still cover bleed, the ballista bonus and Blood Awakenings.
