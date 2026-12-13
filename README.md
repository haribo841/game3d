# Game3D: the autobattler demo (Step 4)

A small autobattler with Quake-style graphics. You get gold, buy regiments of
soldiers, place them on your side of a field and press **Fight**. Then you
watch: every blow is decided by Dwarf Fortress-style combat dice (body part,
armour layers, tissue, organs, cut limbs), and the soldiers near the camera are
drawn in full 3D, so when the dice say a limb comes off, the blade cuts it
along a free plane at the rolled angle. Win to open the next battle, lose and
try another army.

The earlier steps are still in the menu: the quick battle (any two armies of
up to 1500 a side), the duel arena, blade mode and the text combat simulator.

## How to play (Windows)

1. Unzip **Game3D-windows.zip** anywhere (right-click it, **Extract All...**).
2. Double-click **Game3D.exe**.
3. The first time, Windows may show a blue box saying *"Windows protected your
   PC"*. That's because the game isn't signed by a known company. Click
   **More info**, then **Run anyway**. It only asks once.

That's all: no installer, no Godot needed. Press **F11** (or Alt+Enter) to
switch between a window and full screen.

Your campaign progress and your last army for each battle are saved by
themselves in `%APPDATA%\Game3D\campaign.cfg` (paste `%APPDATA%\Game3D`
into the address bar of a File Explorer window to find it). Delete that file,
or press **Start over** in the campaign, to begin again.

The game needs a graphics card that does OpenGL 3.3, which almost every PC
from the last ten years has.

## How to open the project in Godot (to change things)

1. Download **Godot 4.7** from https://godotengine.org/download/windows/
   (the normal version, not the ".NET" one). It's a zip with a single program inside.
