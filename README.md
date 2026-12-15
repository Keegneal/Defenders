# Defenders — co-op defense prototype

Open this project in **Godot 4.6.3** and press **F5**. The included GodotSteam 4.23.2 GDExtension supplies both the `Steam` singleton and `SteamMultiplayerPeer`; use a normal Godot editor and normal export templates. Restart the editor once if it was already open when the extension was installed.

## Warrior playtest · 0.7.1

Choose a **Warrior** specialization, leave **Warrior Trial** selected and press **Play solo**. Every path has a sword combo and Shift charge. Your choice changes Q and how your defenses work. In co-op each player picks independently. Use the same build on every machine.

| Path | Combat skill (Q) | Defense effect |
| --- | --- | --- |
| Knight | **Shield Wall** places a 250 HP barrier ahead for up to 6 seconds. Cooldown 12 seconds. | Your ballistas pin targets for 1.2 seconds. |
| Warlord | **Focus Fire** marks an enemy within 24 m for 6 seconds. All ballistas covering it prioritize it. Cooldown 9 seconds. | Your bolts hit up to three enemies in a line. |
| Blood Knight | **Blood Pact** spends 15 HP to restore up to 150 HP to the nearest damaged barricade within 6 m. Requires more than 15 HP. Cooldown 8 seconds. | Your sword inflicts Bleed. Bleeding attackers heal your barricades for 15 HP per strike. |

The trial uses Mill and Orchard for three waves. Each player starts with 60 supplies and earns 30 at the start of each later build phase. Unspent supplies and surviving defenses carry over. Each 40-second build phase leads straight into combat. The host can press **G** to start early with the placement tool closed. There are no card drafts in this mode.

For a fair comparison, put one barricade in each lane and a ballista behind one of them. Repeat with each path. Watch where you choose to fight, when you use Q and which lane needs help first. Full Siege keeps the five-wave upgrade draft. These presets are a playtest for future character progression. The earlier Blood and Death design notes describe the previous prototype.

## Mixed waves

Warrior Trial and Full Siege both open with skeletons, then mix in fast Imps and heavy Puglins. The build HUD previews the composition. On the first solo Trial wave, 19 skeletons, 8 Imps and 3 Puglins split between Mill and Orchard. Starting on wave three, another Puglin replaces a skeleton in each full ten-rank pattern. The existing wave sizes, build budget and Supplies rules are unchanged.

| Enemy | First wave solo HP | Speed (m/s) | Barricade hit | Attack interval |
| --- | ---: | ---: | ---: | ---: |
| Skeleton | 120 | 2.00 | 10 | 1.50 s |
| Imp | 60 | 3.30 | 5 | 1.10 s |
| Puglin | 270 | 1.44 | 28 | 2.00 s |

The host sends the lineup to every peer. Use version 0.7.1 on all machines. Tune the pattern and multipliers in scripts/arena/bestiary.gd and the attack stats in scripts/sentinel.gd. The Bestiary rigs use shared animation tracks generated in scripts/arena/monster_motion.gd.

## Blank terrain workspace

Terrain3D 1.0.2 is installed and enabled. Restart Godot once, open **scenes/maps/blank_terrain.tscn**, and select **Terrain** to sculpt/paint a flat 256 × 256 m starting area. Ground and Path materials are ready to paint. Press **F6** for the character walk/jump preview. F5 continues to run the existing co-op game. See **docs/blank-terrain.md** for the short editing guide.

## Current greybox

The full map is **Chapel's End / Three Lanes**, `scenes/maps/chapel_defense.tscn`: a compact mill lane, winding village street, and orchard approach each enter the shared relic courtyard separately. Two player connections link the lanes near the fighting positions. Ten editable building masses, low walls, a chapel, orchard, graveyard, and shallow escapable stream provide landmarks. In Full Siege, a 60-second build phase allows barricade and ballista placement, followed by five mixed enemy waves, increasing from 30 to 50 solo with personal Awakenings between waves. Placement/reclaiming closes during combat. See **docs/bean-wave.md**. The previous village map is preserved. See **docs/chapel-defense-greybox.md**.

