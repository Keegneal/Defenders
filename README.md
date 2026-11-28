# Defenders — co-op defense prototype

Open this project in **Godot 4.6.3** and press **F5**. The included GodotSteam 4.23.2 GDExtension supplies both the `Steam` singleton and `SteamMultiplayerPeer`; use a normal Godot editor and normal export templates. Restart the editor once if it was already open when the extension was installed.

The agreed build direction is **Character → Relic → Awakenings**, with defenses central to each build. **Permanent progression is the foundation; roguelite Awakenings add variation during runs.** See [the design decision](docs/character-relic-awakenings.md) for the roles of each layer and the details still to be designed. The personal card draft now offers the first Blood Awakenings.

**First relic kit: Knight + Blood, playable as the Blood Trial.** Sword hits bleed, and bleeding enemies that die drop Essence motes. **Right mouse** Crimson Sweep, **E** Blood Oath (empower a defense), **Shift** Sanguine Charge, and **R** the Blood Tide ultimate, which spends your Essence to empower you and nearby defenses. The home screen's default **Relic Trial** mode (formerly Blood Trial) is three waves on two lanes with a choice of three Blood upgrades after waves 1 and 2; one Knight plus one Defense upgrade forms the **Blood Covenant** combo. **Full Siege** keeps the five-wave run. See [Blood relic](docs/blood-relic.md) for numbers, upgrades, co-op rules and tuning.

The current local Windows demo is `builds/Defenders-Blood-Demo-2026-11-06.zip`. Extract the entire folder and run **Play Defenders.cmd** with Steam running. Everyone in a party needs this Blood demo revision. Build outputs are local artifacts excluded from Git.

**Second relic: Knight + Death, and the first co-op reaction.** Each player picks their own relic, so a party can mix Blood and Death. Death's sword hits Doom; marked enemies that die drop Souls. **Right mouse** Raise Dead turns corpses into Thralls, and **E** Haunt makes a defense raise the dead around it. When a Blood player's bleeding enemy dies near a Death player's defense or Thrall, it rises as a Blood Thrall that spreads Bleed (**Exsanguinate**). See [Death relic](docs/death-relic.md) and the [relic synergy design](docs/relic-synergy-and-loot.md).

## Blank terrain workspace

Terrain3D 1.0.2 is installed and enabled. Restart Godot once, open **scenes/maps/blank_terrain.tscn**, and select **Terrain** to sculpt/paint a flat 256 × 256 m starting area. Ground and Path materials are ready to paint. Press **F6** for the character walk/jump preview. F5 continues to run the existing co-op game. See **docs/blank-terrain.md** for the short editing guide.

## Current greybox

The active map is **Chapel's End / Three Lanes**, `scenes/maps/chapel_defense.tscn`: a compact mill lane, winding village street, and orchard approach each enter the shared relic courtyard separately. Two player connections link the lanes near the fighting positions. Ten editable building masses, low walls, a chapel, orchard, graveyard, and shallow escapable stream provide landmarks. A 60-second build phase allows barricade and ballista placement, followed by five waves of bean enemies, increasing from 30 to 50 solo with personal Awakenings between waves. Placement/reclaiming closes during combat. See **docs/bean-wave.md**. The previous village map is preserved. See **docs/chapel-defense-greybox.md**.

## Play

- **Play solo:** enter the same host-driven gameplay loop without Steam.
- **Host Steam party:** start Steam, create a friends-only four-player lobby, then use **Invite Steam friends** or **Copy lobby ID**. Invite opens an in-game friend picker and sends only after you choose a friend's Invite button; it works without Steam's overlay. The host chooses **Begin build phase**. Friends can join an already running courtyard.
- **Join:** paste the host's Steam lobby ID, or accept a Steam invite. Launch-time `+connect_lobby <ID>` is supported.
- **Local / LAN testing:** run two instances, host in the first, and join `127.0.0.1` in the second. For separate LAN machines, join the host's LAN address. The local transport uses UDP port 7777; it is a development/testing option.

