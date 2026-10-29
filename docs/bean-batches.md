# Four-bean batches and shorter ballista range

Current defense playtest overrides the original damage/interval below: **40 damage, 1.6 s interval, 90° total arc**, and **600-HP barricades**. Range remains 18 m; batch pacing and enemy stats are unchanged.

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
