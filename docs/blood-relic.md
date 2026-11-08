# Blood relic prototype

The existing Knight now starts attuned to Blood in solo and co-op. F5 → Play solo or host a party. The menu explains the starting effect, and the top-left HUD shows current bleed damage and the ballista bonus. This first slice uses the existing character and defenses; character/relic selection and permanent progression are later work.

## Starting effect

Sword hits inflict bleed on surviving enemies: **4 damage per second for 3 seconds**, ticking every half second. Repeated hits refresh one wound from that player and preserve its tick cadence; they do not add extra copies. Different players can each contribute their own wound, with their own upgrades.

Your ballistas deal **25% extra damage against any bleeding enemy**, including one wounded by a teammate. The condition is checked when a bolt hits. A normal 40-damage bolt deals 50 against a bleeding enemy. The existing range, firing arc, walls, and projectile collisions still apply. Ballistas exploit bleed but do not apply or refresh it themselves.

Bleeding enemies have a red ring and a BLEED label. Nearby target health also shows BLEED. Damage and status are simulated only by the host; clients receive authoritative health, status duration, and defense upgrade state.

## Awakenings

After waves 1–4, each player chooses one of three personal Awakenings. Every offer contains at least one Blood Awakening; the original six general upgrades remain in the pool.

| Awakening | Effect |
| --- | --- |
| Deep Wounds | +2 bleed damage per second per stack, for wounds you inflict. |
| Crimson Bolts | +15 percentage points per stack to your ballistas' bonus against bleeding enemies. First stack raises +25% to +40%. |
| Blood Tide | Shockwave also inflicts bleed. Additional stacks add 1.5 seconds each to shockwave-applied bleed duration. |

Awakenings apply for the current run. Upgrades to placed defenses carry forward and future placements inherit their owner's upgrades. Bleed damage does not interrupt enemy attacks or add sword hit-stop. There is no life steal or barricade healing in this initial version.

Wounds clear at wave end, loss, restart, and leaving the session. Deaths use normal enemy death/collision cleanup. Relic effects cannot keep damaging enemies while a draft or build phase is open.

## Editing and verification

Base bleed damage, duration, and bolt bonus live in `scripts/relics/blood_relic.gd`. Card descriptions live in `scripts/cards/card_catalog.gd`, and `scripts/run_progression.gd` builds the offers. These are initial tuning values for playtesting. The protocol is `defenders-blood-1`; all players need the same revision.

`tests/blood_relic.gd` checks real sword and shockwave application, tick timing, refresh/expiry, personal upgrades, collision-tested ballista hits, status snapshots, deaths, offers, and cleanup. `tests/run_network_tests.py --blood --impaired` checks client attacks, replicated bleed, actual enhanced bolt damage, personal drafting, and next-wave cleanup with latency and packet loss. Existing five-wave and native UI checks cover progression and presentation.
