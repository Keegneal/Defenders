# Editing Defenders in Godot

Open the repository's `project.godot` in Godot 4.6.3. Reload externally changed files if prompted. **F5** runs the game.

## Scene map

Scenes represent reusable game objects, the level, and meaningful screens. Small parts stay in their parent scene or script.

| Scene under `res://scenes/` | Edit here |
| --- | --- |
| `main.tscn` | Game composition and Arena controller, with courtyard, runtime bean wave, and interface; Arena exposes Wave test settings |
| `maps/chapel_defense.tscn` | Active gameplay greybox: three separate relic-court entries, connected lanes, editable village buildings, Terrain3D ground |
| `maps/village_end.tscn` | Previous terrain village layout, preserved |
| `maps/blank_terrain.tscn` | Blank Terrain3D workspace; select Terrain to sculpt/paint and press F6 to walk |
| `maps/relic_hollow.tscn` | Earlier three-route greybox: village, mill crossing, cemetery terraces, relic courtyard and chapel access |
| `maps/conwy_village.tscn` | Previous village with edited houses and the spike trap, retained |
| `maps/relic_hall.tscn` | Earlier bridge and relic hall, retained as a reference |
| `courtyard.tscn` | Original courtyard, used by the `tests/defense_behavior.gd` fixture |
| `../assets/greybox/greybox_tiles_source.tscn` | Source meshes for the shared 2 m GridMap tile palette |
| `buildings/house_small.tscn` | Drag-and-drop cottage prefab with ground-level origin and editable size/roof/colors |
| `buildings/house_tall.tscn` | Tall house variant |
| `buildings/house_long.tscn` | Long house variant |
| `previews/building_preview.tscn` | F6 preview of all three house prefabs |
| `defenses/barricade.tscn` | Placeable barricade: ordinary shapes/collider; tune health on the root |
| `defenses/ballista.tscn` | Placeable ballista: ordinary shapes/collider; tune health, range, arc, rate and damage |
| `defenses/spike_trap.tscn` | Reusable floor spike trap; edit footprint, damage, warning, recharge, and status display |
| `actors/player.tscn` | Warrior, collider, animations, nameplate, ring, and camera |
| `actors/bean_enemy.tscn` | Active capsule enemy with eyes, collider, health and enemy behavior |
| `actors/sentinel.tscn` | Enemy collider, body pieces, materials, and nameplate |
| `ui/main_menu.tscn` | Host/join/solo menu, lobby, pause/resume controls, friend dialog, and HUD instance |
| `ui/hud.tscn` | Core/player health, round/target status, reticle, and controls |
| `previews/character_preview.tscn` | F6 character and animation workbench |

Defense placement is controlled by **Arena/DefenseBuilder**, a normal Node3D with `scripts/defense_builder.gd`. Players place the two defense scenes at runtime; they are not preplaced in the map. See **docs/defense-placement.md**.

Main's scene tree is:

```text
Main
├── Arena                     arena.gd on a normal Node3D
│   ├── Courtyard              level instance
│   ├── DefenseBuilder         placement controller and runtime defenses
│   ├── Enemies                stable bean pool created at runtime
│   ├── PlayerCameraController runtime camera helper
│   ├── CommandBuffer          runtime input and replay helper
│   ├── MeleeSystem            runtime sword combat helper
│   ├── EnemyWave              runtime enemy pool helper
│   ├── Abilities              runtime Shockwave node
│   ├── RunProgression         runtime wave and Awakening controller
│   ├── BloodRelic             runtime equipped relic
│   └── [defenders at runtime] player instances named by peer ID
└── Interface                  Main Menu instance
    └── Root
        ├── HUD                HUD instance
        ├── MenuCenter         menu and lobby controls
        └── InviteFriends      dialog and its row template
```

Double-click an instance's scene icon to edit its source. Players and Arena helpers appear in the **Remote** scene tree while running. Wave settings are editable on Arena in the saved scene. Arena's gameplay RPC path remains `/root/Main/Arena`.

## Character and camera

Open `scenes/actors/player.tscn`. Expand **VisualRoot → Facing → Model → AnimationPlayer** to inspect animations. Model instances the imported warrior; its normalization transform keeps it aligned with the collider.

**Space** jumps. Tune **Jump Speed** on the Player root in the Inspector (default 8). Jumping is predicted locally and validated by the host; the character uses its armed idle pose while airborne until a dedicated jump clip is added.

Camera settings are directly inside Player at **PlayerCamera → SpringArm → Camera**. Edit the spring length, collision settings, or field of view there. The controller positions this hierarchy at runtime; it follows the same interpolated position as the rendered character. Nameplate and TeamRing are children of VisualRoot so they follow that presentation together.

