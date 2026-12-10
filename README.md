# Game3D: Step 1, the combat simulator

This is the first piece of the game: the rules that decide every fight, with a
fight log instead of graphics. Later steps put 3D soldiers on top of these
exact rules.

## How to run it (Windows)

1. Download **Godot 4.7** from https://godotengine.org/download/windows/
   (the normal version, not the ".NET" one). It's a zip with a single program inside.
2. Unzip it anywhere and double-click the Godot program.
3. In the Project Manager, click **Import**, open the repository folder,
   pick `project.godot`, and confirm.
4. When the editor opens, press **F5** (or the ▶ Play button, top right).

A window opens with buttons along the top:

| Button | What it does |
|---|---|
| **Duel** | One Red soldier against one Blue soldier, blow by blow. |
| **Skirmish 5 v 5** | Five against five, every blow simulated in full. |
| **Watched battle 100 v 100** | A battle line of 20 per side with reserves behind. A "camera" follows 3 soldiers per side with the full simulation; everyone else is resolved off-screen with the quick tables. |
| **Big battle 1000 v 1000** | Everything off-screen. Shows how cheap the quick tables are (about 2 seconds for 2000 soldiers). |
| **Tuning report** | Hundreds of duels per matchup: who wins, how long fights last, how often limbs come off. |
| **Calibrate quick tables** | Re-measures the off-screen tables after you change the rules (see below). |
| **Copy log** | Copies the log so you can paste it somewhere. |

Pick a unit type for Red and Blue, or leave them on "mixed army". The **seed**
number decides all the dice: the same seed always gives the same fight, so you
can share or replay an interesting one.

## Changing the rules

Every number lives in the `data/` folder, with comments explaining it:

| File | What's in it |
|---|---|
| `data/body_data.gd` | Body parts, tissue layers (skin, fat, muscle, bone), organs, arteries |
| `data/weapon_data.gd` | Weapons, their attacks (cut, thrust, blunt) and how hard they hit |
| `data/armor_data.gd` | Armour pieces, what they cover, gaps, shields |
| `data/material_data.gd` | Steel, iron, bronze, copper, wood |
| `data/unit_types.gd` | Soldier templates (levy, spearman, knight...) and army mixes |
| `data/quick_tables.gd` | The off-screen dice tables |

Try a change, press Play, then press **Tuning report** to see the effect.
If you change how fights work (weapons, armour, the body), press
**Calibrate quick tables** afterwards and paste its output into
`data/quick_tables.gd`, so off-screen fights keep matching on-screen ones.

The big tuning knobs (overall force of blows, bleeding from arteries, and so
on) are at the top of `combat/combat_resolver.gd`.

`docs/COMBAT_RULES.md` explains the whole system in plain words.

## What's where

```
data/      all the numbers (start here)
combat/    the rules engine
  soldier.gd           one fighter and every wound they have
  combat_resolver.gd   what happens when someone attacks (detailed and quick)
  battle.gd            runs a fight tick by tick (1 tick = half a second)
  narrator.gd          turns events into fight-log sentences
  combat_event.gd      one thing that happened; the 3D scene will read these
  unit_factory.gd      rolls unique soldiers from the templates
  battle_report.gd     rosters, aftermath and battle summaries
  tuning.gd            the tuning report and the calibration tool
ui/        the test screen
tests/     automatic checks (optional, see below)
docs/      the rules guide
```

## How Step 2 connects

Every blow becomes a `CombatEvent` with the attacker, defender, body part,
what the armour did, which tissues were cut, and, when a limb comes off, a
`cut` angle and position along the limb. The 3D slicing scene will read those
events and act them out, so the dice stay in charge and the graphics follow.

## Automatic checks (optional)

From a terminal in this folder, with Godot on your PATH:

```
godot --headless --path . --script res://tests/run_tests.gd
```

It checks that the same seed gives the same fight, runs 500 random duels and
two big battles, and prints the tuning report.