## Play

- **Play solo:** enter the same host-driven gameplay loop without Steam.
- **Host Steam party:** start Steam, create a friends-only four-player lobby, then use **Invite Steam friends** or **Copy lobby ID**. Invite opens an in-game friend picker and sends only after you choose a friend's Invite button; it works without Steam's overlay. The host chooses **Begin build phase**. Friends can join an already running courtyard.
- **Join:** paste the host's Steam lobby ID, or accept a Steam invite. Launch-time `+connect_lobby <ID>` is supported.
- **Local / LAN testing:** run two instances, host in the first, and join `127.0.0.1` in the second. For separate LAN machines, join the host's LAN address. The local transport uses UDP port 7777; it is a development/testing option.

**WASD** moves, **mouse** aims, **Space** jumps, **left mouse** attacks, **Shift** charges and **Q** uses your specialization skill during combat. **Esc** opens the menu while the match continues. Defend the blue relic through the last wave. If it falls, the run ends. Players respawn after four seconds during combat. The host can restart the defense.

Attacks start locally before the host acknowledgement, use a 0.40-second cadence and a short active hit window, and support a buffered two-swing combo. The camera-directed swing has gentle assistance for a nearby target in front of the player. Damage stays host-authoritative, with hit flash, a hit marker, damage numbers, and a brief visual-only impact pause. The sentinel staggers when struck. Melee never pauses the network simulation.

Animation clips explicitly restore constant bone transforms, so attacks return to the correct idle/movement pose. The character's model, nameplate, and ring share a render position interpolated between fixed physics ticks, and the camera follows that position to keep strafing smooth at high refresh rates.

## Five-wave runs and personal cards

Full Siege runs **five waves**, increasing from 30 to 50 enemies solo. Co-op increases enemy numbers and health and shortens batch intervals, based on party size at each build phase; the final wave has 70 / 90 / 110 enemies for 2 / 3 / 4 players. Between waves each player picks **one of three random upgrade cards** for their own sword or defenses. Cards stack for the run. Surviving defenses and remaining relic health carry forward; players recover for the next 60-second build phase once everyone has chosen. Clear wave five to win. Restart clears cards and defenses and restores the relic. See **docs/run-and-cards.md** for the card pool, pacing, co-op rules and editing controls.

## Place defenses

During the build phase, press **1** for a barricade or **2** for a ballista. Aim the green preview on nearby ground, use **R** to rotate it, and left click to place. Right click cancels and **X** reclaims your own aimed defense within reach. The trial costs 15 supplies per barricade and 30 per ballista. Reclaiming refunds the cost. Full Siege placement is free. Both modes share a team limit of 12 permanent defenses. Enemies attack barricades that block their route. Ballistas fire physical bolts at enemies in range.

**Kill zones.** A barricade inside a ballista's firing arc becomes a kill zone: it sits on an ember strip and its nameplate says KILL ZONE. Enemies stopped at a barricade are *pinned*; ballistas aim at pinned enemies first and hit them for **+50%** damage, with an ember burst on impact. While placing, a barricade spot inside a ballista's arc lights up, and a ballista being placed lights the barricades it would cover; the build panel says so too. Ballistas recoil when they fire and keep a kill tally (✕ n). Barricades shudder and throw splinters when struck, and their palings lean and then break as they drop below two thirds and one third health. Tuning is at the top of `scripts/placed_defense.gd` (`KILL_ZONE_BONUS`, `KILL_ZONE_PRIORITY`). See [defense placement](docs/defense-placement.md) and [starter balance](docs/starter-balance.md).

Select **Arena → Wave test** in *scenes/main.tscn* to adjust build time, wave size, enemy health, and batch timing. See [bean waves](docs/bean-wave.md) and [batch arrivals](docs/bean-batches.md).

## Edit the greybox

Open **scenes/maps/chapel_defense.tscn** and select **Terrain** to sculpt and paint. Terrain data is saved under `terrain/chapel_defense/data`. Move houses under **Buildings**; their Size property updates geometry and collision. Enemy paths under **Routes** are separate from the painted road surfaces: update both when changing lanes. **Spawns/Player1–Player4** control co-op spawns; **Spawn** controls the standalone preview. The relic is **DefenseCore**. Save and press F5.

