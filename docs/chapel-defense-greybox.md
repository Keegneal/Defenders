# Chapel's End gameplay greybox

This is a playable blockout based on the Chapel's End concept image. The emphasis is lane width, movement between lanes, and defending the shared blue core.

## Play

- **F5**, then **Play solo**, runs the new map with combat and the existing defense round.
- Hosting/joining uses the same map and existing four-player co-op code.
- A 60-second build phase is followed by one wave of 50 bean enemies across the three lanes. They move at 2.0 m/s. Select Arena in main.tscn to tune Wave test settings. See docs/bean-wave.md.
- Four player spawn markers sit in the relic courtyard. The initial camera faces the incoming lanes.
- **F6** on the map scene gives the existing local walk/jump preview. Use F5 for enemies, attacking, and co-op.
- Both players need the updated project/build. The session compatibility identifier was changed for this map. The previously exported executable has not been rebuilt.

## Edit in Godot

Open `res://scenes/maps/chapel_defense.tscn`.

| Scene node | What to edit |
| --- | --- |
| **Terrain** | Sculpt the ground and paint Ground/Path with Terrain3D. Terrain data is separate under `res://terrain/chapel_defense/data`. |
| **Buildings** | Move/rotate the individual house instances. Change **Size**, **Roof Height**, and colors in the Inspector. The same existing house prefabs are reused. |
| **RelicCourtyard** | Move or resize the wall sections, entry gates, and watch posts. Each simple block has an editable Size that updates collision. |
| **Routes** | Select MillLane, VillageLane, or OrchardLane and edit its Path3D curve to change the enemy centerline. |
| **PlayerConnections** | Reference centerlines for the two painted paths between lanes. Enemies keep following their own lane. |
| **DefenseCore** | Move the blue objective or edit its health/size. Keep the ends of all three enemy routes close enough to reach it. |
| **Spawns** | Move the four player start/respawn markers onto clear ground. |
| **Orchard / Graveyard / FencesAndLowWalls / MillStream** | Ordinary nodes you can move, duplicate, or remove. |

**The visible roads are painted terrain.** Editing a Path3D changes the enemy route; it does not repaint or reshape the ground. After moving a route, paint/flatten its road to match, keeping roughly 10 metres of clear width. This avoids the overlapping custom road meshes from the earlier blockout.

The side connections are about 4.6 metres wide. Keep their entrances clear when moving houses and fences. They let players switch lanes near the fighting positions without returning all the way to the courtyard.

The mill stream is shallow with walkable banks. It has no water movement rules; players can walk back onto land.

The previous `village_end.tscn` scene and its terrain were preserved. The game now instances `chapel_defense.tscn` through `main.tscn`.

## Scope and verification

Players can place a barricade and ballista during the build phase using 1 / 2. See `docs/defense-placement.md` for controls and tuning, and `docs/bean-wave.md` for the single-wave loop. Architecture and vegetation remain simple placeholders.

Checks performed against the saved map:

- Actual player movement along all three routes and both lane connections.
- Four safe spawn/landing positions, clear space either side of the route centers, and jumping/landing.
- Walking out of the stream without jumping.
- All three sentinels reaching and damaging the relic.
- Real ENet host/client movement and shared combat, including simulated latency/jitter/packet loss.
- Enemy/core state, late join, loss, host restart, and round clear replicated between host and client.
- Native Godot rendering of the overview and gameplay view.

The peer checks exercise the same Session/Arena gameplay used by Steam. They do not establish a real Steam friend connection.

`tools/maps/build_chapel_defense.gd` is an offline authoring helper. Gameplay loads the saved scene; it does not regenerate the map. The helper refuses to overwrite an existing map. Continue editing the saved scene and terrain normally.
