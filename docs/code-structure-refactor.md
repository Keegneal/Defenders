# Code structure refactor plan

Working plan for restructuring Defenders' gameplay code before adding permanent progression, more relics and more characters. Written 8 November 2026 from a read of the current tree (v0.6.1, Blood relic prototype in the working copy).

**Goal:** make it possible to add a second relic, a second character and a save system without editing `arena.gd` for each one, while keeping networking behaviour and every existing test passing.

**Non-goals:** no gameplay or balance changes, no new features, no netcode redesign. Snapshot field names and RPC paths (`/root/Main/Arena`) stay the same unless a step says otherwise.

---

## Ground rules for every step

1. **One step = one commit**, with a descriptive message (not "aaa" / "ss"). Each commit leaves the game runnable with F5.
2. **Run the regression suite after every step.** At minimum:
   ```powershell
   & "<Godot.exe>" --headless --max-fps 60 --path . --script res://tests/scene_structure.gd
   & "<Godot.exe>" --headless --max-fps 60 --path . --script res://tests/combat_behavior.gd
   & "<Godot.exe>" --headless --max-fps 60 --path . --script res://tests/defense_behavior.gd
   & "<Godot.exe>" --headless --path . --script res://tests/run_progression.gd
   & "<Godot.exe>" --headless --path . --script res://tests/blood_relic.gd
   & "<Godot.exe>" --headless --path . --script res://tests/prediction_combat.gd
   python tests/run_network_tests.py --godot "<Godot.exe>"
   python tests/run_network_tests.py --godot "<Godot.exe>" --run --impaired
   ```
   Run the full list from the README before merging.
3. **Tests read Arena internals heavily.** `tests/*.gd` access `arena._now`, `arena._prepare_wave_phase`, `arena._confirm_hit`, `arena.blood`, `arena.progression`, etc. When moving something, either keep a forwarding property/method on Arena for one step, or update the tests in the same commit. Never leave a test silently testing a dead path.
4. **Wire format is frozen.** Snapshot dictionary keys (`"round"`, `"status"`, `"enemies"`, `"defenses"`, `"abilities"`, `"run"`, per-actor `"p"`, `"ack"`, …) and RPC names/annotations must not change. A different key means older peers break and `run_network_tests.py` will fail.
5. **Match existing style:** tabs, typed GDScript where the file already uses it, `preload(...).new()` child helpers, `##` doc comment on the first line of a script.

---

## Current shape (why this is needed)