Controls: **WASD** move (S backpedals, A/D strafe), **mouse** aim, **Space** jump, **click or hold left mouse** attack, **Q** cast a sword shockwave during combat, **Esc** release/capture the mouse. Jumping has a short input buffer and ledge grace period, prevents double jumps and automatic repeated jumps while holding Space, and uses the same host simulation and client prediction as movement. Tune **Jump Speed** on the Player scene. The character uses the retargeted Jumping Up animation, with corrected facing and head posture. The armed character faces the camera aim rather than turning around on S. Esc opens the menu without pausing the shared world. Get within sword range. Defend the blue core (900 health) through five waves along the mill, village, and orchard lanes, with a 60-second build phase before each wave and personal upgrade cards between waves. Enemies swarm the relic or nearby players and attack barricades across the front. Clear all five waves to win; core destruction ends the run. The host can choose **Restart defense**. Sentinels stay defeated; players return four seconds after falling while the round continues.

Attacks start locally before the host acknowledgement, use a 0.40-second cadence and a short active hit window, and support a buffered two-swing combo. The camera-directed swing has gentle assistance for a nearby target in front of the player. Damage stays host-authoritative, with hit flash, a hit marker, damage numbers, and a brief visual-only impact pause. The sentinel staggers when struck. Melee never pauses the network simulation.

Animation clips explicitly restore constant bone transforms, so attacks return to the correct idle/movement pose. The character's model, nameplate, and ring share a render position interpolated between fixed physics ticks, and the camera follows that position to keep strafing smooth at high refresh rates.

## Five-wave runs and personal cards

The active game now runs **five waves**, increasing from 30 to 50 beans solo. Co-op increases enemy numbers and health and shortens batch intervals, based on party size at each build phase; the final wave has 70 / 90 / 110 enemies for 2 / 3 / 4 players. Between waves each player picks **one of three random upgrade cards** for their own sword, shockwave or defenses. Cards stack for the run. Surviving defenses and remaining relic health carry forward; players recover for the next 60-second build phase once everyone has chosen. Clear wave five to win. Restart clears cards and defenses and restores the relic. See **docs/run-and-cards.md** for the card pool, pacing, co-op rules and editing controls.

## Place defenses

During the build phase, press **1** for a barricade or **2** for a ballista. Aim the green preview on nearby ground, use **R** to rotate it, and left click to place. Right click cancels and **X** reclaims your own aimed defense within reach. Placement is free in the full siege (the Blood Trial charges Essence), with a shared limit of 12. Enemies attack barricades that block their route. Ballistas fire physical bolts at enemies in range.

**Kill zones.** A barricade inside a ballista's firing arc becomes a kill zone: it sits on an ember strip and its nameplate says KILL ZONE. Enemies stopped at a barricade are *pinned*; ballistas aim at pinned enemies first and hit them for **+50%** damage, with an ember burst on impact. While placing, a barricade spot inside a ballista's arc lights up, and a ballista being placed lights the barricades it would cover; the build panel says so too. Ballistas recoil when they fire and keep a kill tally (✕ n). Barricades shudder and throw splinters when struck, and their palings lean and then break as they drop below two thirds and one third health. Tuning is at the top of `scripts/placed_defense.gd` (`KILL_ZONE_BONUS`, `KILL_ZONE_PRIORITY`). See [defense placement](docs/defense-placement.md) and [starter balance](docs/starter-balance.md).

Select **Arena → Wave test** in *scenes/main.tscn* to adjust build time, wave size, enemy health, and batch timing. See [bean waves](docs/bean-wave.md) and [batch arrivals](docs/bean-batches.md).

## Sword shockwave

Press **Q** while grounded during combat: a committed sword cast releases a forward crowd-control wave. It deals 30 damage per enemy, briefly staggers and pushes back, and has a 12-second cooldown shown in the HUD. See **docs/shockwave-ability.md**.

## Edit the greybox