See **docs/chapel-defense-greybox.md** for editing and the focused traversal test. The earlier map guide is **docs/relic-hollow-greybox.md**.

## Edit the project scenes

The combat HUD shows relic health, wave progress, player health, Q and Shift. Watch the target indicator before using Focus Fire or Blood Pact. Esc opens the run menu and lists your Siege upgrades.

Edit layout and bars in **scenes/ui/hud.tscn**, HUD values in **scripts/game_hud.gd**, menus in **scenes/ui/main_menu.tscn**, and cards in **scenes/ui/card_draft.tscn** / **scenes/ui/upgrade_card.tscn**. `tests/ui_cleanup.gd` runs with normal rendering and checks the UI flow, bar updates, build shortcut, selected/waiting cards, return to gameplay, and layouts at 1280×800 and 960×600. Pass `-- --capture-dir=<existing folder>` to save its screen captures.

The project keeps scenes for meaningful objects and screens: Main, Courtyard, Player, Sentinel, Main Menu, HUD, and the Character Preview workbench. `scenes/main.tscn` owns the Arena controller directly and instances the courtyard, creates the mixed wave at runtime, and instances `ui/main_menu.tscn`. Session spawns `scenes/actors/player.tscn` for each defender. The player's camera is an ordinary child hierarchy inside Player. Lobby and invite controls are child nodes inside Main Menu; HUD remains its own scene. Session is a script autoload, and floating damage text uses a small Label3D script.

Open **scenes/actors/player.tscn** to edit the character. Open **scenes/previews/character_preview.tscn** and press **F6** to select and play all 16 animations with pause, looping, and speed controls. The new One_Hand_Sword_Combo is selected initially; its Slash and Backhand excerpts are now used in gameplay. The original 13 pack clips are retained. See **docs/sword-animation.md** for the source and retargeting pipeline. Press **F5** for the full game. WASD actions are saved in Project Settings → Input Map. The complete file map and editing instructions are in **docs/scene-guide.md**.

## Steam test configuration

The project currently uses Valve's **Spacewar test App ID 480** through `steam/initialization/app_data/app_id` in Project Settings and the included `steam_appid.txt`. GodotSteam initializes at extension startup, before graphics initialization, and Session pumps Steam callbacks from the main menu onward. This is a development configuration, not Defenders' own Steam application identity. Use two Steam accounts on separate computers for the real online/invite test. No invites are sent automatically.

Your friend needs the exported Windows ZIP, not Godot or the project. Both players must extract the entire folder and open `Defenders.exe` with Steam running before sending/accepting a test invite. Because App ID 480 belongs to Spacewar, accepting an invite with Defenders closed does not install or reliably launch Defenders. Keep it running first, or paste the lobby ID into Join. Steam networking/invites do not distribute this unpublished build to your friend.

The lobby ID is displayed in a selectable read-only text field. **Copy lobby ID** verifies clipboard read-back and confirms success. If clipboard access is unavailable, the number is selected for manual Ctrl+C. Join trims surrounding whitespace from pasted IDs. The optional Steam overlay button is disabled when Steam reports its overlay unavailable; inviting through the in-game picker remains available.

When using a stand-alone test build, keep `steam_appid.txt` beside the executable. Before shipping, set your own application ID under Steam → Initialization → App Data in Project Settings, configure the application in Steamworks, and omit the test `steam_appid.txt` from the Steam depot. Follow Valve's Steamworks launch/initialization requirements for the shipping build.

## Build a Windows test version

Install the standard Godot 4.6.3 export templates. The **Windows Desktop** preset is included. Export to an empty directory, and distribute the entire resulting directory, including the `.pck`, GodotSteam libraries, and D3D12 runtime files. Add a copy of `steam_appid.txt` beside `Defenders.exe` for stand-alone development testing.

## Code structure