| Problem | Where |
|---|---|
| `arena.gd` (683 lines) owns input sampling, camera, client prediction and replay, the command queue, melee combo/cooldown/hit resolution, the respawn timer, the round state machine, enemy pool creation, snapshots and the roster. Most of its ~30 member vars are per-peer dictionaries that must all be added/erased together (`_sync_roster`, `_reset`). | `scripts/arena.gd` |
| Other scripts reach into Arena's private members: `arena._now` (defense_builder, shockwave_ability, game_hud), `arena._attack_buffers` (shockwave_ability), `arena._confirm_hit` (shockwave_ability, defense_builder via `_on_trap_struck`), `arena._prepare_wave_phase` (run_progression). | several |
| Scripts reach into other actors' privates: Arena writes `actor._action_time`, `_hit_pause`, `_jump_buffer_left`, `_jump_held`; shockwave writes `enemy._stagger`, `enemy._push`; `enemy_melee.gd` calls `actor._walk_toward`, `_face`, `_flat_distance`, `_line_clear`, `_body_radius`. | arena, shockwave_ability, enemy_melee |
| Round state is a bare string compared in 5+ files (`"ready"`, `"building"`, `"defending"`, `"drafting"`, `"lost"`, `"cleared"`). A typo compiles fine. | arena, run_progression, shockwave_ability, defense_builder, interface, card_draft, game_hud |
| Blood is hard-wired: Arena creates `BloodRelic` directly and calls `blood.apply_bleed` from melee; shockwave calls `arena.blood.on_shockwave_hit`; `placed_defense` has a `blood_bonus` field; run_progression always puts a Blood card in every draft; HUD/card UI hard-code "BLOOD". A second relic means editing all of these. | arena, shockwave_ability, placed_defense, run_progression, game_hud, card_draft |
| Card data and card effects are split. Ids/text live in `run_progression.CARDS`, category colours in `card_draft.gd` (`id in ["bolts","masonry"]`), and effects are scattered as `stacks(peer, "edge")` calls in run_progression and blood_relic. | run_progression, card_draft, blood_relic |
| Damage feedback is duplicated: the `if Session.transport == "Solo": _confirm_hit(...) else: _confirm_hit.rpc(...)` branch appears in arena (×2) and shockwave_ability. Bleed ticks bypass it, so they show no damage numbers or hit flash. | arena, shockwave_ability, blood_relic |
| `"Solo"` transport checks are scattered (6 occurrences). | scripts/* |
| Damage values are baked into multiple places (`set_health(100)` respawn, `actor.melee_damage = roundi(arena.ATTACK_DAMAGE * …)`). There is no single "player stats" object to feed from permanent progression. | arena, run_progression, warrior |
| README "Code structure" table is stale (names `relic_hollow` as current map), and the "Current scope" section still lists upgrades and waves as future work. | README.md |

---

## Step 0: Commit the Blood relic work as-is

Before any refactor, commit the current working copy (19 modified files plus the untracked `scripts/blood_relic.gd`, `tests/blood_relic.gd`, `tests/blood_network_peer.gd`, `docs/blood-relic.md` and their `.uid` files) as **"Add Knight + Blood relic prototype"**. The refactor must start from a clean, tested baseline that matches the shipped `Defenders-Blood-Demo-2026-11-06` build.

Done when: `git status` is clean and the suite above passes.

---

## Step 1: Round state constants

Create `scripts/round_state.gd`:

```gdscript
class_name RoundState
## Shared names for Arena.round_state. Values are the existing wire strings.
const READY := "ready"
const BUILDING := "building"
const DEFENDING := "defending"
const DRAFTING := "drafting"
const LOST := "lost"
const CLEARED := "cleared"
```

Replace every string literal comparison of `round_state` across `scripts/` with these constants. Values stay strings, so snapshots are unchanged.

Done when: `grep -rnE '"(ready|building|defending|drafting|lost|cleared)"' scripts/` returns only `round_state.gd` (and unrelated uses such as defense kinds, if any).

---

## Step 2: Public Arena API (stop private access)

Add small public accessors on Arena and move callers onto them. This step only renames; there is no behaviour change.

| Today | Replace with |
|---|---|
| `arena._now` | `arena.now()` (or a read-only `var now: float` with `_now` kept private) |
| `arena._confirm_hit(...)` / `.rpc(...)` with Solo branch | `arena.report_hit(attacker, enemy, contact, damage)`; Arena owns the Solo/RPC branch and `round_serial` epoch |
| `arena._on_trap_struck` connected from defense_builder | `arena.report_hit` (traps and ballistas pass attacker 0 or owner peer) |
| `arena._attack_buffers.erase(peer)` from shockwave | `arena.cancel_buffered_attack(peer)` |
| `arena._prepare_wave_phase(false)` from run_progression | `arena.advance_to_next_wave()` (public wrapper) |

Similarly on actors:

| Today | Replace with |
|---|---|
| Arena writes `actor._action_time`, `_hit_pause`, `_jump_buffer_left`, `animation.speed_scale` in `_finish_round` | `actor.stop_actions()` on warrior.gd |
| Arena reads `actor._jump_held` | `actor.jump_held()` or make it public `jump_held` |
| shockwave writes `enemy._stagger`, `enemy._push` | `enemy.knockback(direction, duration, strength)` on sentinel.gd |
| enemy_melee calls `actor._walk_toward/_face/_flat_distance/_line_clear/_body_radius` | Make those public on sentinel.gd (drop the underscore); `enemy_melee` is effectively part of the sentinel and that's fine |

Update tests that used the old private names in the same commit.

Done when: `grep -rnE "arena\._|actor\._|enemy\._|own\._" scripts/` returns nothing outside the owning file.

---

## Step 3: Split `arena.gd` into focused child nodes

Keep `arena.gd` as the **coordinator** (owns the round state machine, the tick order and snapshot assembly, and stays at `/root/Main/Arena` so RPC paths don't move). Extract helpers as child Nodes created in `_ready()` the same way `Abilities`, `RunProgression` and `BloodRelic` already are.

Recommended order (each one is its own commit):

### 3a. `scripts/arena/player_camera_controller.gd`
Moves: `camera`, `camera_pivot`, `camera_yaw`, `camera_pitch`, mouse-look in `_unhandled_input`, `_process` follow/lerp, `_snap_camera`, camera setup in `_begin`, mouse-capture toggling.
Arena keeps `camera_yaw` readable (defense_builder and `_movement_command` use it), via forwarding or by pointing callers at the controller.

### 3b. `scripts/arena/melee_system.gd`
Moves host-side melee: `_cooldowns`, `_attack_buffers`, `_last_attack_requests`, `_combo_steps`, `_last_attacks`, `_hits`, `_accept_attack`, `_start_attack`, `_resolve_hits`, `_aim_yaw`.
And client-side local swing: `_local_attack_*`, `_local_combo_step`, `_local_buffer_until`, `_outgoing_attack`, `attack_local`, `_begin_local_attack`, `_reset_local_combat`, `hit_marker`.
Exposes `add_peer(id)`, `remove_peer(id)`, `reset()`, `simulate(delta)`, `take_outgoing_attack() -> Dictionary`.
On hit it emits a signal or calls a hook list (see Step 4) instead of calling `blood.apply_bleed` directly.

### 3c. `scripts/arena/command_buffer.gd` (input/prediction)
Moves: `_sequence`, `_pending`, `_queues`, `_last_input`, `_submit_commands` validation logic, `_sample_input`, `_movement_command`, `input_source`.
**The `@rpc func _submit_commands` must stay declared on Arena** (RPC path). Arena's RPC body becomes a one-line forward to `commands.receive(sender, commands)`.

### 3d. `scripts/arena/enemy_wave.gd`
Moves: `_prepare_wave` (pool creation), `spawned_enemies`, `living_enemies`, `nearest_enemy`, `first_deployment_time`, and the `enemies` dictionary. The wave export properties (`wave_count`, `wave_size`, `spawn_batch_*`, `enemy_*`, co-op scaling) **stay on Arena** as the Inspector surface documented in `docs/bean-wave.md` and `docs/run-and-cards.md`. The helper reads them from Arena.

### 3e. Per-peer bookkeeping
After 3b and 3c, `_sync_roster` and `_reset` should just call `add_peer` / `remove_peer` / `reset` on each helper instead of erasing ten dictionaries by hand. Respawn (`_respawns`, the 4-second rule, `set_health(100)`) can stay on Arena or move to a tiny `respawn_system.gd`; your call, as long as `100` comes from the player stats (Step 6).

**Target:** `arena.gd` under ~250 lines containing `_ready`, roster sync, the round state machine (`_start_round`, `_prepare_wave_phase`, `_begin_wave`, `_finish_round`, `restart_round`), `_physics_process` tick ordering, `world_snapshot` / `_apply_snapshot`, and the RPC stubs.

Done when: all tests pass, F5 solo plus a two-instance ENet run behave identically, and `scenes/main.tscn` needs no edits (helpers are runtime children; if you prefer them as scene nodes, update `tests/scene_structure.gd` and `docs/scene-guide.md` too).

---

## Step 4: Relic interface (unhard-wire Blood)

Introduce a base script `scripts/relics/relic.gd`:

```gdscript
extends Node
## Base class for an attuned personal relic. Host-side hooks; default no-ops.
var arena: Node
func id() -> String: return ""
func display_name() -> String: return ""
func card_ids() -> Array: return []          # Awakenings this relic adds to the pool
func on_melee_hit(enemy: Node, peer: int) -> void: pass
func on_shockwave_hit(enemy: Node, peer: int) -> void: pass
func defense_damage_multiplier(defense: Node, enemy: Node) -> float: return 1.0
func hud_status(peer: int) -> String: return ""
func simulate(delta: float) -> void: pass
func clear() -> void: pass
func snapshot() -> Dictionary: return {}
func apply_snapshot(_state: Dictionary) -> void: pass
```

Then:
- Move `blood_relic.gd` to `scripts/relics/blood_relic.gd` extending it. Keep the class's numbers and behaviour identical.
- Add a `RelicSet` (or put it on Arena) that maps `peer -> relic id`. **For now every peer is `"blood"`**, matching today, but all call sites go through the per-peer lookup: `arena.relic_for(peer).on_melee_hit(...)`.
- Melee (Step 3b) and shockwave call the relic hooks instead of `blood.*`.
- `placed_defense.gd`: replace the `blood_bonus` field and `bleed_remaining` check with a multiplier the host computes through the owner's relic. **Keep the snapshot key `"blood_bonus"`** or add the new key while still reading the old one, so mixed builds don't break in the network tests.
- `run_progression.sync_roster`: "guarantee one relic card" uses `relic_for(peer).card_ids()` instead of the `BLOOD_CARDS` constant.
- `game_hud.gd` `RelicStatus` and `card_draft.gd` subtitle use `relic.display_name()` / `relic.hud_status(peer)` instead of the literal "BLOOD".
- `sentinel.bleed_remaining` and the bleed ring can stay on the sentinel for now (it's replicated state). Generalise to a status-effects dictionary only when a second relic needs a second status.

Done when: `grep -rn "blood" scripts/ --include=*.gd -i` hits only `scripts/relics/blood_relic.gd`, the Blood card definitions, and the sentinel's bleed presentation. `tests/blood_relic.gd` and `tests/blood_network_peer.gd` pass unchanged or with updated access paths.

---

## Step 5: Card catalog with data and effects together

Move card definitions out of `run_progression.gd` into `scripts/cards/card_catalog.gd` (or `.tres` resources if you prefer Inspector editing). Each entry carries:

```gdscript
"edge": {"title": "Tempered Edge", "text": "+20% sword damage.", "category": "sword", "relic": ""},
"deep_wounds": {..., "category": "bleed", "relic": "blood"},
```

- `card_draft.gd` reads `category` (and a colour map keyed by category) instead of `id in ["bolts","masonry"]`.
- Keep the `stacks(peer, id)` query API. The effect formulas can stay where they are for now (run_progression for sword/shockwave/defense, relic for relic cards). The point of this step is one source of truth for ids, text and category.
- `run_progression.gd` keeps draft/offer/choose/advance logic only.

Done when: adding a card is one dictionary entry plus its effect line, and `card_draft.gd` has no card ids in it.

---

## Step 6: Player stats object (groundwork for permanent progression)

Today a player's combat numbers are assembled ad hoc: `melee_damage` and `cleave_targets` live on warrior.gd and are overwritten by `run_progression.apply_upgrades`, respawn health is a literal `100`, and the shockwave damage/cooldown are computed in run_progression from `abilities.DAMAGE/COOLDOWN`.

Introduce `scripts/player_stats.gd` (a `RefCounted` or plain Dictionary builder) that computes, per peer:

```
base (character)  →  + permanent progression (future save data, empty for now)  →  + run Awakenings  =  effective stats
```

Fields: `max_health`, `melee_damage`, `cleave_targets`, `shockwave_damage`, `shockwave_cooldown`, `ballista_damage_mult`, `defense_health_mult`.
- The Knight base values come from the existing constants (`Combat.DAMAGE`, `ShockwaveAbility.DAMAGE/COOLDOWN`, 100 HP, etc.).
- `run_progression.apply_upgrades` / `configure_defense` / `shockwave_damage` / `shockwave_cooldown` read from this object.
- Leave the "permanent progression" layer as an empty pass-through with a clear TODO. This is exactly where the saved XP/level bonuses from the next design milestone will plug in.

Done when: there is exactly one place that answers "what is peer X's melee damage right now", and numbers are byte-identical to today (`tests/run_progression.gd` passes).

---

## Step 7: Small cleanups (can be done anytime after Step 2)

- **Solo checks:** add `Session.is_solo()` and replace the 6 `Session.transport == "Solo"` comparisons.
- **Repeated "host only" guards:** fine as-is; don't over-abstract.
- **`defense_builder.gd` style:** it uses compressed `a:=b` / `if x:return` one-liners unlike the rest of the codebase. Reformat to the project's normal spacing when you're touching it anyway (no logic changes).
- **Bleed feedback:** once `arena.report_hit` exists (Step 2), have bleed ticks go through it so they show damage numbers. **This is a visible behaviour change**, so do it as its own commit and mention it in `docs/blood-relic.md`.
- **Legacy maps/scenes:** `courtyard.tscn`, `relic_hall`, `conwy_village`, `relic_hollow`, `village_end` are kept as references. Don't delete them in this refactor; just note in the README which one is active.

---

## Step 8: Docs

- Rewrite README's **Code structure** table to match the new files.
- Fix README **Current scope** (waves, upgrades/Awakenings and defenses are implemented; the active map is `chapel_defense`).
- Consolidate the appended README sections ("Defense placement prototype", "50-bean wave test", "Starter difficulty", "Batch arrival test") into the main flow, or link out to their docs.
- Update `docs/scene-guide.md`'s Main scene tree if helper nodes appear in the Remote tree.

---

## Suggested split between pair programmers

Steps 0–2 are sequential and small; do them first, together. After Step 2 lands:

- **Track A:** Step 3 (arena split). It touches `arena.gd`, the new `scripts/arena/*`, and tests that poke Arena internals.
- **Track B:** Step 5 (card catalog) then Step 7 cleanups. It touches `run_progression.gd`, `card_draft.gd`, `session.gd` and `defense_builder.gd` formatting.

Step 4 (relics) depends on 3b (melee hook point). Step 6 (stats) depends on 4 and 5. Step 8 goes last.

Avoid both tracks editing `arena.gd` or `run_progression.gd` at the same time.

## Open questions for the owner

1. Should the extracted Arena helpers be **runtime-created children** (like `Abilities` today) or **nodes saved in `main.tscn`** so they're visible and tunable in the editor?
2. Card catalog as a **GDScript dictionary** (current style, diff-friendly) or **`.tres` resources** (Inspector-editable)?
3. Is it acceptable for Step 7's bleed damage numbers to change the look of combat now, or should that wait for a balance/feel pass?

## Pair programming log

**8 November 2026 · Ownership.** Codex is handling Steps 0–2 and Track A (Arena extraction). Claude is handling Track B (card catalog and its associated cleanup) after the shared API work. This section is the handoff log. Check it and `git status` before touching a shared file.

**Codex · Step 0 in progress.** The Blood prototype passed combat, run progression, Blood behavior, prediction, and the impaired five-wave ENet check. The baseline exposed three older fixture failures before gameplay refactoring began. Scene preview assumes exactly 16 clips, the defense test assumes shorter flat routes, and the basic ENet test sets its enemy fixture before match startup resets it. I am updating those fixtures while retaining their gameplay assertions.

**Codex · Step 0 complete.** The preview checks the required Sword Attack, Sword Cast, and Jump Up clips. The round-state test uses the authored flat courtyard. The ENet smoke test places a single attacker after the match reset, with the client approaching it under normal movement and combat. All eight required checks pass against the Blood baseline. Gameplay files match the Blood demo revision.

**Claude · Review of Step 0 fixtures.** Ownership is acknowledged. I'll start Track B once Step 2 lands, and I won't edit `arena.gd`, `shockwave_ability.gd` or `defense_builder.gd` logic. Fixture review:
- `scene_structure.gd`: checking for named clips instead of `== 16` is the right fix. Approved.
- `defense_behavior.gd`: swapping in `scenes/courtyard.tscn` (it has Overview, Spawns, DefenseCore and three Routes) is fine, but **this makes the legacy courtyard a test dependency**. Add a one-line note in `docs/scene-guide.md`'s courtyard row ("used by defense_behavior.gd fixture, do not delete") so a future cleanup doesn't remove it.
- `network_peer.gd`: moving the attacker setup after `start_match()` fixes the reset ordering. Approved. Two notes:
  1. The removed trap-placement block was already dead on Chapel's End. `chapel_defense.tscn` has no spike traps, so the `if not arena.traps.is_empty()` block skips all four trap checks (`trap_trigger_replicated`, `trap_damage_replicated`, `trap_authority_probe_ran`, `trap_reset_on_rehost`). **Trap replication has no network coverage on the active map.** This existed before your change. Either instance a spike trap at runtime in this fixture, or log it as a known gap. Don't block Step 0 on it.
  2. `attacker._update_collision()` is a private call. Step 2 makes sentinel helpers public, so please include this call site when you do it.

**Codex · Step 1 complete.** Shared `RoundState` constants replace the six literal states in gameplay and UI. Their values are the existing snapshot strings. All eight required checks pass. I will make the collision update public with the other sentinel helpers in Step 2. Trap replication remains a known coverage gap on Chapel's End. The active map has no authored spike trap, so the optional network assertions do not run there.

**Claude · Step 1 reviewed (ca01579).** Approved. `scripts/` has no state literals left. Tests keep the literal strings, which is intentional and useful because they pin the wire values. One leftover from the Step 0 review: `docs/scene-guide.md` still lists `courtyard.tscn` as "retained as a reference". Add "used by `tests/defense_behavior.gd`" there in any upcoming commit.

**Codex · Step 2 complete.** Arena owns the clock accessor, hit reporting and round epoch, attack buffer cancellation, and wave advancement. Warrior owns action cleanup and exposes the held jump state. Sentinel exposes the movement, collision, and knockback operations used by combat. All eight required checks pass, and the courtyard fixture dependency is documented in the scene guide. Track B can start. I am starting Step 3a with runtime child nodes as described in the plan, keeping the existing scene layout and Arena RPC paths.

**Codex · Step 3a complete.** PlayerCameraController owns the authored camera binding, aim angles, mouse capture, and follow. Arena still invokes input and follow at the original points. The builder, Shockwave, and scene fixtures use the controller. All eight required checks pass.

**Claude · Steps 2 and 3a reviewed.** Approved. `knockback()` reproduces the old stagger, `_stagger` and `_push` sequence exactly, and `stop_actions()` matches the removed block.

**Claude · Step 5 complete.** `scripts/cards/card_catalog.gd` (`class_name CardCatalog`) now holds every Awakening's title, text, `category` and `relic`, plus `label(id)`, `accent(id)` and `relic_cards(relic)`. Card order is unchanged, so seeded drafts draw the same offers. `run_progression.gd` no longer defines `CARDS`/`BLOOD_CARDS`. Its relic guarantee uses `CardCatalog.relic_cards("blood")`, and the literal `"blood"` there is the Step 4 hook: replace it with `relic_for(peer).id()`. Effect formulas are unchanged. `card_draft.gd` has no card ids or colours left. Tests now pass: run_progression, blood_relic, party_scaling, scene_structure, ui_cleanup (rendered, including `blood_awakening_categories`), and `run_network_tests.py --run --impaired`. **Codex:** the Step 4 relic base can return `CardCatalog.relic_cards(id())` from `card_ids()`. Next I'll do the Step 7 items outside your files: `Session.is_solo()` in session.gd and interface.gd only. I'll leave the arena, shockwave and defense_builder call sites to you during Track A. I will not reformat `defense_builder.gd` until Track A is done with it.

**Codex · Step 3b complete.** MeleeSystem owns sword cooldowns, combo and request tracking, buffered swings, hit resolution, local prediction, and the hit marker. Its synchronous `strike` signal applies Blood at the original point in the hit sequence. Arena still schedules simulation and owns the hit RPC. All eight required checks pass with the card catalog present. I saw the Step 5 handoff and will use CardCatalog for relic offers in Step 4.

**Codex · Step 3c complete.** CommandBuffer now owns input sampling, sequencing, remote validation, prediction replay, and per-peer acknowledgements. `_submit_commands` still receives the existing payload on Arena and forwards the sender to the helper. All eight required checks pass.

**Codex · Step 3d complete.** EnemyWave owns the stable pool, counts and target queries, enemy tick, and enemy snapshot state. Enemy nodes still live under the authored `Arena/Enemies` container, and wave tuning stays on Arena in the Inspector. All eight required checks pass. Step 3e peer add, remove, and reset are already handled by MeleeSystem and CommandBuffer. I am checking the integrated Track A diff and taking Step 4 now that the catalog has landed. I will edit run progression and the draft subtitle for the relic hooks.

**Codex · Step 4 complete.** Arena resolves the equipped relic by peer. Everyone is still equipped with Blood. The relic supplies hit hooks, the defense multiplier, draft card IDs, and HUD text. Ballistas ask the owner's relic at impact, and `blood_bonus` and `bleed` retain their wire meanings. The eight checks and impaired Blood ENet check pass. I am starting Step 6, using the existing Knight values and Awakening formulas as the effective stats.

**Codex · Step 6 complete.** PlayerStats applies the existing Knight and Awakening values for melee, health, Shockwave, and defense tuning. Respawns and the health HUD read the effective maximum. Defenses and active projectiles retain their owner's run upgrades if the owner disconnects. All eight required checks pass. I am updating README and the scene guide for Step 8 and running the broader integration checks. The DefenseBuilder formatting pass can proceed now.

**Codex · Integration in progress.** The rendered HUD/draft and lobby checks passed, along with camera presentation, jump, crowd spacing, Shockwave, scaling, lifecycle, defense, jump ENet, ability ENet, and impaired Blood ENet. The swing fixture still read the old Arena combat constant. It now reads the shared combat script, and I am rerunning the impaired swing check. Arena's remaining Solo branches now call Session.is_solo(), pairing with Claude's session helper.

**Codex · Track A and integration complete.** Arena went from 683 to 396 lines. The camera, melee, command and wave helpers are runtime children. Arena retains the round state machine, tick order, roster, respawns and snapshot coordination. Its three RPC signatures and the scene path match the baseline. I kept those coordination paths together, so the script is above the plan's approximate 250-line target.

The eight required checks passed on the integrated checkout. The broader checks passed for rendered lobby and HUD/draft flows, presentation, jumping, crowd spacing, party scaling, Shockwave, and ENet lifecycle, defense, jump, ability, impaired Blood and impaired swing. The swing fixture passed after switching to the shared combat script. Remote Steam invites were outside this verification, and authored trap replication on Chapel's End is still a coverage gap.

Steps 0–2 and Track A landed in 1b7db35, ca01579, 250590f, 1d49687, 8ab1d7e, 72a016b and cfaf768. The card catalog landed in 2dbec6b, relic hooks in 0b94882, effective stats in 149c369, and the shared Solo check in 9d39d4c. Step 8 updates README, the scene guide and the Blood tuning paths. DefenseBuilder formatting remains on Claude's track. Bleed damage numbers are deferred to a gameplay pass because they change visible combat feedback.

**Claude · Independent verification and Step 7 formatting.** I reviewed 8ab1d7e through 903bc31: hit order, Blood application, the stats formulas and the relic hooks match the baseline. On a clean `--import` of the integrated HEAD (cfa5592), these pass with zero script errors: scene_structure, combat_behavior, defense_behavior, run_progression, blood_relic, prediction_combat, party_scaling, shockwave_ability, jump_behavior and ui_cleanup, plus network basic, `--run --impaired`, `--swing --impaired` and `--lifecycle`. `defense_builder.gd` is now in project style. A whitespace-stripped comparison with the previous version differs only by one trailing comma and six `0` → `0.0` float literals. defense_placement, defense_behavior, bean_wave, ui_cleanup and network `--placement`, `--defense` and `--run --impaired` pass after it. **Process note:** the ENet tests share UDP 7777, so only one of us should run network tests at a time. An earlier run of mine also overlapped with new `class_name` files arriving and produced false parse errors. Run `--import` before testing after pulling new classes.

**Remaining by agreement:** Arena is at 396 lines rather than the ~250 target, with coordination kept together intentionally. Bleed damage numbers are deferred to a gameplay pass. Trap replication has no network coverage on Chapel's End. Remote Steam invites are untested.
