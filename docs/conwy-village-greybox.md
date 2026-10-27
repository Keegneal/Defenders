# Editing the village greybox

Open `C:/Users/Syn/Documents/GitHub/Defenders/project.godot` in Godot, then double-click **scenes > maps > conwy_village.tscn** in the FileSystem panel. **F5 > Play solo** runs it.

## Two active approaches

Two enemy approaches are active: **Market Gate > Market > Relic Ward** and **Upper Gate > residential lane > Relic Ward**. The village includes an irregular wall circuit, simple house masses with roofs, a chapel, market stalls, side courts, and a shallow mill ditch. The upper gate is open with a staging area and an editable UpperLane path. Its route bends around the current house placements. The quay gate remains closed for a later iteration. All floors stay flat in this pass; the ditch uses low banks around the existing floor.

The market street is 10 m wide. A working spike trap occupies the former 6 by 4 m marker, leaving about 3 m on each side. It warns for 0.2 seconds, then deals 45 damage to each living sentinel on the plate once per burst. It recharges for 2.5 seconds. Players are not damaged and the trap does not block movement. Three test sentinels deploy at 15, 19, and 23 seconds: SentinelWest and SentinelEast use the market approach; SentinelCenter uses UpperLane. Their deployment and normal movement speed are unchanged from the bridge build.

## Add a prebuilt house

1. Open the village scene in the 3D editor.
2. In the **FileSystem** panel, expand **scenes > buildings**.
3. Drag **house_small.tscn**, **house_tall.tscn**, or **house_long.tscn** into the 3D view.
4. Select the new house's top node in the Scene tree. Move or rotate it with the normal editor gizmos.
5. In the Inspector, change **Size > X / Y / Z** to resize the body. The roof, facade details, and collider update together. The house origin is at ground level: **Transform > Position > Y = 0** places it on this map's floor, even after changing its height.
6. Change **Roof Height**, **Color**, **Roof Color**, **Detail Color**, or **Window Color** to vary its appearance. **Show Details** toggles the door/window/chimney placeholders.
7. **Ctrl+D** duplicates the selected house. **Ctrl+S** saves your map.

To see all three houses together, open **scenes > previews > building_preview.tscn** and press **F6**.

## Edit a house already on the map

Expand **Buildings** and select **Inn**, **Forge**, or any other named house. These are instances of the same three prebuilt scenes. Move, rotate, resize, or recolor them with the controls above. Their previous sizes and body collision positions were preserved when converting them to instances.

Select the house root, not a Mesh, Collision, Roof, or Details child. Each placed instance can have its own Inspector overrides. To edit the shared source scene, open the house's scene file or use its scene icon in the Scene tree. These are solid greybox houses, with placeholder doors and windows and no interiors.

## Add or edit a spike trap

1. In **FileSystem > scenes > defenses**, drag **spike_trap.tscn** into the map.
2. Place its root at **Position Y = 0** on the flat ground. Move and rotate it like a house.
3. On the root, edit **Footprint**, **Damage**, **Warning Time**, or **Recharge Time** in the Inspector. Footprint X is width along local X; Footprint Y is depth along local Z.
4. Toggle **Enabled** to disable it, or **Show Status** to hide its floating prototype status label.
5. **Ctrl+D** duplicates it. Save your scene and play.

The already placed trap is **Traps > MarketSpikes**. In the editor, its spikes are visible as a placement preview. During play they retract until a sentinel triggers them. Only living, active sentinels standing inside the footprint when the burst fires take damage. Multiple sentinels can be hit in the same burst; standing on the trap does not apply damage every frame. The trap resets when the host restarts the round.

The host alone evaluates hits. Trap phase, recharge, burst count, and enemy damage are shared with clients; shared hit feedback uses the existing damage popup. Place and tune traps in Godot for this pass. Buying or placing them during a match is later work.

## Change floors

1. Expand **Floors** and select **StreetFloor**, **VillageGround**, or **RelicWardFloor**.
2. Open the **GridMap** panel at the bottom and select a floor tile.
3. Use **Paint** or **Erase** in the GridMap toolbar. Keep **Change Grid Floor** at **0**.
4. Each cell is 2 m. Save and play to judge your edit.

The three floor grids use separate cells at the same height. Erase a cell from its original grid before painting a different floor grid in that position, so you avoid overlapping floor surfaces.

## Other things you can edit

| Scene group | What it contains |
| --- | --- |
| MarketGate | Two towers, lintel, gate label |
| TownWalls / WallTowers | Wall sections and towers |
| Buildings | Named editable house masses |
| Market | Small solid stall placeholders |
| RelicWard | Low walls and corner pillars |
| Traps | Reusable MarketSpikes trap instance |
| LayoutMarkers | Ground labels |
| UpperApproach | Open upper gate, staging rails and gate lights |
| FutureApproaches | Closed quay gate |
| MillDitch | Low banks; no terrain excavation yet |
| Spawns | Player1–Player4 spawn/respawn markers |
| Routes | MarketLeft and MarketRight for the market; UpperLane for the upper gate; MarketCenter retained as an alternate track |
| Lighting / Torches | Violet environment and warm local lights |

**DefenseCore** is the blue relic placeholder. The first point of each Route sets a sentinel spawn. Routes are authored paths: they do not automatically change when you move a house or paint floor. Keep them in the streets. Deployment delay and speed are on the three sentinel instances in `scenes/main.tscn`, under **Arena > Enemies**.

## Basic checks

Basic checks used for this pass: `tests/trap_behavior.gd` for bursts, recharge, friendly safety, rotation, snapshots, and round reset; `tests/village_greybox.gd` for map collision, house resizing, trap clearance, upper-gate traversal, and enemy travel on both approaches; and `tests/run_network_tests.py --impaired` for real ENet host/client movement, combat, shared damage/death, leaving, rehosting, shared trap hits, and rejection of client-authored trap damage. The latter adds 90 ms each way, jitter, and packet loss. A remote Steam test still needs a friend on another computer.

## Build

The Windows build is under **builds/defenders-spike-trap**. Both players must use this new build; the lobby version distinguishes it from the bridge map. Steam must be running for Steam parties. The previous `scenes/maps/relic_hall.tscn` and `scenes/courtyard.tscn` remain available as earlier layouts.
