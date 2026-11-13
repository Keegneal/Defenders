# Blood relic: Knight + Blood kit and the Blood Trial

Every Knight is attuned to Blood in solo and co-op (the home screen shows the choice; other relics are locked). The core idea: **the Knight creates Blood Essence by fighting, then spends it to reinforce the lane.**

## Blood Trial (prototype scenario)

Choose **BLOOD TRIAL** under *Choose a mode* on the home screen (it is the default), then **Play solo** or host a party. **FULL SIEGE** keeps the original five-wave, three-lane run with stackable Awakenings.

- Chapel's End with **two enemy entrances** (Mill and Orchard lanes; the Village road is unused) and one relic to defend.
- **Three waves** of **30, 50 and 80 skeletons** solo, arriving in **surges** split across both lanes (10, 14 and 18 enemies a surge, 15 s apart) instead of a trickle. Co-op adds the usual extra-player share, capped by the 110-enemy pool. A **40-second build phase** comes before each wave; the host can press **G** to start early.
- **Defenses cost Essence.** A barricade costs **15** and a ballista **30**, paid from your own Essence, the same pool as Blood Oath and Blood Tide. Each player starts the run with **60**. Every later build phase lifts a balance below **30** up to 30; a higher balance is kept. Reclaiming your own defense during the build phase refunds exactly what you paid. A defense destroyed in combat refunds nothing. The 12-defense team limit is unchanged.
- After waves 1 and 2, each player picks **one of three Blood upgrades**. Upgrades last for the run and can't be taken twice.
- Banners announce each build phase, wave start, wave clear and the result.

Trial numbers are the `Blood Trial` exports on the Arena node in `scenes/main.tscn` (`scripts/arena.gd`).

## Kit

| Input | Ability | Effect |
| --- | --- | --- |
| — | **Blood Mark** (passive) | Sword hits inflict Bleed. A bleeding enemy that dies drops an **Essence mote**; walk near it to collect Essence (+5 in the Blood Trial, +10 in the full siege; max 100). |
| Right mouse | **Crimson Sweep** | Wide sweep in front of the Knight. 35 damage, **×1.75 to bleeding enemies**, then bleeds and knocks back everything it hit. 6 s cooldown. |
| E | **Blood Oath** | Spend **30 Essence** to bind the nearest defense within 6 m for 12 s. |
| Shift | **Sanguine Charge** | Dash about 9 m through enemies, dealing 45 damage and hurling them about 5 m aside, then **slam** on landing: 25 damage and a blast within 3.2 m. The camera widens during the dash and shakes on the slam. 8 s cooldown. |
| R | **Blood Tide** (ultimate) | Needs **50+ Essence and spends it all**. For 6–12 s (longer with more Essence) the Knight deals +50% damage, and every defense within 12 m is empowered: ballistas reload twice as fast, barricades heal 25% and take half damage. |

Q is still the Knight's shockwave and left mouse the sword combo. **H** shows the controls panel (it opens by itself during the first build phase).

All abilities except the passive work only during combat. Essence carries between waves of a run; motes, oaths and Tide end with each wave. In the Blood Trial, building and abilities draw from the same Essence, so spending it on defenses now leaves less for Oath or Tide during the wave.

During the build phase the Essence orb sits beside the build panel. Selecting a defense shows a pale band for the Essence it would spend, and its cost appears on its slot; a defense you can't afford is dimmed, and trying to place it says how much you need.

### Wave stats

At the end of every wave the host prints a `[wave-stats]` line and appends it to `user://wave_stats.jsonl`. It records kills and damage by source (knight, bleed, ballista, trap), the share done by defenses, damage to the relic, clear time, defenses built and standing, Essence granted, earned and spent (build, refund, oath, tide), and the snapshot size and physics time during the wave.

### Blood Oath on defenses

- **Barricade:** hits from **bleeding** attackers heal it by 15 instead of damaging it.
- **Ballista:** its bolts inflict Bleed, counted as the oath-giver's wound.

## Blood Trial upgrades

Data lives in `scripts/cards/card_catalog.gd` (cards with a `side`); effects are in `scripts/relics/blood_relic.gd`.

| Upgrade | Side | Affects | Effect |
| --- | --- | --- | --- |
| Barbed Bolts | Defense | Ballista | Your ballistas' bolts always apply Bleed. |
| Sanguine Barrier | Defense | Barricade | A bleeding enemy dying within 6 m of your barricade heals it by 25 (green pulse). |
| Oathkeeper | Defense | Blood Oath | Blood Oath binds every defense within 6 m. |
| Red Harvest | Knight | Crimson Sweep | Each enemy hit spreads Bleed to up to 2 more enemies within 3 m. |
| Blood Echo | Knight | Blood Mark | Bleeding enemies burst on death: 15 damage and Bleed within 2.5 m. Bursts chain. |
| Crimson Wake | Knight | Sanguine Charge | Charge applies Bleed; each already-bleeding enemy you pass cuts its cooldown by 1.5 s. |

### Combination payoff: Blood Covenant

Own **one Knight upgrade and one Defense upgrade** and the **Blood Covenant** forms:

- Your defenses deal **+75%** (instead of +25%) to bleeding enemies.
- Bleeding enemies killed by your defenses drop a **second Essence mote** (orange pulse).
- Your defenses show **◆ COVENANT** on their nameplate and a faint red glow; the HUD and the upgrade screen show the Covenant's progress, and the card that would complete it is marked.

The loop it rewards: the Knight's upgrade spreads Bleed, the defenses cash those wounds in for damage and Essence, and the Essence fuels Oath and Tide.

## HUD

The **Blood** panel (bottom right) shows the Essence meter with a tick at the Blood Tide threshold, the four ability cooldowns, your upgrades and the Covenant status. Bleeding enemies have a red ring and the target readout says BLEED.

## Co-op and authority

The host owns wounds, motes, Essence, cooldowns, oaths, Tide and every upgrade effect. It also checks a player can afford each defense alongside the other placement checks, charges only once the defense is placed, and refunds reclaims to the owner; rejected and replayed requests spend nothing. Sanguine Charge is part of the predicted movement command (like jumping), so clients dash immediately and the host resolves its hits. The host's mode choice applies to the party. The protocol is `defenders-blood-trial-2`; every player needs this revision.

## Placeholders and limits

- Effects are simple meshes: rings, a crescent, capsule afterimages and spheres. There is no new art, audio or animation; Sanguine Charge uses a sped-up run cycle.
- The trial reuses Chapel's End and leaves its Village road unused instead of building a new two-entrance map.
- Internal names still say `harvest` for Crimson Sweep and `blood` for Essence.

## Full siege Awakenings

The original stackable cards still drive the full siege: Deep Wounds (+2 bleed per second), Crimson Bolts (+15 points ballista bonus) and Bleeding Shockwave (formerly "Blood Tide": shockwave inflicts bleed).
