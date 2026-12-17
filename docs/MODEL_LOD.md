# The 3D character model and its levels of detail (stage 1)

Dominika's spec "Docelowy model postaci w Game3D" (December 2026) sets how
many triangles every body part, weapon, shield and piece of armour may have at
four levels of detail (LOD0 close up .. LOD3 very far away), when a soldier
switches level, how cuts work, how injuries are remembered and how to test it
all. It is built in stages:

1. **Models and LOD** (this one): the body, the weapons and the armour at
   LOD0-LOD3 by the tables, switching levels in battle, a triangle test,
   screenshots.
2. Injuries and the cutting rules (where a cut may go, how many pieces, the
   wound record that every level shows the same way): done, see
   `docs/INJURIES_3D.md`.
3. Textures: the 1024x512 atlas with its mask, and the 256x256 atlas of cut
   faces and marks: done, see `docs/TEXTURES.md`.
4. Profiling the 1500 v 1500 battle: done, see `docs/PROFILING.md`.

## The numbers

Every solid is the convex hull of its corners, so it always has exactly
2 x corners - 4 triangles (8 corners = a box = 12 triangles, 14 corners = 24,
24 corners = 44). That is how the budgets are hit exactly.

**Body** (per part; arms, hands, legs, feet, eyes and ears count once per side):

| Part | LOD0 | LOD1 | LOD2 |
|---|---|---|---|
| head (skull 44, jaw 12, nose 4, hair or beard 12) | 72 | 40 | 12 |
| eye | 8 | - | - |
| ear | 6 | - | - |
| neck | 20 | 12 | 12 |
| chest | 44 | 24 | 12 |
| belly and hips | 36 | 20 | 12 |
| upper arm | 24 | 16 | 12 |
| forearm | 24 | 16 | 12 |
| hand (palm 16, thumb 12, 4 fingers of 8) | 60 | 16 | 12 |
| thigh | 28 | 16 | 12 |
| shin | 24 | 16 | 12 |
| foot | 24 | 16 | 12 |
| **whole body** | **568** | **288** | **192** |

LOD3 is six boxes (head and neck, body, two arms, two legs): **72**.

**Weapons and shields** (LOD0 / LOD1 / LOD2 / LOD3): dagger 36/20/12/8,
sword 60/36/24/12 (blade 24, guard 12, grip 16, pommel 8), longsword
68/40/24/12, hatchet 42/24/16/12, battle axe 56/32/20/12, great axe
68/40/24/12, mace 56/32/20/12, club 32/20/12/8, war hammer 56/32/20/12, spear
44/24/16/12, pitchfork 72/44/24/12, buckler 48/28/16/12, round shield
64/44/28/16 (board with rim 44, boss and mounts 20), kite shield 52/32/24/12.

**Armour solids** (LOD0 / LOD1, per piece; at LOD2 and LOD3 armour is only the
texture of the body, as before): breastplate 64/32 (cuirass 44 and a skirt of
plates 20), leather cap 24/12, helm 48/24 (with a nose guard close up), great
helm 64/32, leather bracer 12/8, vambrace 20/12, gauntlet 16/8, greave 20/12,
boot 16/8, high boot 28/16 (the boot and a shaft up the shin, added with the
clothes on 15 December 2026, `docs/CLOTHING.md`). Padding, leather jerkins,
mail, coifs, mail leggings and all clothes are textures at every level. The
most armour, 272 / 144 (also with high boots: under greaves they leave out
the shaft, which the greave hides, in the crowd too).

**Hanging cloth** (16 December 2026, `docs/CLOTHING.md`, second batch) is
solids too, on cloth joints that swing: cape 48/32, cloak 68/44, short
skirt, skirt and toga 28/20, long skirt, robe and dress 56/40. Cloth comes on
top of the most armour: the heaviest soldier possible (full plate, a cloak,
a short skirt over a dress) is **1,116 / 616** at LOD0 / LOD1 (LOD2 and LOD3
unchanged, 244 / 100). Dominika decided on 16 December that cloth may go
over the spec's 964 / 512: the limit with hanging cloth is 1,116 / 616, and
cloth always has its solids.

