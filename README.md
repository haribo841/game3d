# Game3D: Step 2, the slicing arena

A Quake-style arena where two soldiers fight. Every blow is decided by the
combat dice from Step 1, and the 3D scene acts it out: when the dice say a
limb comes off, the blade cuts the low-poly body along a free plane, at the
angle and spot the dice rolled. There is also a "blade mode" where you cut
anything yourself with the mouse.

## How to run it (Windows)

1. Download **Godot 4.7** from https://godotengine.org/download/windows/
   (the normal version, not the ".NET" one). It's a zip with a single program inside.
2. Unzip it anywhere and double-click the Godot program.
3. In the Project Manager, click **Import**, go into this `game3d` folder,
   pick `project.godot`, and confirm. (If you already imported the Step 1
   folder, import this new folder too; it's a separate copy.)
4. The first time, Godot spends a few seconds importing the textures.
5. When the editor opens, press **F5** (or the ▶ Play button, top right).

The game opens on the menu, with two soldiers sparring in the background.

## The menu

| Button | What it does |
|---|---|
| **Watch a duel** | Red against Blue in the arena. The fight is rolled with the Step 1 dice, then acted out in 3D. |
| **Blade mode** | Three standing targets, crates, a barrel and a straw dummy. Drag the mouse to cut through anything. |
| **Combat simulator (text)** | The Step 1 fight-log screen, unchanged (duels, skirmishes, big battles, tuning). |
| **Quit** | Closes the game. |

## Watching a duel

The fight log at the bottom tells you what the dice decided; the arena shows
it. When a limb comes off, the game slows down for a moment so you can see the
cut.

| Control | What it does |
|---|---|
| **Red / Blue** lists | Pick the unit type for each side, or leave "random". |
| **Seed** | The number behind all the dice. The same seed and units always give the same fight. |
| **New fight** (or **N**) | A new seed, a new fight. |
| **Replay** (or **R**) | Plays the same fight again from the start. |
| **Pause** (or **Space**) | Stops and restarts the action. |
| **x½ x1 x2 x4** | Playback speed. |
| **Pixels** | Changes how chunky the pixels are (the retro look). |
| Right mouse drag | Turns the camera around the fighters. |
| Mouse wheel | Zooms in and out. |
| **Menu** (or **Esc**) | Back to the menu. |

When the fight ends, a banner shows who won and each soldier's wounds.
The two cards at the top show blood, pain and lost limbs as the fight goes.

## Blade mode

| Control | What it does |
|---|---|
| Left mouse drag | Draws a line; everything under the line is cut along it, at whatever angle you drew. |
| Right mouse drag | Turns the camera. |
| Mouse wheel | Zooms in and out. |
| **Space** | Slow motion on and off. |
| **R** | New targets. |
| **P** | Pixel size. |
| **Esc** | Back to the menu. |

Pieces can be cut again after they fall, as many times as you like.

## How the dice drive the 3D

The duel is rolled first, tick by tick (1 tick = half a second), exactly like
the text simulator. Then the scene plays the events back:

- An attack starts its swing a moment before the tick when it lands.
- Armour that stops the blow throws sparks; a blow that cuts flesh sprays blood.
- The hit body part decides the flinch (head, body, arm, leg).
- A severed limb is cut along a plane through that limb, tilted by the rolled
  angle, at the rolled spot along the limb. The piece falls with physics and the
  stump keeps bleeding.
- Falling, passing out, dying and dropping a weapon or shield are all acted out.

`docs/COMBAT_RULES.md` has the details (section 8 is about the 3D).

## Changing things

| Want to change | Where |
|---|---|
| Combat rules and numbers | the `data/` folder (see `docs/COMBAT_RULES.md`) |
| Soldier looks: skin, hair, team colours, which armour shows | `fighter/fighter_look.gd` |
| Body proportions and joints | the `JOINTS` and `PARTS` lists at the top of `fighter/fighter_model.gd` |
| Swing, block and fall poses | `fighter/poses.gd` (angles in degrees, one line per pose) |
| Weapon and shield shapes | `fighter/weapon_models.gd` |
| The arena | `arena/arena.gd` |
| Blood and sparks | `fx/effects.gd` |

The pixel textures are made by `tools/make_textures.py`, which cuts the face,
tunic, trousers, boots and hatchet straight out of `art/concept_levy.jpg` and
draws the rest in the same style. You don't need to run it: the finished
textures are already in `art/textures/`. If you ever want to, it needs Python 3
with numpy and Pillow (`python tools/make_textures.py`).

## What's where

```
scenes/    the menu, the duel and blade mode (start here for the 3D)
slicing/   the free-angle mesh slicer
  convex_piece.gd    one solid piece; cutting it in two along any plane
  shape_kit.gd       builds boxes, limbs and prisms with textures
  slice_world.gd     cuts everything under a plane, sorts out what falls off
  slice_piece.gd     a piece in the scene
  slice_link.gd      what holds two pieces together
  chunk.gd           a loose piece that falls and tumbles (physics)
fighter/   the soldiers
  fighter_model.gd   body, joints, animation, severing
  fighter_look.gd    random looks from the soldier's gear
  poses.gd           every pose
  weapon_models.gd   weapons and shields
  fighter.gdshader   colours each soldier from one shared texture
arena/     the arena, torches, camera and the retro pixel filter
fx/        blood, stump bleeding, sparks, blood pools
art/       the concept art and all textures
tools/     the texture generator (optional)
data/      all the combat numbers (from Step 1)
combat/    the rules engine (from Step 1)
ui/        the Step 1 text simulator screen
tests/     automatic checks (optional, see below)
docs/      the rules guide
```

## What's next (Step 3)

Armies: hundreds or thousands of varied soldiers. The ones near the camera get
the full slicing treatment; the rest are cheap low-detail figures whose fights
are settled by the quick tables.

## Automatic checks (optional)

From a terminal in this folder, with Godot on your PATH:

```
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/slicer_tests.gd
godot --headless --path . --script res://tests/scene_smoke.gd
```

They check the combat rules, the slicer (that every cut keeps the volume and
leaves closed, solid pieces), and that duels and blade mode run, including
that every limb the dice cut off really gets cut in 3D.