| File | Responsibility |
|---|---|
| `scripts/session.gd` | Steam initialization, lobby metadata, invitations, membership checks, local/solo transport, registration, four-player roster, disconnect cleanup |
| `scripts/arena.gd` | Round transitions, physics tick order, roster, respawns, RPCs and world snapshots |
| `scripts/arena/player_camera_controller.gd` | Local camera binding, aim, mouse capture and follow |
| `scripts/arena/melee_system.gd` | Sword cooldowns, buffering, combo prediction and host hit resolution |
| `scripts/arena/command_buffer.gd` | Sequenced input, remote validation, acknowledgements and prediction replay |
| `scripts/arena/enemy_wave.gd` | Stable enemy pool, simulation, enemy queries and snapshots |
| `scripts/run_progression.gd` | Wave scaling, personal draft offers and run resets |
| `scripts/cards/card_catalog.gd` | Awakening IDs, descriptions, categories and owning relic |
| `scripts/warrior_path.gd` | Path descriptions, supply balances and passive effects |
| `scripts/warrior_abilities.gd` | Host validation, targeting, cooldowns and temporary shields |
| `scripts/relics/` | Shared loadout hooks, Bleed and the legacy kits |
| `scripts/player_stats.gd` | Warrior base stats and effective stats from run Awakenings |
| `scripts/defense_builder.gd` | Placement preview and authoritative defense placement, reclaim and simulation |
| `scripts/combat.gd` | Shared swing cadence, animation rate, input buffer, hit windows and aim assistance |
| `scenes/maps/chapel_defense.tscn` | Active three-route map, editable terrain, buildings, lighting and spawns |
| `scripts/greybox_ribbon.gd` | Editable road/bank curves with matching mesh and collision |
| `scripts/greybox_house.gd` | Keeps house body, roof, and collision in sync when resized |
| `scripts/spike_trap.gd` | Editor-visible spike trap, host-only bursts, recharge, and shared presentation state |
| `scripts/graybox_block.gd` | Editor tool that keeps block size and collision synchronized |
| `scripts/warrior.gd` | Character movement, animation, names and health presentation |
| `scripts/sentinel.gd` | Host-driven lane following, core/player attacks, and replicated enemy presentation |
| `scripts/defense_core.gd` | Editable blue objective, health, damage flash, and reset |
| `scripts/interface.gd` | Host/join menu, lobby roster, HUD, connection errors |
| `docs/scene-guide.md` | Scene map, character/animation preview, UI and level editing |

The host is peer 1. A client submits bounded input commands and attack requests; it does not choose damage, health, spawn positions, or enemy state. The host processes at most one queued movement command per player per physics tick, clamps movement input, and validates attacks against cooldown, range, facing, and world obstruction. Clients predict their own movement, replay unacknowledged input after host snapshots, and interpolate other actors. Client swing requests travel inside sequenced movement commands, so replay and the host apply attack slowdown and lunges on the same input tick. Corrections translate both physics interpolation samples and apply one presentation offset; snapshots do not restart a predicted sword animation. World snapshots are compressed before transport to keep a four-player update below the MTU. Gameplay networking is identical for Steam and ENet. Solo runs the same host logic.

## Combat sandbox

To test combat without playing a round, open `scenes/test_scenes/combat_sandbox.tscn` and press **F6** (Run Current Scene). It starts a solo Warrior Trial straight into combat that never ends: no enemies until you ask, and the relic can't fall. Keys (number row):

| Key | Does |
| --- | --- |
| 3 | Spawn two skeletons, two Imps and one Puglin |
| 4 | Training dummy: 1000 health, stands still, never attacks |
| 5 | Restore health |
| 6 | Reset every cooldown |
| 7 | God mode on/off (on by default) |
| 8 | Clear all enemies |
| 9 | Free kill zone: a ballista beside you and a barricade across the path in its arc |
| 0 | Toggle Siege upgrades |
| - | Cycle Knight, Warlord and Blood Knight |
| Backspace | Hide the sandbox panel |

The panel also shows damage dealt over the last 5 seconds, split by source (knight, bleed, ballista, trap). From a terminal: `godot --path . res://scenes/test_scenes/combat_sandbox.tscn`.

