# Chapel's End village greybox

Open `scenes/maps/village_end.tscn`. **F6** walks the map from the village entrance. **F5 → Play solo** starts the existing defense round here. WASD moves, mouse aims, Space jumps, Esc releases the mouse. The previous maps and blank terrain remain unchanged.

Three roughly 9 m lanes lead from the south toward the relic at the north chapel. A follows the mill stream without crossing it. B passes the cottages and well. C wraps around the orchard and merges with B before the final courtyard. Narrow painted connections between the lanes are player shortcuts. Low terrain banks separate the approaches, and the ground rises gently about 3 m toward the relic. Buildings, orchard blocks, mill wheel, and low walls are scale placeholders.

There are no fixed defense pads or preplaced traps. The roads leave continuous room for future defense placement; this map change does not add a player construction system. Enemies still follow authored routes and do not reroute around newly placed obstacles.

## Edit

- Select **Terrain** to sculpt and paint with Terrain3D. Save with Ctrl+S. Height and paint data live under `terrain/village_end/data`, separate from the blank scene.
- Building roots expose **Size** and colors. Move their roots to reposition collision and visuals together.
- **Routes/VillageRoad**, **MillRoad**, and **CemeteryRoad** are enemy Path3D curves (names retained for existing arena references). Terrain-painted roads and route curves are separate: update both after changing the road layout. Keep curve points just above the terrain and endpoints beside the relic.
- **Spawns/Player1–Player4** are co-op spawn markers; **Spawn** is the standalone F6 start.
- **DefenseCore** is the relic objective. **Overview** is the menu camera.

The existing three test sentinels use this map in `main.tscn`. Steam lobby protocol is `defenders-village-end-1`; all players need this same map revision.

## Focused check

Run Godot headlessly with `--path . --script res://tests/village_end_greybox.gd`. This checks saved terrain, player traversal of all three lanes, enemy arrival and relic damage. It does not exercise online Steam play.

`tools/maps/build_village_end.gd` is a one-shot authoring helper. **Do not rerun it after manual editing**: it replaces this scene and its terrain data. Gameplay loads saved resources and never regenerates the map.
