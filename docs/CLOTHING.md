# Clothes and light armour (first batch from Dwarf Fortress's chart)

Dominika's request (15 December 2026): the Armoury is a prototype, armour
options are still missing and will be added step by step, following
[Dwarf Fortress's Armor page](https://www.dwarffortresswiki.org/index.php/Armor)
and its clothing chart (bodywear, legwear, footwear, handwear, headwear).
She picked this batch first: **clothes and armour worn on the body**. Cloaks,
capes, skirts, robes, dresses and togas (they need cloth that hangs and moves),
masks and veils come in a later batch, and so do more weapons.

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
