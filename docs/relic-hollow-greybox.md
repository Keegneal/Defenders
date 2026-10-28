# Edit Relic Hollow

Open this repository's `project.godot`, then double-click **scenes → maps → relic_hollow.tscn** in Godot's FileSystem dock. Reload changed files if Godot prompts. Press **F5 → Play solo** to walk it with the character.

This is the active level in `scenes/main.tscn`. Your earlier `conwy_village.tscn`, including its edited houses and spike trap, remains available. The new map has three routes, one test sentinel per route, and no placed defenses. Wave scaling, hordes and building defenses are later iterations.

## The three edits to start with

1. **Move a house:** expand **Buildings**, select a house under one of the districts, press **W**, and drag an arrow. **E** rotates. **Ctrl+D** duplicates. Change **Size** on the house root to resize the house, roof and collision together. Drag more houses in from `scenes/buildings`.
2. **Reshape a road:** select **Routes → VillageRoad**, **MillRoad**, or **CemeteryRoad**. Use the Path3D curve editing tools above the 3D view and move its point handles. Adjust **Width** in the Inspector. The road mesh, collision and sentinel route use that same curve. Raise/lower a point's Y position to change the road's elevation. Keep slopes gentle and road ends inside the courtyard.
3. **Reshape a bank:** expand **Terrain** and select a bank or terrace. Its curve sets the top height. **Width** is the flat top; **Shoulder Width** controls the sloped sides; **Shoulder Drop** sets how far those sides fall. Mesh and collision update together.

Select a node and press **F** to focus the editor camera on it. Save with **Ctrl+S**, then press **F5** to try the result. These are saved scene edits; launching the game does not rebuild the layout from the authoring helper.

## Where things are

| Scene-tree group | What to edit |
| --- | --- |
| Routes | Three 10 m enemy roads; first curve point is each sentinel's start |
| Connections | Raised chapel access; connecting alleys and ward shortcuts removed for now |
| Terrain | Sloped banks, continuous cemetery terrace/descent, chapel terrace |
| Floors | Editable 2 m GridMap ground and the 32 × 27 m relic courtyard |
| Buildings | VillageStreet, MillDistrict and CemeteryDistrict house instances |
| MillStream | Shallow water and a sloped stream bed; water has no collision |
| Bridges | Mill bridge; move it if you move the crossing |
| Walls / Graveyard / ApproachGates | Ordinary resizable blocks |
| DefenseCore | Existing blue relic objective |
| Spawns | Player1–Player4 start/respawn markers |
| Labels | Optional route signs; hide the group for a cleaner view |
| Lighting | Existing violet world environment, moonlight and torches |
| Overview | Menu camera; select Preview in the viewport to inspect it |

The cemetery road starts 4 m above the courtyard and descends gradually. Its supporting **Terrain → CemeteryTerrace** is one continuous bank. **Width Profile** tapers its width, and **Conform To** makes its surface follow the cemetery road when the road curve changes. Edit the road to change the grade; the bank updates below it. The mill stream is shallow and walkable: its bed is about 0.85 m below ground, with 2 m sloped banks on both sides. On **MillStream → StreamBed**, Channel Depth controls the trough and Edge Extension overlaps the tiled shore. Keep the ground cutout clear of the slopes and keep the flat edges overlapping dry ground. GridMap ground has a cutout following the current stream, so moving the water alone will not move the cutout. Paint/erase **Floors → VillageGround** cells if you change its course.

Keep road widths around 8–10 m to begin with and preserve space for walking around future defenses. Roads curve smoothly between their authored points. Sharp hairpins can fold a wide road; spread adjacent points farther apart or shorten their curve handles.

## Play and co-op

F5 runs the new map using the existing character, camera, jumping and combat. The three current sentinels arrive after 15, 19 and 23 seconds and follow their assigned authored curves to the relic. They are pathing placeholders, not a horde or balanced wave system. In `main.tscn`, select **Arena → Enemies → SentinelWest/Center/East** to tune their deployment delay or speed.

Both players need the same project/export revision. The Steam lobby protocol is `defenders-relic-hollow-1`, preventing older map builds from joining this one. Local two-process smoke testing exercises the same gameplay replication; online Steam invitations still need a real second account/computer.

## Basic checks

```powershell
& "C:/path/to/Godot.exe" --headless --max-fps 240 --path . --script res://tests/relic_hollow_greybox.gd
python tests/run_network_tests.py --godot "C:/path/to/Godot.exe" --impaired
```

The map check walks the character down all three routes, back up the cemetery, across the chapel access, and verifies all three test enemies reach and damage the relic. The network check covers two peers moving, attacking, sharing damage, leaving and rehosting with simulated latency and packet loss.

`tools/maps/build_relic_hollow.gd` was used once to author the initial scene. You do not need to run it to edit or play. Running it again intentionally replaces `relic_hollow.tscn`, so keep working in the saved scene for your layout changes.
