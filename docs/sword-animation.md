# One handed sword animation

The Player scene uses `assets/animations/player_animations.tres` through its existing model AnimationPlayer. This is a saved resource visible in the editor, with the original 13 pack clips plus:

- **One_Hand_Sword_Combo**: the complete 4.533-second FBX take, retargeted and made in place.
- **One_Hand_Slash**: source frames 22–46, used for the first attack.
- **One_Hand_Backhand**: source frames 52–76, used for the follow-up attack.

Both gameplay excerpts now play 30% faster, with a 0.40-second attack cadence (previously 0.52 seconds). `ATTACK_SPEED` in `scripts/combat.gd` scales animation playback, damage windows, and the swing's movement timing together; the first swing opens at about 0.185 seconds and the follow-up at 0.162 seconds. The saved clips and their poses are unchanged, so damage still matches the same retargeted blade sweep. Damage and movement remain host-authoritative, including for Steam clients. The source's forward travel is not applied to the CharacterBody or camera. Both peers need the updated version for multiplayer.

Open `scenes/previews/character_preview.tscn` and press F6. The new full combo is selected initially. Choose the two excerpts to inspect the motions used during gameplay, or choose the original Sword_Attack/Sword_Attack2 for comparison. F5 runs the game with the new attacks.

The FBX uses a 38-bone version of the warrior rig; the game uses 32 bones. The bake matches bones by name and transfers motion using the target skin's inverse bind matrices. The glTF's initial armed pose differs from its skin bind pose, so using that initial pose as the retarget reference would deform armor and fingers. Feet are baked in world space to account for the different parent hierarchy. The sword and armor retain their existing attachments.

The library builder also restores constant rest tracks omitted by the glTF importer. Every pack clip explicitly controls all bone transforms, including Root. This prevents the Mixamo attack's root turn, tilt, or lowered position from remaining active during idle, movement, hit reactions, or death. The pack's existing animation keys are preserved.

The player's VisualRoot contains the model, nameplate, and team ring. Its position is interpolated between completed physics ticks; the camera follows this same rendered position. Client reconciliation uses a separate decaying presentation offset. The collider and network snapshots remain on the fixed simulation clock. This prevents high-refresh-rate strafing from producing a sawtooth between the moving character and camera.

Original download preserved at `assets/animations/source/one_hand_sword_combo.fbx`; sampled transforms are in the adjacent JSON. The folder has `.gdignore` so the raw source is not imported into the game or exported. The original `assets/characters/warrior.gltf` is unchanged.

To rebuild after replacing the source, run Blender in background with `tools/animations/sample_sword_source.py`, then run Godot with `--headless --path . --script res://tools/animations/build_sword_library.gd`. Inspect the preview and update the excerpt ranges and hit timings when changing animation sources. The builder regenerates the library from the original pack and the sampled FBX.

`tests/sword_animation.gd` checks clip selection, retained pack clips, valid bone paths, root drift, foot height, finger offsets, distinct poses, and animation/cooldown alignment. Combat and network regressions are also run against the new clips.

`tests/presentation_behavior.gd` checks both attacks transitioning into idle, running, walking, hit reaction, and death against an un-attacked reference character. It also checks the real solo controller while repeatedly strafing left/right at different camera angles, samples final render positions for frame-to-frame shake, and verifies teleport handling. Run with `--max-fps 144` to cover rendering faster than 60 Hz physics.