**The test loadouts** (whole soldier):

| Loadout | LOD0 | LOD1 | LOD2 | LOD3 |
|---|---|---|---|---|
| light spearman: spear, leather cap, boots | 668 | 340 | 208 | 84 |
| swordsman: sword, round shield, helm, leather bracers, boots | 796 | 424 | 244 | 100 |
| knight: sword, round shield, great helm, breastplate, vambraces, gauntlets, greaves, boots | **964** | **512** | **244** | **100** |

The knight is the most any soldier can have, and matches the table's limits.

## When a soldier is drawn at which level

What counts is how tall a soldier **standing** at that spot would be on a
screen 720 pixels high (on other screens the same share of the height), even
if he is lying down, so a fall never makes him jump to another level. Each
step has two thresholds, so a soldier right on the border doesn't flicker:

| Level | Switch to it when he reaches | Leave it when he drops below |
|---|---|---|
| LOD0 | 160 px | 132 px |
| LOD1 | 80 px | 68 px |
| LOD2 | 26 px | 21 px |
| LOD3 | below LOD2 | |

At most **16** soldiers are at LOD0 and **64** at LOD1; the soldier you follow
goes first, then the biggest on screen, and the rest get the next level.
With the battle camera (55 degrees) LOD0 starts about 7.7 m away and LOD1
about 15 m away. Soldiers off the screen are never LOD0 or LOD1.

LOD0 soldiers are full fighters, like in the duel: every part can be cut
anywhere, and fingers, eyes, ears, the nose and the jaw are their own solids,
so when the dice take a finger, that finger falls off. LOD1, LOD2 and LOD3 are
the crowd: one mesh per level and stance for everyone, coloured from each
soldier's own texture row. One full fighter is made per update (5 times a
second), about 8 ms each; the shapes are prepared while the battle loads.

## The files

| File | What it is |
|---|---|
| `fighter/body_models.gd` | The body's solids at LOD0 and LOD1 (corners of every part), and the budget table. |
| `fighter/armour_models.gd` | The armour solids, built round the body part they cover so the part never shows through. |
| `fighter/weapon_models.gd` | Weapons and shields at four levels. |
| `fighter/fighter_model.gd` | Builds a fighter at a level (`build(soldier, level)`); LOD2 is the old 16 boxes, LOD3 six boxes. `lose_small()` takes a finger or an eye off. |
| `data/lod_rules.gd` | The thresholds and limits above. |
| `army/crowd_mesh.gd`, `army/crowd_renderer.gd` | The crowd's meshes at LOD1-LOD3 and drawing them. |
| `scenes/battle.gd` | `_update_detail()` works out every soldier's level. |
| `tests/lod_tests.gd` | The triangle test and the other checks below. |
| `tests/shot_lods.gd` | The screenshots. |

In the Armoury, the **LOD** button (or **L**) shows the soldier at each level
with his triangle count.

## The checks

`godot --headless --path . --script res://tests/lod_tests.gd` (add
`-- report` for the triangles of every part) checks, 112 times:

- the body at every level, part by part, and with every hair style;
- every weapon and shield at every level, and the sword's and round shield's parts;
- every armour piece at LOD0 and LOD1, and that it is 0 at LOD2 and LOD3;
- the three loadouts, and the most per level (964 / 512 / 244 / 100);
- that every solid is closed and has at most 64 triangles;
- that armour hides the body under it (no corner of the body pokes out);
- that a lost finger comes off on its own, can't come off twice, and that a
  model made for someone who lost an ear and a thumb earlier has neither;
- the thresholds (coming closer and going away) and the 16 / 64 limits;
- the crowd's meshes at LOD1, LOD2 and LOD3.

`tests/battle_smoke.gd` also checks that a whole battle keeps the limits.
