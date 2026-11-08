# Five-wave prototype run

F5 → Play solo, or host a party and start together. Each wave begins with the existing 60-second build phase. Clear waves 1–4 to open a personal draft: each player chooses one of three random cards by clicking or pressing 1 / 2 / 3. The game waits for every connected player, then starts the next full build timer. Clear wave 5 to win. Losing the relic ends the run.

Surviving defenses, their damage, relic health and chosen upgrades persist between waves. Players recover and return to their spawns for each build phase. Building and reclaiming remain available during build phases, with the same shared 12-defense limit. Starting a new run clears placements and cards and restores the relic.

## Initial solo pacing

| Wave | Enemies | Enemy HP | Batch interval per lane |
| --- | --- | --- | --- |
| 1 | 30 | 120 | 5.6 s |
| 2 | 35 | 130 | 5.2 s |
| 3 | 40 | 140 | 4.8 s |
| 4 | 45 | 150 | 4.4 s |
| 5 | 50 | 160 | 4.0 s |

Four beans still deploy together per lane. Unspawned enemies for the current wave count toward remaining enemies; unused reserve bodies do not. The three lanes share each wave as evenly as possible. These are starting values for playtesting, not a finished difficulty curve.

## Party scaling

The host samples the party size when each build phase begins. Each additional player adds 40% of the solo wave's enemy count and 10% of its enemy health, and subtracts 8% of the solo batch interval. Enemy attack damage and the team's 12-defense limit are unchanged. Joining or leaving during a build/combat phase affects the following wave; current enemy health and numbers do not jump during combat. The HUD shows the party size used for that wave.

| Players | Wave 1 enemies / HP | Wave 5 enemies / HP |
| --- | --- | --- |
| 1 | 30 / 120 | 50 / 160 |
| 2 | 42 / 132 | 70 / 176 |
| 3 | 54 / 144 | 90 / 192 |
| 4 | 66 / 156 | 110 / 208 |

The default project reserves 110 stable enemy nodes on every peer so later waves can support a larger party without changing node identities. Only the current wave's enemies count as alive. Difficulty remains based on connected defenders, including temporarily defeated players.

## Personal cards

The player-facing name is now **Awakenings**. Knight + Blood adds three choices and guarantees at least one Blood Awakening in each offer; the original six upgrades below remain available. See [blood-relic.md](blood-relic.md) for the Blood effects and defense interaction.

Offers contain three different cards from this small pool. Cards may return in later drafts and their bonuses add together, based on the starting stat. There is no permanent progression between runs.

| Card | Effect per selection |
| --- | --- |
| Tempered Edge | +20% base sword damage |
| Sweeping Blows | Sword hits one additional enemy per swing |
| Resonant Shockwave | +25% base shockwave damage |
| Quickening | Subtract 15% of base shockwave cooldown, minimum 40% of base |
| Heavy Bolts | +20% base damage for the selecting player's ballistas |
| Reinforced Frames | +25% base maximum health for the selecting player's defenses; existing defenses gain the added capacity as health |

Defense cards affect both existing defenses and future placements owned by that player. They do not upgrade a friend's defenses. Unrepaired damage remains: a 500/600 barricade becomes 650/750 after Reinforced Frames. The HUD lists your chosen upgrades and repeat counts. The card screen has a Leave run button.

## Co-op behavior

The host rolls offers, validates choices, applies upgrades and advances the wave. Unoffered choices, duplicate choices and requests from an old wave are rejected. A player leaving the draft stops blocking advancement; a player joining during the draft receives an offer. Mid-run late joiners start with no past cards and participate in future drafts. Other players' owned defenses and upgrades are retained if they leave. Restart clears the entire run for everyone. Both peers need the current `defenders-run-party-1` revision.

## Editing and checks

Select Arena in `scenes/main.tscn`: Wave Count defaults to 5 (supports 1–8), Build Duration is 60 seconds, and Wave Size is the final solo wave's enemy count. The Co-op Scaling group exposes the enable toggle and the per-extra-player enemy, health and arrival adjustments. Set these before running. Focused single-wave fixtures disable party scaling. Tune the wave ramp and card pool in `scripts/run_progression.gd`; edit the draft and card appearance in `scenes/ui/card_draft.tscn` and `scenes/ui/upgrade_card.tscn`.

- `tests/run_progression.gd`: five-wave progression, distinct offers, invalid/duplicate/stale choices, upgrades affecting sword combat and owner defenses, preservation and restart.
- `tests/party_scaling.gd`: 1–4 player counts/health/cadence, actual lane distribution, roster changes frozen until next wave, authoritative snapshot stats, opt-out and restart.
- `python tests/run_network_tests.py --godot <executable> --run --impaired`: two real ENet peers with latency, jitter and loss; separate card choices, four drafts, existing defense identity/health, owner-specific stats, increasing waves, final victory and synchronized restart.
- Existing focused tests explicitly opt into one wave. Normal moving-swing and shockwave checks protect the combat path used by cards.

The exported Windows build is separate from F5. Re-export the project before testing this revision with a friend who does not have Godot.
