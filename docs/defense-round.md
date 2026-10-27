# Blue core defense round

Press **F5**, then **Play solo**, or host a party and choose **Begin defense**. Protect the blue box from three sentinels. The village has two active approaches. Market sentinels deploy at 15 and 23 seconds; the upper-lane sentinel deploys at 19 seconds. Each follows its lane, attacks nearby defenders, and damages the core on arrival. Players respawn after four seconds while the round continues.

The core has 300 health. Sentinels have 180 health and deal 15 core damage every 1.25 seconds. Defeating all three clears the round. Losing the core ends it. The host's **Restart defense** button resets the core, sentinels, and players while keeping the party connected. Defeated sentinels do not reform during the round.

## Edit the blue box

Open `scenes/maps/conwy_village.tscn`. Select **DefenseCore**. Move it with the normal 3D tools; **Size** updates its visible mesh and collider together. **Color** and **Max Health** are Inspector properties. The child **Nameplate** controls label placement and styling. Move **CoreRing** with the core if you reposition it.

## Edit the lanes

In the village scene, expand **Routes** and select **MarketLeft**, **MarketRight**, or **UpperLane**. Use Godot's Path3D curve editing tools in the 3D toolbar to move, add, or remove curve points. Keep points just above the floor (the current paths use Y = 0.1).

The first curve point sets that sentinel's spawn; point order sets its route. End the path roughly 2.4 units from the core center so the sentinel can stand beside the box and attack it. Update lane endpoints when moving or resizing the core. Leave clearance for the sentinel's collider around walls, torches, and other obstacles. Paths follow authored curves with physical collision; they do not calculate detours around newly placed obstacles.

Open `scenes/main.tscn`, expand **Arena → Enemies**, and select a sentinel to edit **Route Path**, **Start Delay**, **Move Speed**, **Attack Damage**, or **Attack Interval**. The three sentinels are instances of the same reusable `actors/sentinel.tscn` scene. The core and paths are normal nodes in Courtyard; no extra scenes were added.

The host simulates enemies, core damage, combat, and round results. Clients receive each enemy's state plus core health and round progress, including when joining a running round. All players need the same updated build and level. This is one three-enemy round; defense construction and additional waves are future work.

## Basic spike trap

The market spike trap warns for 0.2 seconds, hits each sentinel currently in its footprint for 45 damage, and recharges for 2.5 seconds. Players are safe and can walk through the plate. Drag additional instances from `scenes/defenses/spike_trap.tscn` into the level, and edit their root Inspector settings. The host alone applies damage. Trap state and hit feedback replicate to the party; restarting a round resets traps as well as enemies.