2. Unzip it anywhere and double-click the Godot program.
3. In the Project Manager, click **Import**, go into this `game3d` folder,
   pick `project.godot`, and confirm. (If you already imported an earlier
   step, import this new folder too; it's a separate copy.)
4. The first time, Godot spends a few seconds importing the textures.
5. When the editor opens, press **F5** (or the ▶ Play button, top right).

### Making the .exe yourself

1. In the Godot editor: **Editor** menu, **Manage Export Templates...**,
   **Download and Install** (about 1 GB, only once).
2. **Project** menu, **Export...**. The **Windows Desktop** preset is already
   set up (one .exe with everything inside, with the game's icon).
3. Click **Export Project...**, untick **Export With Debug**, pick a folder,
   and save as `Game3D.exe`.

## The menu

| Button | What it does |
|---|---|
| **Campaign** | The autobattler: eight battles, each with its own enemy army and gold to spend. |
| **Quick battle** | Two armies of 500 clash on a field (you can pick other sizes and units). |
| **Watch a duel** | Red against Blue in the arena. The fight is rolled with the Step 1 dice, then acted out in 3D. |
| **Blade mode** | Three standing targets, crates, a barrel and a straw dummy. Drag the mouse to cut through anything. |
| **Combat simulator (text)** | The Step 1 fight-log screen, unchanged (duels, skirmishes, big battles, tuning). |
| **Quit** | Closes the game. |

## The campaign

The campaign opens on the list of battles. Only the first is open at the
start; win a battle to open the next one. The medal next to each battle is
the best you've done: **bronze** for a win, **silver** if more than 35% of
your soldiers were still standing at the end, **gold** for more than 60%.

### Planning your army

You see the field from above: the enemy army stands on the far side (its
regiments are labelled in blue), and the yellow box near you is where your
army may stand.

1. On the left is the shop with your gold. Click a unit, for example
   **Spearmen (20)**. Each click buys a whole regiment (20 spearmen here).
2. Move the mouse over the yellow box: a green rectangle shows where the
   regiment would stand (red means it doesn't fit there or you can't afford it).
3. Click to place it. You keep holding the same unit, so you can click again
   to place another; right-click (or Esc) to stop.
4. Click a regiment that is already placed to pick it up and move it.
   Right-click it to send it home: you get its gold back.
5. When you're happy, press **Fight!** (or Enter).

| Unit | Regiment | Gold | Good to know |
|---|---|---|---|
| Levies | 30 | 75 | Cheap and many, but untrained. |
| Spearmen | 20 | 90 | Long reach: they strike first. |
| Swordsmen | 20 | 80 | Mail and shields; the all-rounders. |
| Axemen | 20 | 75 | Strong, light armour; axes cut limbs off. |
| Macemen | 20 | 75 | Maces and hammers get through armour. |
| Cutthroats | 20 | 70 | Quick and hard to hit, hardly any armour. |
| Berserkers | 15 | 60 | Huge and fearless, no armour. |
| Knights | 10 | 95 | Steel from head to toe, the best fighters, few. |

The prices were measured, not guessed: a test lets every unit type fight the
same mixed army and counts how many it takes to win (64 knights, 148
swordsmen or 234 levies), so a regiment's price matches how much it helps.
Some units still do better against some enemies (try macemen against the
knights of battle 7).

### Watching

The battle is the same as the quick battle below (same camera keys). Your
army is Red. **Change army** takes you back to planning at any time, **Watch
again** replays the same battle. When it's over, a box tells you who won, the
medal, and your losses, with **Next battle**, **Change army**, **Watch again**
and **All battles**.

Each new try rolls new dice, so the same army can win one time and lose the
next if the fight is close. Where you look matters a little too: soldiers in
the detail zone get the detailed dice instead of the quick tables.

## The quick battle

The battle starts as soon as the scene opens: Red at the front, Blue across
the field. The regiments march towards each other, charge when they are about
11 metres apart, and then every soldier picks an opponent and fights. The
yellow ring on the ground shows the "detail zone": up to 16 soldiers inside it
are drawn in full, and the fight log at the bottom left tells you what the
dice decided for them.

| Control | What it does |
|---|---|
| **W A S D** or arrow keys | Move the camera over the field. |
| **Q / E** | Turn the camera. |
| Right mouse drag | Look around (turn and tilt). |
| Middle mouse drag | Move the camera. |
| Mouse wheel | Zoom in and out. Zoom in close for the full-detail fighters (the ring disappears when you are too far away). |
| Left click on a soldier | Follow him. A card at the top left shows his name, gear and wounds. Click the ground or press **Esc** to stop. |
| **Auto camera** (or **C**) | The camera flies to where the fighting is thickest or where a limb just came off, and slowly circles it. |
| **Pause** (or **Space**) | Stops and restarts the battle. |
| **x½ x1 x2 x4** | Battle speed. |
| **Pixels** (or **P**) | How chunky the pixels are. |
| **New battle...** | Pick the size and the units of each army and the seed, then press **Start battle**. |
| **Replay** (or **R**) | The same battle again from the start. |
| **N** | A new random battle with the same armies. |
| **Menu** (or **Esc**) | Back to the menu. |

Along the top: how many soldiers of each side are still fighting, the battle
clock, and below that how many are down (wounded on the ground) or dead, how
many limbs were cut off, and how many soldiers are in full detail right now.
When one side has nobody left fighting, a banner shows the winner, the
losses, and the three soldiers with the most kills.

Army sizes go from 50 to 1500 a side. 300 a side should run on any PC; 1000
or more a side is a big battle and wants a recent processor. The "mixed army"
choices use the shares in `data/unit_types.gd` (levies and spearmen are most
common, knights and berserkers rare); the other choices fill a whole army with
one unit type.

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

In the battle it works the same way, one quarter second at a time: the army
simulation runs a step ahead of what you see, and every blow it rolls is acted
out a moment later, by a full fighter inside the detail zone or by a crowd
figure outside it (crowd figures swing, fall, sit, lose limbs and drop their
weapons too, just more simply).

`docs/COMBAT_RULES.md` has the details (section 8 is about the duel in 3D,
section 9 about armies).

## Changing things

| Want to change | Where |
|---|---|
| Unit prices, regiment sizes, the campaign battles, their gold and enemy armies | `data/campaign.gd` (then run `tests/campaign_check.gd` to see if every battle can still be won) |
| Medal limits, what the campaign screens say | `scenes/campaign.gd` |
| Combat rules and numbers | the `data/` folder (see `docs/COMBAT_RULES.md`) |
| Soldier looks: skin, hair, team colours, which armour shows | `fighter/fighter_look.gd` |
| Body proportions and joints | the `JOINTS` and `PARTS` lists at the top of `fighter/fighter_model.gd` |
| Swing, block and fall poses | `fighter/poses.gd` (angles in degrees, one line per pose) |
| Weapon and shield shapes | `fighter/weapon_models.gd` |
| The arena | `arena/arena.gd` |
| Army sizes and unit choices in the battle menu | `SIZES` and `MIXES` at the top of `scenes/battle.gd` |
| The mixed armies | `ARMY_MIXES` at the bottom of `data/unit_types.gd` |
| How regiments line up, march and charge; walking speed; fighting distance | the numbers at the top of `combat/field_battle.gd` |
| Size of the detail zone and how many soldiers get full detail | `DETAIL_RADIUS` and `DETAIL_MAX` at the top of `scenes/battle.gd` |
| The field, trees, rocks, hills, sky and fog | `army/battlefield.gd` |
| Blood and sparks | `fx/effects.gd` |

The pixel textures are made by `tools/make_textures.py`, which cuts the face,
tunic, trousers, boots and hatchet straight out of `art/concept_levy.jpg` and
draws the rest in the same style. You don't need to run it: the finished
textures are already in `art/textures/`. If you ever want to, it needs Python 3
with numpy and Pillow (`python tools/make_textures.py`).

## What's where

```
scenes/    the menu, the campaign, the battle, the duel and blade mode (start here)
  campaign.gd        planning, fighting and results (builds on battle.gd)
army/      drawing whole armies
  crowd_renderer.gd  draws every soldier outside the detail zone in a few draw calls
  crowd_mesh.gd      the low-detail soldier meshes, made from the full fighters
  crowd.gdshader     moves and animates the crowd on the graphics card
  battlefield.gd     the field, trees, rocks, hills, banners, light and fog
  ground.gdshader    grass and trampled earth
  rts_camera.gd      the battle camera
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
data/      all the combat numbers (from Step 1) and the campaign (campaign.gd)
combat/    the rules engine (from Step 1); field_battle.gd moves the armies
ui/        the Step 1 text simulator screen, and the F11 full-screen key
export_presets.cfg  the Windows .exe settings (and a Linux build used for tests)
icon.png, icon.ico  the game icon (made by tools/make_icon.py)
tests/     automatic checks (optional, see below)
docs/      the rules guide
```

## Ideas for later

- Morale: today nobody runs away, so most of the losing side dies. Regiments
  that break and flee would make battles shorter and less bloody, and give
  generals something to plan for.
- Orders before the battle: hold, flank, wait for the others.
- Archers and horsemen.
- A campaign where survivors carry over to the next battle and earn gold.

## Automatic checks (optional)

From a terminal in this folder, with Godot on your PATH:

```
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/slicer_tests.gd
godot --headless --path . --script res://tests/scene_smoke.gd
godot --headless --path . --script res://tests/field_tests.gd
godot --headless --path . --script res://tests/battle_smoke.gd
godot --headless --path . --script res://tests/campaign_smoke.gd
godot --headless --path . --script res://tests/campaign_check.gd
godot --headless --path . --script res://tests/price_units.gd
```

They check the combat rules, the slicer (that every cut keeps the volume and
leaves closed, solid pieces), that duels and blade mode run, that the army
simulation gives the same battle every time for the same seed (and how fast it
runs with 1000 a side), and that a whole battle plays to the end, including
that every limb the dice cut off a full-detail soldier really gets cut in 3D,
that the campaign can be played through (placing by clicks, fighting,
results, unlocking), that every campaign battle can be won with its gold
(`campaign_check`, a few minutes), and what each unit is worth (`price_units`,
about ten minutes).

An exported game can't run those scripts, so it has a built-in check instead:
start an exported build with `-- --selftest` and it plays a campaign battle
and a duel and quits with exit code 0 if all went well (only builds that
include the `tests` folder have it; the Windows .exe doesn't).