Open **scenes/maps/chapel_defense.tscn** and select **Terrain** to sculpt and paint. Terrain data is saved under `terrain/chapel_defense/data`. Move houses under **Buildings**; their Size property updates geometry and collision. Enemy paths under **Routes** are separate from the painted road surfaces: update both when changing lanes. **Spawns/Player1–Player4** control co-op spawns; **Spawn** controls the standalone preview. The relic is **DefenseCore**. Save and press F5.

See **docs/chapel-defense-greybox.md** for editing and the focused traversal test. The earlier map guide is **docs/relic-hollow-greybox.md**.

## Edit the project scenes

The HUD now groups relic health at the top, wave/timer information at the top right, player health at the bottom left, build choices in the bottom center and shockwave readiness at the bottom right. Exact target health appears only during nearby combat. Esc opens the run menu with your full upgrade list. Personal upgrades are categorized as Sword, Ability or Defense on the card screen. Menus and drafts scale to fit smaller windows; the HUD hides behind them. Healthy defense labels and your own floating nameplate are hidden to reduce clutter.

Edit layout and bars in **scenes/ui/hud.tscn**, HUD values in **scripts/game_hud.gd**, menus in **scenes/ui/main_menu.tscn**, and cards in **scenes/ui/card_draft.tscn** / **scenes/ui/upgrade_card.tscn**. `tests/ui_cleanup.gd` runs with normal rendering and checks the UI flow, bar updates, build shortcut, selected/waiting cards, return to gameplay, and layouts at 1280×800 and 960×600. Pass `-- --capture-dir=<existing folder>` to save its screen captures.

The project keeps scenes for meaningful objects and screens: Main, Courtyard, Player, Sentinel, Main Menu, HUD, and the Character Preview workbench. `scenes/main.tscn` owns the Arena controller directly and instances the courtyard, creates the bean wave at runtime, and instances `ui/main_menu.tscn`. Session spawns `scenes/actors/player.tscn` for each defender. The player's camera is an ordinary child hierarchy inside Player. Lobby and invite controls are child nodes inside Main Menu; HUD remains its own scene. Session is a script autoload, and floating damage text uses a small Label3D script.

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
| `scripts/relics/` | Relic hooks, Blood and Death, party-wide Thralls, and cross-relic reactions |
| `scripts/player_stats.gd` | Knight base stats and effective stats from run Awakenings |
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

To test combat without playing a round, open `scenes/test_scenes/combat_sandbox.tscn` and press **F6** (Run Current Scene). It starts a solo Blood Trial straight into combat that never ends: no enemies until you ask, and the relic can't fall. Keys (number row):

| Key | Does |
| --- | --- |
| 3 | Pack of 5 skeletons that walks at you |
| 4 | Training dummy: 1000 health, stands still, never attacks |
| 5 | Fill Essence (or Souls) to 100 |
| 6 | Reset every cooldown |
| 7 | God mode on/off (on by default) |
| 8 | Clear all enemies |
| 9 | Free kill zone: a ballista beside you and a barricade across the path in its arc |
| 0 | All upgrades for your current relic on/off (Blood: forms the Covenant) |
| - | Switch relic, Blood ↔ Death |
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
python tests/run_network_tests.py --godot "C:/path/to/Godot.exe" --relics --impaired
& "C:/path/to/Godot.exe" --headless --max-fps 60 --path . --script res://tests/death_relic.gd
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

Chapel's End supports solo and up to four players over Steam or LAN. A Full Siege run has five waves (the Blood Trial has three), barricades and ballistas, the Knight's sword and Shockwave, the Blood relic, personal Awakenings, and a shared defense core. The host drives combat, late joins, and run restarts. Host departure ends the run.

Character and relic selection, persistent progression, currency, controller support, and production matchmaking are future work. Melee hits use an active window with range, facing, and line-of-sight checks. The regression suite covers local ENet sessions, including simulated network impairment. Testing remote Steam joining and invites requires two Steam accounts and machines.

The warrior and animations are from Quaternius' RPG Character Pack (CC0); the original license is included under `assets/characters`. GodotSteam retains its included MIT license. Dependency provenance is recorded in `docs/dependencies.md`.
