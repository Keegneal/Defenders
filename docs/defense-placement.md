# First defense placement prototype

Run the game with **F5**, then **Play solo**, or start the existing co-op session. Chapel's End now starts with a 60-second build phase followed by one wave of 50 bean enemies. See `docs/bean-wave.md`.

## Controls

| Control | Action |
| --- | --- |
| **1** | Select barricade placement (press again to cancel). |
| **2** | Select ballista placement (press again to cancel). |
| **Mouse** | Aim the preview onto nearby terrain; moving the character moves its placement reach. |
| **R** | Rotate the selected defense by 45 degrees. |
| **Left click** | Place a green preview. Stay in build mode to place another. |
| **Right click** | Cancel placement and return to sword combat. |
| **X** | Aim at an existing defense to reclaim it. Only its builder can reclaim it, within 8 metres. |
| **Esc** | Cancel placement and open the normal menu. |

Green means the preview can be placed. Red means something blocks it; the HUD explains why. Ballista placement shows the firing direction and range/arc on the ground.

Placement snaps to a 0.5 metre grid. It requires terrain under the whole footprint, reasonably even ground, a clear volume, and a clear line from the character. It rejects placements inside buildings, the relic, actors, enemies, or other defenses.

There is no construction currency in this prototype. The team can place up to **12 defenses**. Defenses can be placed and reclaimed during the 60-second build phase. Placement closes automatically when the wave starts; existing defenses remain active. Restarting the round removes them all. Defenses belonging to a departed player remain until destroyed or the round restarts.

## The two defenses

- **Barricade:** 900 health. A solid, approximately 4.2 metre wide barrier. Sentinels that encounter it stop and attack it for 10 damage per attack, then continue along their lane when it breaks. Players collide with it too; leave a gap to move around it.
- **Ballista:** 400 health. Automatically fires a real moving bolt at a visible enemy inside a 18 metre range and 140 degree forward arc. Each hit deals 60 damage, with 1.2 seconds between shots. It can fire over the barricade on reasonably level ground. Buildings and other solid geometry block bolts. Enemies can destroy a ballista that obstructs their route.

Try putting a barricade across part of a lane and a ballista behind it, pointing toward the enemy entrance. Keep room to move around the barricade.

## Edit in Godot

- `scenes/defenses/barricade.tscn` and `ballista.tscn` are reusable scenes built from ordinary meshes and a collision shape. Edit their appearance there.
- On the defense root, tune **Max Health**, **Shot Damage**, **Shot Interval**, **Attack Range**, and **Half Arc Degrees**. Firing properties apply to the ballista.
- `scripts/placed_defense.gd` contains the placement footprint dimensions. Keep those dimensions and the scene collider consistent if changing sizes.
- `scripts/defense_builder.gd` handles placement, reclaiming, and the team limit. `Arena/DefenseBuilder` in `main.tscn` owns placed defenses at runtime.
- On Sentinel, **Defense Damage** changes its damage against placed defenses. Existing Attack Damage still controls damage to the core.

The map starts empty of these defenses. Players construct them during play; they are cleared between rounds and are not saved as editor map changes.

## Co-op and checks

The host validates every placement/reclaim request and owns projectile hits, defense health, and enemy damage. Snapshots include placed defenses and active bolts. Late joiners receive existing defenses. Replayed placement requests do not create duplicates. Preview ghosts have no collision or gameplay authority.

Both players need the updated project/build. The session compatibility identifier was changed. The older exported executable has not been rebuilt.

Focused checks cover valid/invalid placement, collision, barricade destruction and enemy continuation, real ballista hits and firing limits, reclaim ownership, preview cancellation, and round cleanup. Real ENet host/client checks with simulated latency, jitter and packet loss cover client placement, late join, health/shots, ownership, duplicate requests, reclaiming, and restart cleanup. These local checks do not establish a Steam friend connection.

This pass adds placement and the two defenses. The playtest now has a 60-second build phase and one 50-enemy wave. Currency, repairs, upgrades, save/load, and player abilities remain future iterations.

Starter difficulty values and the small lane-defense check are documented in **docs/starter-balance.md**.

The latest arrival/range test uses batches of four per lane and an 18 m ballista range. See **docs/bean-batches.md**.