## Regression tests

From a terminal, with Python and the path to your Godot executable:

```powershell
python tests/run_network_tests.py --godot "C:/path/to/Godot.exe"
python tests/run_network_tests.py --godot "C:/path/to/Godot.exe" --lifecycle
python tests/run_network_tests.py --godot "C:/path/to/Godot.exe" --defense
python tests/run_network_tests.py --godot "C:/path/to/Godot.exe" --jump
python tests/run_network_tests.py --godot "C:/path/to/Godot.exe" --swing --impaired
python tests/run_network_tests.py --godot "C:/path/to/Godot.exe" --ability --impaired
& "C:/path/to/Godot.exe" --headless --max-fps 60 --path . --script res://tests/warrior_paths.gd
& "C:/path/to/Godot.exe" --headless --max-fps 60 --path . --script res://tests/bestiary.gd
& "C:/path/to/Godot.exe" --headless --path . --script res://tests/prediction_combat.gd
& "C:/path/to/Godot.exe" --headless --max-fps 60 --path . --script res://tests/jump_behavior.gd
& "C:/path/to/Godot.exe" --headless --max-fps 60 --path . --script res://tests/defense_behavior.gd
& "C:/path/to/Godot.exe" --headless --max-fps 60 --path . --script res://tests/combat_behavior.gd
& "C:/path/to/Godot.exe" --path . --script res://tests/lobby_controls.gd
& "C:/path/to/Godot.exe" --headless --max-fps 60 --path . --script res://tests/scene_structure.gd
& "C:/path/to/Godot.exe" --headless --max-fps 144 --path . --script res://tests/presentation_behavior.gd
```

The first starts a real host and client and checks movement, immediate local attack presentation, replicated attacks/health/death, cooldown enforcement, client departure, and rehosting. The second starts a host plus four clients and checks late joining a running game, the four-player capacity, host departure, and reconnecting to a new session. The swing regression runs real ENet peers through a UDP link with 90 ms delay each way, ±25 ms jitter, and 2% packet loss. It checks moving/attacking clients for correction jumps, animation restarts, unintended vertical hops, and authoritative attack replication. The deterministic prediction regression checks pre-attack snapshots, repeated replay, and render continuity at a correction. The jump tests check Space binding, rise/landing, ceiling collision, air movement, ledge grace, pre-landing buffering, no double jumps, no held-input repeating, death/round restrictions, client prediction, and both players' replicated jumps. The defense tests check all three authored lanes, staggered deployment, core damage, round loss/clear, no enemy reforming, host-only restart, and late-join replication of individual enemies and core health. The combat test checks backpedaling, camera-directed attacks, hit timing, input buffering, single-hit damage, obstructions, and editable greybox sizing/spawns. The lobby test exercises the real UI button callbacks with a fake Steam backend: friend selection, invite feedback, overlay fallback, clipboard copying, and whitespace-pasted IDs. It never sends real invitations and restores the previous clipboard contents. Test processes are cleaned up automatically.

To check your actual Steam initialization and host lobby lifecycle:

```powershell
& "C:/path/to/Godot.exe" --headless --path . --script res://tests/steam_smoke.gd
```

This creates and leaves a temporary friends-only Steam lobby. It does not invite anyone. The test checks the Steam peer, host identity, protocol metadata, member limit, and cleanup. An online join/invite test needs a second machine/account and is separate from these local regression tests.

## Current scope

Chapel's End supports solo and up to four players over Steam or LAN. Warrior Trial offers three presets across two lanes. Full Siege runs five waves across three lanes. The host drives combat, late joins and restarts. Host departure ends the run.

Persistent characters, gear progression, skill trees, controller support and production matchmaking are future work. Melee hits use an active window with range, facing, and line-of-sight checks. The regression suite covers local ENet sessions, including simulated network impairment. Testing remote Steam joining and invites requires two Steam accounts and machines.

The warrior and animations are from Quaternius' RPG Character Pack (CC0); the original license is included under `assets/characters`. GodotSteam retains its included MIT license. Dependency provenance is recorded in `docs/dependencies.md`.
