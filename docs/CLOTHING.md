# Clothes and light armour (first batch from Dwarf Fortress's chart)

Dominika's request (15 December 2026): the Armoury is a prototype, armour
options are still missing and will be added step by step, following
[Dwarf Fortress's Armor page](https://www.dwarffortresswiki.org/index.php/Armor)
and its clothing chart (bodywear, legwear, footwear, handwear, headwear).
She picked this batch first: **clothes and armour worn on the body**. The
second batch, **cloaks, capes, skirts, robes, dresses and togas** (cloth that
hangs and moves), followed the same night: see "Second batch: hanging cloth"
at the end. Masks and veils come in a later batch, and so do more weapons.

## What is new

17 new pieces, 31 in all. Clothes are ordinary armour pieces
(`data/armor_data.gd`): they stop a little, wear out and can be torn, they have
a weight, and the combat log names them ("through the linen shirt and the
linen braies").

| Piece | Made of | Layer | Stops cut / pierce, softens blunt | Covers | Weight |
|---|---|---|---|---|---|
| Linen shirt | cloth | 0 underwear | 1 / 0.5, 2% | chest, upper arms (belly, forearms a little) | 0.3 kg |
| Linen braies | cloth | 0 | 0.5 / 0.3, 1% | hips, thighs | 0.2 kg |
| Loincloth | cloth | 0 | 0.5 / 0.3, 1% | hips | 0.1 kg |
| Wool socks | cloth | 0 | 0.3 / 0.2, 2% | feet | 0.1 kg |
| Trousers | cloth | 1 | 1 / 0.5, 2% | hips, legs | 0.6 kg |
| Hood | cloth | 1 | 1.5 / 1, 5% | head 60%, neck 70% | 0.4 kg |
| Tunic | cloth | 2 | 1.5 / 1, 3% | chest, belly, upper arms | 0.6 kg |
| Leather gloves | leather | 2 | 4 / 3, 10% | hands | 0.2 kg |
| Wool mittens | cloth | 2 | 2 / 1.5, 12% | hands | 0.2 kg |
| Turban | cloth | 2 | 3 / 2, 15% | head 65% | 0.5 kg |
| Leather vest | leather | 3 | 4 / 3, 8% | chest (no sleeves) | 1.0 kg |
| Wool coat | cloth | 3 | 3 / 2, 12% | chest, belly, arms down to the wrist; dodging -1% | 2.0 kg |
| Leather leggings | leather | 4 | 7 / 5, 12% | thighs, shins; dodging -1% | 1.5 kg |
| Mail chausses | metal | 4 | 26 / 14, 10% (steel) | feet, shins; dodging -1% | 4.0 kg |
| Sandals | leather | 6 | 1 / 1, 4% | feet 50% (their straps can snap) | 0.45 kg |
| Leather shoes | leather | 6 | 4 / 3, 10% | feet | 0.8 kg |
| High boots | leather | 6 | 7 / 6, 20% | feet, shins | 2.0 kg |

For comparison: a padded gambeson stops 6 / 5, a mail shirt 26 / 14, a
swordsman's cut is about 25 force. The old "leather boots" are the chart's
low boots.

### Layers

Like Dwarf Fortress's under / over / armour / cover, but with more steps so
that the order is always clear (higher = further out, a blow meets the
outermost piece first):

0 underwear (shirt, braies, loincloth, socks), 1 trousers and hood, 2 tunic,
gloves, mittens, turban, 3 vest and coat, 4 padding (gambeson, leather
leggings, mail chausses), 5 armour (leather jerkin, mail shirt, mail coif,
leather cap, bracers, mail leggings), 6 footwear, 7 plates and helmets.

The old pieces kept their order (old layers 0, 1, 2 are now 4, 5, 7; boots
moved to 6, above mail leggings, so high boots go over them).

### Every soldier now wears real clothes

Every unit type wears a **tunic and trousers** (`UnitTypes.CLOTHES`, a type
can have its own `clothes` list). They used to be painted on; now they are
items, so they are rolled without dice (the same soldiers come out as before)
and look exactly as before (checked on 480 soldiers of all types).

Because they soften every blow a little, battles changed a bit. In
`tests/field_tests.gd` (1000 against 1000) fewer soldiers die and more are
left down: 878 and 679 dead instead of 926 and 773. The hard hitters gain
most, so `tests/price_units.gd` was run again and four regiments went up by
5 gold: **axemen 75, macemen 80, berserkers 60, knights 90** (levies,
spearmen, swordsmen and cutthroats kept their price). `tests/campaign_check.gd`:
every battle can still be won. The Armoury's steepness still fits (0.331
measured, 0.33 in use).

Designs saved before this have no clothes: when they load they get the
tunic and trousers everyone wore (design version 2). Taking them off in the
Armoury sticks.

## The Armoury

The armour lists are now in **tabs by where they are worn**, like the
chart: **Head** (headgear: leather cap, helm, great helm or turban; hood;
coif), **Body** (shirt; tunic; vest or coat; padding; armour; chest plate),
**Arms** (forearms; hands: gloves, mittens or gauntlets), **Legs**
(underwear: loincloth or braies; trousers; leggings: leather or mail;
shins), **Feet** (socks; footwear: sandals, shoes, boots or high boots;
mail chausses). Each tab says how many pieces are worn there ("Body 3").
Weapon and shield stay above the tabs.

## How they look

`FighterLook.LOOKS` says, for every piece, which texture goes on which body
part. Each part shows the outermost piece that covers it at least half and
has a look there; under nothing it shows bare skin (`FighterLook.BARE`). So a
vest shows the tunic's sleeves and skirt, braies leave bare shins, a coat has
long sleeves. Hoods and turbans hide long hair. A hood under a helm: the helm
far away, the hood round the face close up.

36 new texture fields (`tools/make_textures.py`, `clothing_tiles()`): shirt,
vest, coat (with belt and toggles), bare chest, trousers at the hips, braies,
loincloth, sleeves, bare and leather legs, boot shafts, gloves, mittens,
socks, shoes, sandals, mail feet, and hood and turban heads (with and
without a beard). The old 88 fields kept every pixel; to fit, the sheet is
now packed tighter (`pack_tight`): 124 fields fill 94% of the 1024 x 512
sheet. The next batches need room: smaller copies of rarely seen fields, or a
second sheet.

Only **high boots** got their own solids close up: the boot (as the old
boots) and a leather shaft up the shin, inside where greaves go. 28 / 16
triangles per leg at LOD0 / LOD1 (`ArmourModels.BUDGET`). Under greaves the
shaft is left out (the greave hides it), so the most armour a soldier can
wear is still 272 / 144 triangles, as in the spec. All other clothes are
textures at every level, like padding and mail.

## Checks

- `tests/clothing_tests.gd` (343 checks): every piece has numbers, wear
  parts, a slot, a look and atlas fields; layers in the right order;
  ordinary soldiers wear a tunic and trousers and use the same random
  numbers; old designs get their clothes; hoods hide long hair; the tabs;
  high boots under greaves keep the triangle table.
- `tests/shot_clothes.gd`: screenshots of five outfits, back views, LOD1-3
  and a campaign battle (`screenshots/clothes/`).
- All the other suites pass; `texture_tests`, `lod_tests` know the new fields
  and high boots.


# Second batch: hanging cloth

Dominika's choice (15 December 2026, 23:50): "Peleryny, spódnice, szaty":
the things that hang loose and need new 3D shapes: cloak, cape, skirts,
dress, robe, toga. 8 new pieces, 39 in all.

## What is new

| Piece | Layer | Stops cut / pierce, softens blunt | Covers | Weight |
|---|---|---|---|---|
| Dress | 2 (instead of a tunic) | 1.5 / 1, 4% | chest, belly, upper arms, thighs, shins 75%; dodging -1% | 1.2 kg |
| Short skirt | 2.5 (over the tunic, under a coat) | 1.5 / 1, 3% | hips, thighs 50% | 0.4 kg |
| Skirt | 2.5 | 1.5 / 1, 3% | hips, thighs | 0.6 kg |
| Long skirt | 2.5 | 1.5 / 1, 3% | hips, thighs, shins 80%; dodging -0.5% | 0.9 kg |
| Wool robe | 3 (instead of a coat) | 2.5 / 2, 10% | everything from the neck to the shins, long sleeves; dodging -1.5% | 2.5 kg |
| Toga | 3 | 2 / 1.5, 8% | chest, belly, upper arms 60%, thighs 80%; dodging -1% | 3.0 kg |
| Cape | 8 cover (over everything) | 2 / 1.5, 8% | back and shoulders: chest 50%, upper arms 30% | 1.0 kg |
| Wool cloak | 8 cover | 2.5 / 2, 10% | chest 60%, belly 55%, arms, thighs 35%; dodging -1% | 2.5 kg |

All are cloth, so they wear and tear like the other clothes. A cloak or cape
hangs from a leather **clasp** (its own wear part): when the clasp tears off,
the whole thing falls, like armour whose straps break. Layers follow Dwarf
Fortress (dress under, skirts, robe and toga over, cloak and cape cover);
layers may now be halves, so skirts go between the tunic and a coat.

**The Armoury**: the Body tab's "Tunic" row is now "Tunic, dress", "Coat" is
"Coat, robe" (vest, coat, robe or toga), and a new "Cloak" row (cape or
cloak) comes last. The Legs tab has a new "Skirt" row (short, ordinary or
long).

## How they hang and move

They are real solids close up (LOD0) and in the middle distance (LOD1), on
new **cloth joints** (`FighterModel._cloth`) that turn on their own every
frame (`_update_cloth`):

- **Skirts, robes, dresses, togas**: a bell from the waist hangs on the
  "skirt" joint below the hips, which always points at the middle of the
  knees, so it swings as the legs stride. Long ones (long skirt, robe, dress)
  add a second bell from the knees down on a "hem" joint, which points at the
  middle of the ankles. The legs inside are drawn as before but show what is
  under (trousers, bare legs); far away (LOD2, LOD3) the legs are painted with
  the cloth.
- **Cloaks and capes**: a mantle round the shoulders and a panel down the
  back. The cloak's long lower panel hangs on a "cloak" joint at the shoulder
  blades: it hangs straight down whichever way the body leans, swings back a
  little when walking, and **never lets a leg, the seat or the hem of a skirt
  through**: every frame it swings back just far enough that they stay in
  front of it (at most 1.25 rad). Behind a soldier sitting on the ground it
  lies back on the ground instead of going into it; on a soldier lying on
  his face it lies on his seat and thighs (his shins, standing up from the
  knees, go through it rather than hold it up like a board), on his back it
  is under him. A cape is only the mantle and the upper panel.
- **A skirt under a longer one is left out** (a skirt under a robe, a dress
  under a long skirt), close up and in the crowd
  (`ArmourModels.covered_cloth`). Under a shorter one only the bell it covers
  is left out (a skirt over a dress: the dress's bell below the knee stays).
- The hem band of a long piece is painted once, at the very bottom
  (`uv_box`: one texture spread over both bells / both panels).

**Triangles** (LOD0 / LOD1, `ArmourModels.BUDGET`; nothing at LOD2 and
LOD3): cape 48 / 32, cloak 68 / 44, short skirt, skirt and toga 28 / 20, long
skirt, robe and dress 56 / 40. Every solid is closed and under 64 triangles.
The heaviest soldier possible is now a knight in full plate with a cloak and
a short skirt over a dress: **1,116 / 616** (the spec says 964 / 512).
Dominika decided on 16 December to raise the limit for cloth rather than
paint it on soldiers over 964 / 512: at most about 9,100 more triangles in a
battle (16 soldiers close up, 64 in the middle distance).

**In the crowd** (LOD1) every piece is one shared mesh posed on guard, like
the armour. The cloak's lower panel is its own group in the crowd shader
(`CrowdMesh.GROUP_CLOAK`, pivot `pivots["cloak"]`): it swings back as the
legs stride, lies back behind a sitting soldier and folds away on a lying one
(a stiff panel over a body in guard pose looked like a board; the cloak is
still painted on his back). Feet can poke through the hem of a long robe
there while striding (too small to see at that distance).

## How they look

`FighterLook.LOOKS` has the new pieces. A cloak or cape only has a back: far
away the soldier's back shows the cloth and his chest what is under it. A
robe shows the coat's tiles on the body and cloth down the legs; a dress the
tunic's tiles and cloth; a toga a white sash with a coloured border.

5 new texture fields (`hanging_tiles()` in `tools/make_textures.py`): cloth
with folds and a hem band (cloak, robe, dress), a second cloth for skirts,
the toga's white cloth with a border, a lining (the inside of a cloak) and
the toga's chest. 129 fields now fill 97% of the sheet; the old 124 kept
every pixel (they only moved: the packer now tries a few orders and takes
the first that fits). The sheet is nearly full.

## Checks

- `tests/cloth_tests.gd` (135 checks): every piece has numbers, a slot, a
  look, wear parts (a clasp on cloaks and capes) and atlas fields; layers;
  triangles at every level, closed solids; the heaviest of all 144 ways to
  wear cloth over full plate; which skirts are left out (close up and far
  away agree on all 21 pairs); the cloak stays at least 79 mm behind the legs
  and 20 mm behind hems while walking, slashing, chopping, thrusting,
  blocking, dodging and sitting, stays out of the ground when sitting and
  lies on a soldier lying on his face;
  the skirt points at the knees; looks far away and close up; the crowd's
  meshes and its turning cloak panel.
- `tests/shot_cloth.gd`: seven outfits in the Armoury from the front and the
  back, a side view of five walking, swinging, sitting and lying, LOD1-3, the
  shop and a campaign battle (`screenshots/cloth/`).
- All the other suites pass unchanged (`field_tests` census the same: no
  standard regiment wears hanging cloth).