Open `scenes/previews/character_preview.tscn` and press **F6** to browse all 16 animations, pause/play, change speed, and toggle looping. The full One_Hand_Sword_Combo is selected initially. Gameplay uses the Slash and Backhand excerpts; the 13 original pack clips are retained. See `docs/sword-animation.md` for the animation resource and retargeting pipeline.

The saved animation library is `assets/animations/player_animations.tres`. Change gameplay timing in `scripts/combat.gd` so hosts and prediction clients share the same timing. Roll, PickUp, and Punch can be previewed but do not have gameplay controls yet.

## Level editing

Drag a house scene from **FileSystem > scenes > buildings** into the map. Select its root and use **Size** and **Roof Height** to edit it; its ground-level origin stays on the floor while resizing. Existing village houses are instances of these prefabs.

Open `scenes/maps/relic_hollow.tscn`. See `docs/relic-hollow-greybox.md` for the short editing guide. **Routes** contains VillageRoad, MillRoad and CemeteryRoad. Their Path3D curves drive the visible roads, colliders and test enemy tracks. Select one and edit its curve handles or Width. **Terrain** uses the same tool for sloped banks and terraces; Width, Shoulder Width and Shoulder Drop define its cross-section. **Connections** contains the raised chapel access. The connecting alleys and ward shortcuts have been removed for now. **Buildings** groups ordinary house instances by district. **Floors/VillageGround** remains a 2 m GridMap; **Floors/RelicCourtyard** is a resizable block. Move **Spawns/Player1–Player4** for start/respawn positions and edit **DefenseCore** for the blue objective.

The previous `scenes/maps/conwy_village.tscn` is preserved with its house edits and spike trap. Nothing from the defense kit is placed on the new map yet.

## World atmosphere

Select **Courtyard → Lighting → WorldEnvironment** to edit the shared violet sky, fog, glow, and ambient light preset. It uses `environments/cursed_courtyard.tres`; the animated cloud shader is `shaders/cursed_sky.gdshader`. See `docs/world-environment.md` for the controls.

## Menus and internal helpers

Open `scenes/ui/main_menu.tscn` in the 2D editor. The home screen is **MenuCenter/Screen**: **Header** holds the title, and **Layout** holds the **Loadout** panel beside the play **Menu**. Loadout's character and relic cards are built from the `CHARACTERS` and `RELICS` lists in `scripts/ui/loadout_select.gd`; an entry with an empty `id` shows as a locked "Coming soon" card. The choice is stored as `Session.character` / `Session.relic`, but every player is still equipped as Knight + Blood. Header and Loadout appear only on the home screen; the lobby and run menu use the Menu panel alone. MainMenu and Lobby under Screen/Layout/Menu/Content are ordinary child containers; InviteFriends is a child dialog. Edit their controls here. The hidden FriendRowTemplate inside the dialog is duplicated for the friends returned by Steam. HUD is kept as a reusable scene.

`scripts/interface.gd` binds the named controls to Session. Preserve those names or update its node paths when renaming controls. Theme styles live in `themes/defenders.tres`. Run the whole game to exercise menu actions with the world.

Session is a **script autoload** pointing at `scripts/session.gd`, configured in Project Settings → Globals → Autoload. It does not need a scene. Floating damage text is a transient Label3D created from `scripts/damage_number.gd`.

WASD actions remain in Project Settings → Input Map. Co-op simulation stays host-authoritative, with client prediction, snapshots, late joining, and clean teardown. Steam remains configured with development App ID 480; a remote invitation/join check needs a second account/computer.

The scene, combat, animation, presentation, lobby, and host/client regressions cover this cleanup. The presentation regression covers returning from attacks and smooth high-refresh-rate strafing.

## Blank Terrain3D workspace

Restart Godot once after installing the extension. Open `scenes/maps/blank_terrain.tscn`, select **Terrain**, and use the Terrain3D brush toolbar. Terrain data belongs to `terrain/blank/data`. F6 runs a local walk/jump preview through `scripts/terrain_sandbox.gd`; F5 still starts the current co-op level. The short guide is `docs/blank-terrain.md`.

## Build and wave timing

Select **Arena** in `scenes/main.tscn` and expand **Wave test** to edit Build Duration (60 s), Wave Size (50), Spawn Batch Size (4 per lane), Spawn Batch Interval (5.6 s), Enemy Speed, or Enemy Scene. F5 starts the build phase. Placement/reclaiming closes when the single wave starts. See **docs/bean-wave.md**.
