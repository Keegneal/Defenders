# 60-second build phase and one 50-bean wave

This describes the earlier single-wave fixture. The active game now runs five waves with personal card drafts and persistent defenses; see [Run and cards](run-and-cards.md).

**F5 -> Play solo** starts the build phase. In co-op, the host chooses **Begin build phase**.

## Playtest loop

1. **Build for 60 seconds.** Move and jump freely. Use 1 / 2, R, and left click to place barricades and ballistas. X reclaims your own defense. The HUD shows the shared countdown and 50 incoming enemies.
2. **Wave 1 starts automatically.** Placement previews close, and placing/reclaiming is locked. Defenses already built remain active. Sword combat and ballistas can damage enemies.
3. **50 beans enter across the three lanes:** 17 mill, 17 village, and 16 orchard. Each lane admits a simultaneous batch of four every 5.6 seconds, arranged two across and two deep. The whole wave enters over about 22.4 seconds. The separated two-by-two formation gives each arrival a compact crowd. See `docs/bean-batches.md`.
4. **Clear or lose.** Defeat all 50 to clear the wave. Unspawned enemies count toward the remaining total, so killing the first few cannot finish it early. Destruction of the core ends the round.
5. **Restart defense** begins a fresh 60-second build phase, resets all 50 enemies, restores the core/players, and clears placed defenses.

The pause/menu overlay does not pause the shared countdown or wave. Late joiners receive the host's current phase, remaining time, placements, and individual enemy states.

## Bean enemy

`scenes/actors/bean_enemy.tscn` is a reusable capsule with two small eyes and a capsule collider. Its movement, damage, barricade attacks and replication use the existing enemy behavior in `scripts/sentinel.gd`.

Each lane has a different muted color for readability. Full-health labels are hidden to reduce clutter; damaged beans show their health, and the nearby target HUD still reports health. Current tuning: 120 health, 2.0 m/s travel, 4 player damage, 5 core damage, and 10 defense damage per attack, with a 1.5-second attack interval. Players have a host-controlled 0.4-second grace window against simultaneous crowd hits. See `docs/starter-balance.md`.

The pack uses authored lane routes with small sideways offsets. This is a basic crowd test; beans do not physically push one another apart when gathering at a barricade or the relic.

## Tune in Godot

Open `scenes/main.tscn`, select **Arena**, and expand **Wave test** in the Inspector:

- **Build Duration:** 60 seconds.
- **Wave Size:** 50 total enemies.
- **Spawn Batch Size:** 4 per lane.
- **Spawn Batch Interval:** 5.6 seconds.
- **Enemy Speed:** 2.0 m/s.
- **Enemy Health:** 120.
- **Player Hit Grace:** 0.4 seconds.
- **Enemy Scene:** the reusable bean scene.

Change these in the editor before running the game. Enemies are created under **Arena/Enemies** at runtime on every peer with matching names and routes. `main.tscn` no longer contains the three old placed robot instances. The editable map and terrain are unchanged.

The original `sentinel.tscn` remains available as an earlier visual. The session compatibility identifier was changed; both co-op players need the updated project/build. The older exported executable has not been rebuilt.

## Focused checks

- The build-phase transition was checked with an accelerated simulation clock: no early enemies, movement/placement available, automatic transition, previews closed, and placed defenses retained.
- All 50 beans spawned and physically traversed their routes, including both side offsets; the core took damage, all-50 clear worked, and restart/loss reset correctly.
- Existing barricade and ballista interaction checks pass with the bean model and phase controls.
- Real ENet host/client checks with latency, jitter and packet loss cover building, phase/timer replication, all 50 moving enemies, individual health, combat placement rejection, joining during the build phase, reconnecting during the wave, clear, and restart. That peer fixture shortens the build duration to eight seconds; the solo pacing check uses the production 60 seconds.
- Native Godot captures show the build phase and the actual fully deployed wave.

These local checks exercise the same game simulation used by Steam; a real Steam friend connection was not established during this pass.
