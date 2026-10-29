# Defense balance playtest

Current playtest: ballista **40 damage / 1.6 seconds / 18 m range / 90° total arc**, barricade **600 HP**. Ballista health remains 400; enemies and wave pacing are unchanged. This gives 25 theoretical DPS per ballista and three hits per 120-HP bean. The production-health lane check now expects an unattended single pair to need player help. The previous 60-HP lane-clear result below is historical, not a current balance target.

## Previous starter tuning

The 60-second build phase, one wave of 50 beans, three lanes, placement controls, and shared 12-defense limit are retained.

| Setting | Previous | Starter tuning |
| --- | --- | --- |
| Bean health | 180 | 120: four normal sword hits or two ballista bolts |
| Bean speed | 2.4 m/s | 2.0 m/s |
| Arrival pattern per lane | One every 0.65 s | Four together every 5.6 s |
| Time to deploy the full wave | 10.4 s | 22.4 s |
| Bean damage to player | 12 | 4 |
| Bean damage to core | 15 | 5 |
| Bean damage to defenses | 30 | 10 |
| Bean attack interval | 1.25 s | 1.5 s |
| Core health | 300 | 900 |
| Barricade health | 450 | 900 |
| Ballista health | 200 | 400 |
| Ballista damage | 45 | 60 |
| Ballista firing interval | 1.4 s | 1.2 s |
| Ballista range | 20 m | 18 m |

Player contact damage now has a **0.4-second shared grace window**, controlled by the host. Multiple beans attacking in the same instant apply one hit, rather than adding every hit together. Each enemy still consumes its own attack cooldown. Movement and network prediction continue normally during the grace window. Restarting clears it.

For the next playtest, try a barricade facing the entrance of each lane with a ballista behind it. The basic defense pair should contribute enough for you to move between lanes and fight leaks.

## Checks

`tests/gentler_wave.gd` uses a fixed 60-HP mechanics fixture for the 17-bean mill lane with one barricade and one ballista. The production wave now uses 120 HP, verified by `tests/bean_batches.gd`. That pair killed all 17 in about 23 simulated seconds with no damage to the core. The check also exercises the actual sword hit resolver (two hits to kill), 50 simultaneous contact attempts, grace expiry, and restart cleanup.

The real host/client wave check with latency, jitter and packet loss still covers the 50-enemy wave, placement timing, late joins/rejoins, enemy health, clear and restart. Automated checks establish a safer starting point; the next human playtest will determine how the pressure feels.

## Tune

- **Arena -> Wave test:** enemy health, movement speed, spawn batch size/interval, build duration, wave size, and Player Hit Grace.
- **bean_enemy.tscn root:** player/core/defense damage and attack interval. Arena's Enemy Health setting controls the runtime bean health.
- **barricade.tscn / ballista.tscn roots:** health, shot damage, interval and range.
- **DefenseCore:** maximum health; the default is now 900.

Both co-op players need the updated version. The session compatibility identifier changed; the previous exported executable has not been rebuilt.

The latest pass changes the arrival shape to four per lane every 5.6 seconds and ballista range to 18 m, keeping the average rate and other starter values. The single-pair lane result above describes the earlier 24 m, single-file test. See **docs/bean-batches.md** for the current batch checks.
