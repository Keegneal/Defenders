# Four-bean batches and shorter ballista range

Current defense playtest overrides the original damage/interval below: **40 damage, 1.6 s interval, 90° total arc**, and **600-HP barricades**. Range remains 18 m; batch pacing and enemy stats are unchanged.

Beans collide with each other and gently keep a gap. Near the relic or a player, they claim open attack positions and fan out instead of following the body ahead. Barricades offer positions across the approached face, so several enemies can attack the front without choosing positions behind it. Bodies behind a full front line press forward until space opens. Dead and unspawned beans do not block the crowd. The host controls movement, attacks and position claims, and replicates positions and attack wind-ups to clients.

Every enemy melee hit has a **0.35-second wind-up**, shown by a warm tint and slight crouch on the placeholder bean. Damage happens after the wind-up and requires the target to remain alive, in reach and visible. Stagger interrupts the pending hit. The interval between attacks is retained. Tune **Attack Windup** and **Crowd Gap** on the root of `scenes/actors/bean_enemy.tscn` (default 0.4 m soft spacing; pressure can compress the gap to body contact). Spacing uses a bounded nearby-body query rather than scanning the full horde for every enemy. Co-op peers must both use this revision (`defenders-swarm-1`).

This pass changes the arrival pattern and tower coverage. The 60-second build phase, 50 total beans, 17/17/16 lane split, health, damage, and hit grace are retained.

- **Four beans per lane arrive together**, placed as two across and two deep at the entrance. Their starting positions are separated instead of overlapping.
- **Each lane gets another batch every 5.6 seconds.** This preserves the previous average of one bean per 1.4 seconds while concentrating the arrivals.
- The whole map deploys 12, 24, 36, and 48 beans at 0, 5.6, 11.2, and 16.8 seconds into the wave. The final partial batches bring the total to 50 at 22.4 seconds. Mill/village finish with one extra bean each; orchard finishes at 16.
- **Ballista range is 18 metres**, reduced from 24. Its damage, firing interval, and arc are unchanged. Placement previews use the new range automatically.

## Edit in Godot

In `scenes/main.tscn`, select **Arena -> Wave test**:

- **Spawn Batch Size:** 4 per lane.
- **Spawn Batch Interval:** 5.6 seconds.

These replace the previous per-enemy Spawn Interval setting. Adjust them before running. Set Batch Size to 1 for a single-file comparison. The ballista root exposes **Attack Range** in `scenes/defenses/ballista.tscn`.

**F5 -> Play solo** runs the revised wave. Placement controls and the build timer are unchanged. Both co-op peers need the updated version; the prior exported build has not been rebuilt.

## Checks

The focused batch check verifies exact activation counts/times and separated positions for the four beans at every entrance. The full physics check verifies all 50 routes, build timing, core damage, clear/loss, and restart. Real ENet host/client checks with simulated latency, jitter and packet loss verify placement, phase timing, all 50 moving beans, health, late join/rejoin, clear and restart. A native Godot capture shows the first actual batch.

`tests/crowd_spacing.gd` checks a 12-bean choke with multiple front attackers, continued movement after the barricade breaks, separate bodies without vertical piling, eight single-file enemies filling the front, sides and rear of a relic, delayed damage, stagger interruption, moving out of reach, and corpse collision removal. The 50-bean route check clears attackers at the relic to let the bodies behind them finish their routes. The existing `--wave --impaired` network check also checks crowd spacing on both peers.
