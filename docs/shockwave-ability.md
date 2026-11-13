# Sword shockwave

**F5 → Play solo**, then press **Q during combat** while standing on the ground. Aim with the camera before casting. The player plants their feet and commits to the cast; walking, jumping and normal sword swings resume after recovery. The HUD shows Ready or the cooldown remaining.

- 30 damage to each enemy hit, once per cast.
- A ground-following wave travels forward up to 10 m in a 70° cone, with a raised blue crest and a fading trail.
- A hit interrupts enemy attacks and staggers for 0.7 seconds. Enemies can slide roughly 2.3 m on open ground. Walls block the wave, and knockback respects collisions.
- 12-second cooldown starts when the cast is accepted; no mana or per-wave charges.
- Animation runs at 1.4× speed, about 2.12 seconds total. Impact is at source frame 50, about 1.19 seconds after acceptance.
- Death before impact cancels the cast; cooldown is retained until restart. Build phase and round end do not permit casting. Restart clears casts, waves and cooldowns.

Host authority validates the caster, phase, ground state, attack state, cooldown and round number. Clients send a reliable request, then display the accepted cast through snapshots; the cast is not locally predicted. Damage, obstruction and stagger are simulated on the host. The compatibility identifier was updated; both peers need the same revision.

## Animation

Original download is preserved as `assets/animations/source/sword_cast.fbx` with sampled transforms beside it. The source directory is ignored by Godot import/export. `Sword_Cast_Source` is the untouched retargeted take. `Sword_Cast` holds the last safe contact pose during the source's below-ground hand plunge and blends into recovery. Existing locomotion and sword clips remain in the same library.

Open `scenes/previews/character_preview.tscn` and press F6 to preview the cast. The selector includes both versions. Raw FBX sampling: Blender `--background --python tools/animations/sample_sword_source.py -- sword_cast.fbx`. Retarget: Godot `--headless --path . --script res://tools/animations/build_sword_library.gd -- --casting`. Rebuilding the base sword library preserves the cast clips.

Tune base damage and cooldown in `scripts/player_stats.gd`. Tune range, travel speed, push strength, arc and impact timing in `scripts/shockwave_ability.gd`. Animation speed/duration must agree with `show_cast` in `scripts/warrior.gd`.

## Focused validation

- `tests/shockwave_ability.gd`: cast timing, movement/attack lock, multiple enemies hit once, cone, walls, cooldown, death and restart.
- `tests/sword_animation.gd`: existing clips and attack timing still intact.
- `python tests/run_network_tests.py --godot <executable> --ability --impaired`: two real ENet peers, client requests, accepted cast/visual/cooldown replication, crowd damage, rear target safety and duplicate rejection with latency/jitter/loss.
- Existing `--swing --impaired` check protects normal attack prediction. Its height checks now measure clearance above the map's terrain rather than assuming a world-zero floor.
