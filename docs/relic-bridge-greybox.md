> Earlier layout reference: the active game now uses `scenes/maps/conwy_village.tscn`. See `docs/conwy-village-greybox.md` for the village.

# Editing the relic hall in Godot

## Start here: add one floor tile

Use the Godot editor, not the exported Defenders.exe. Open the project at:
`C:/Users/Syn/Documents/GitHub/Defenders/project.godot`.

1. In the **FileSystem** panel, expand **scenes**, then **maps**. Double-click **relic_hall.tscn**.
2. In the **Scene** panel, expand **Floors** and click **HallFloor**. This is the room floor.
3. Open the **GridMap** panel at the bottom if it is collapsed. Select the **Floor 2m** tile.
4. In the GridMap toolbar, select **Paint**. Hover over icons to read their names. Keep **Change Grid Floor** at **0**.
5. Click an empty square beside the room floor in the 3D view. A 2-metre floor tile should appear, with collision already included.
6. Press **Ctrl+S**, then **F5**, then **Play solo** to try your change. Stop the game before editing again.

To remove a tile, select **Erase** and click it. **Ctrl+Z** undoes an accidental edit.

If the tile list is missing, select **HallFloor** again. Selecting **Floors**, a wall, or the scene root will not show floor-painting tools.

## Which part do I select?

| What you want to change | Select in the Scene panel |
| --- | --- |
| Room floor | Floors > HallFloor |
| Bridge floor | Floors > BridgeFloor |
| Enemy landing floor | Floors > SpawnLanding |
| Room wall | Walls > WestWall, for example |
| Bridge railing | BridgeRails > WestRail or EastRail |
| Orange trap marker | LayoutMarkers > TrapFootprint |
| Enemy route | Routes > BridgeLeft, BridgeCenter, or BridgeRight |

The floor is painted with tiles. The existing walls and rails are individual blocks.

## Try changing a wall

1. Select **Walls > WestWall**. Select the named wall itself, not its Mesh or Collision child.
2. In the Inspector on the right, change **Size** to make it longer, taller, or thicker. Its collision updates too.
3. To move it, expand **Transform > Position** and change X, Y, or Z. Y is height; X and Z move it across the ground.
4. Save and play again.

Adding bridge floor tiles does not move its rails. Move the rails separately when widening the bridge. Enemy routes also stay where you put them; painting floor does not create a route.

Ignore the tile-source scene, MeshLibrary export, and command-line tests while learning to edit. The tile library is already set up.

GridMap controls reference: [Godot 4.6 documentation](https://docs.godotengine.org/en/4.6/tutorials/3d/using_gridmaps.html#gridmap-panel).

---

The sections below are optional reference details.

## What is built

- A flat 24 × 24 m hall with the existing blue core and player spawns.
- One north bridge: 8 m clear width and 34 m long, plus a 16 × 10 m enemy landing.
- A non-functional 4 × 6 m amber trap footprint. Each side leaves a 2 m movement strip. It has no collision, damage, placement, or building logic.
- Three authored tracks along the same bridge. The existing sentinels deploy at 15, 19, and 23 seconds, enter the hall, and attack the core. These are three test attackers on one approach, not three completed bridges.
- Simple rails, gate, supports, and the existing violet environment. The hall is open-roofed for the camera.

This pass is for judging width, travel time, movement around the trap, and room in the hall. Further approaches and elevation are later iterations.

## Paint and edit the floor

Expand **Floors** and select **HallFloor**, **BridgeFloor**, or **SpawnLanding**. These are ordinary Godot **GridMap** nodes with the tile library already assigned. Use the GridMap palette and paint/erase/rotate controls in the 3D editor. The cell size is 2 m; floor Y = 0 has its walkable top at world Y = 0. Each floor cell has collision.

The shared palette is `assets/greybox/greybox_tiles.tres`: Floor, Light Floor, Dark Floor, Low Wall, Full Wall, and Pillar. Floor lines mark the 2 m grid. Palette thumbnails are included. The source meshes are in `assets/greybox/greybox_tiles_source.tscn`; edit a source mesh/material and use Godot's **Scene → Export As → MeshLibrary** to update the library when needed. Preserve existing item IDs while updating a library used by a map.

Widening the bridge requires painting more floor cells and moving the rails outward. The current floor spans X = −4 to +4 m. The trap spans X = −2 to +2 m and Z = −32 to −26 m. A clear walking strip remains on either side.

## Move blocks, markers, and paths

**Walls**, **HallStructure**, **BridgeRails**, **LandingRails**, and **BridgeSupports** contain named editable block parents. Move them normally, or change **Size** in the Inspector to update mesh and collider together. **LayoutMarkers/TrapFootprint** is an ordinary MeshInstance3D with a BoxMesh; resize or move it to try other trap sizes. Its labels are separate children in LayoutMarkers.

Move **Spawns/Player1–Player4** for player spawn positions. Under **Routes**, edit **BridgeLeft**, **BridgeCenter**, or **BridgeRight** with Godot's Path3D curve tools. Their first points set sentinel spawns. Keep route points on the painted floor; they do not reroute automatically when floor or walls are edited. Select a sentinel in Main → Arena → Enemies to change its deployment delay or speed.

## Basic checks

Run only the relevant checks while iterating:

```powershell
& 'C:/path/to/Godot.exe' --headless --max-fps 60 --path . --script res://tests/bridge_greybox.gd
python tests/run_network_tests.py --godot 'C:/path/to/Godot.exe' --impaired
```

The map check covers floor collision, travel through and beside the trap marker, and sentinels reaching the core. The two-peer check covers movement, predicted attacks, shared damage/death, disconnect cleanup, and a new session, with a simulated 90 ms delay each way, jitter, and packet loss. Real remote Steam play remains a separate hands-on check. Both players need this same map build.
