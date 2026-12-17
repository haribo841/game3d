# Gear quality, materials and wear (steps 1 and 2)

Dominika's spec "Gradacja ekwipunku w Game3D na przykładzie Dwarf Fortress"
(December 2026) grades every weapon, shield and piece of armour by four
separate things, and lets fights wear gear down. It is rolled out in three
steps:

1. **The Armoury** (done): material and quality are picked separately and
   saved; old designs load as quality Q0 in full condition.
2. **Wear in combat** (done): the detailed dice and the quick tables wear the
   same gear state; the quick tables work out the averaged protection again
   when a part crosses a condition step or is lost. Designs are re-priced.
3. **Workshop and economy** (proposed at the end of this file).

The full comparison of the first 72 configurations (sword, mail shirt,
breastplate; 4 metals x 6 qualities) is in `docs/GEAR_GRADES.txt`, made by
`tests/gear_grades.gd`.

## 1. The four things that grade an item

| | What it is | Where |
|---|---|---|
| **Construction** | the item's parts: a sword is a blade and a hilt, a breastplate is a plate and straps, a shield is a board, a rim and a grip | `data/gear_parts.gd` |
| **Material** | what the metal parts are made of: copper, bronze, iron or steel | `data/material_data.gd` |
| **Quality** | how well it was made, Q0 ordinary to Q5 masterwork | `data/gear_quality.gd` |
| **Condition** | how worn each part is right now, 0-100 %, and how sharp the edge is | stored on the item |

A part's durability (its "points") = the part's base points x the
material's durability x the quality's durability. Blows take points away;
the share left is the part's condition.

## 2. Quality

| | Name | Smith's skill | Durability | Functional bonus | Work time | Trade value |
|---|---|---|---|---|---|---|
| Q0 | ordinary | 0-1 | x1.00 | 0 | x1.00 | B |
| Q1 | solid | 2-3 | x1.05 | +1 pp | x1.10 | floor(1.1 B) + 3 |
| Q2 | fine | 4-5 | x1.10 | +2 pp | x1.20 | floor(1.2 B) + 6 |
| Q3 | superior | 6-7 | x1.18 | +3 pp | x1.35 | floor(1.333 B) + 10 |
| Q4 | exceptional | 8-9 | x1.25 | +4 pp | x1.55 | floor(1.5 B) + 15 |
| Q5 | masterwork | 10 | x1.35 | +5 pp | x1.80 | 2 B + 30 |

The functional bonus is small on purpose and does one thing per kind of item:

- **weapon**: the chance to miss falls by the bonus;
- **armour**: the chance the piece is in the way rises by the bonus, but only
  where it covers at all (95 % can reach 100 %, a spot it doesn't cover stays
  bare);
- **shield**: the chance to block rises by the bonus.

Quality never multiplies cutting force or armour resistance: those come from
the material. Work time and trade value are stored for step 3 and not used yet.

## 3. Materials

| Metal | Edge (weapons) | Armour | Durability | Weight vs steel | Hardness |
|---|---|---|---|---|---|
| copper | 0.65 | 0.6 | x0.70 | x1.14 | 0.6 |
| bronze | 0.80 | 0.75 | x0.90 | x1.05 | 0.75 |
| iron | 0.85 | 0.8 | x1.00 | x1.00 | 0.8 |
| steel | 1.0 | 1.0 | x1.35 | x1.00 | 1.0 |

The edge and armour numbers are the ones the game already had. Hardness is how
hard the metal is on an edge that hits it: a sword dulls faster on steel than
on copper. Wood (0.2), leather (0.15) and cloth (0.08) have hardness too.

**Weight** counts only for handling: how quickly a weapon recovers between
blows (x the square root of its weight factor) and how much armour hinders
dodging. It is not added to the force of a blow, because a heavier head
already hits harder through the material's numbers (the spec's "don't count
mass twice").

### The spec's breastplate example

| Breastplate | Stops cut | Stops thrust | Plate points | A cut of 40 |
|---|---|---|---|---|
| bronze Q5 | 33.75 | 27 | 121.5 | goes through |
| iron Q0 | 36 | 28.8 | 100 | goes through |
| steel Q0 | 45 | 36 | 135 | is stopped |

`tests/gear_tests.gd` checks exactly these numbers.

## 4. Parts and what happens when one is gone

| Part | Items | At 0 % |
|---|---|---|
| edge | blade, axe head, spear head | the weapon breaks (the soldier fights with his fists) |
| head | mace, club | the weapon breaks |
| haft | hilt, grip, haft, shaft | the weapon can't be used |
| cover | mail, plate, padding, leather | that body area is bare; the rest of the piece still works (kept per body area: a torn sleeve leaves the arm bare) |
| strap | breastplate straps, chin strap, laces | the whole piece falls off |
| board | shield board | the shield is broken |
| rim | metal rim (optional, you pick its metal) | the rim comes off; while it holds it takes half of the board's wear |
| grip | shield grip | the shield is dropped |

Condition steps (the same for every part):

| Condition | Works at | The log says |
|---|---|---|
| 70-100 % | 100 % | (nothing: only surface marks) |
| 30-70 % | 85 % | "is dented", "loses rings", "is chipped"... |
| above 0, below 30 % | 60 % | "is badly dented", "is badly torn"... |
| 0 % | lost | "splits open", "snap", "breaks"... |

For armour "works at" scales its resistance and how much blunt force it
softens; for a shield board, the block chance; for a parrying weapon, the
parry chance.

**Sharpness** is kept apart from the blade's points. Cutting and piercing
force x (0.6 + 0.4 x sharpness), so a blunt edge still does 60 %. An edge
dulls on armour, bone, shields and parries, more on harder things, and less
the better its metal and quality. Sharpening brings back the edge; replacing a
part brings back its points (both are for step 3: `Gear.sharpen` and
`Gear.repair` already exist).

## 5. How fights wear gear

**Detailed dice** (the soldiers you watch), every blow:

- each armour layer the blow met loses points at the exact body area: all of
  a stopped cut's force, the share it stopped of one that went through (x1.5,
  it tears), the share of a blunt blow it softened;
- about one blow in seven on a strapped piece also strains its straps;
- the attacker's edge loses points and sharpness for each hard thing it met
  (armour by its metal, bone), and the haft takes a little of every solid hit;
- a blocked blow wears the shield (board, rim, grip) and the attacker's edge;
  a parried one wears both weapons.

**Quick tables** (everyone else): the same rules as an average over the
blow's armour, written to the same points. To save time, one blow in three
does the wear, three times as much (same average). When a part crosses 70 %,
30 % or 0, the soldier's averaged protection is worked out again.

Both write the same item, so a soldier who walks out of the detailed zone
keeps his dents. `tests/gear_tests.gd` fights 120 duels both ways: an iron
breastplate loses about 13 % (detailed) and 16 % (quick) of its chest
points per duel against a knight, and the knight's edge dulls about 4 % both
ways.

**The 3D side**: when the dice break a weapon or a shield, the fighter's
weapon or shield is cut once and the pieces fall (only at LOD0, only an
element of at most 64 triangles, one element per event; otherwise it is just
dropped). A piece whose straps snap falls off whole. A torn spot needs no cut.

**The log** says it in grey: "Bran's steel breastplate is dented at the
chest", "The straps of Bran's steel breastplate snap and the breastplate falls off!". The
battle report and the character sheet list worn gear ("Gear: steel
breastplate: plate damaged (chest 55%)").

## 6. The Armoury and saving

Every slot has a metal list (for metal items) and a quality list Q0-Q5; the
shield also has a rim list (no rim or a metal). "all:" at the top gives
every piece one quality. The info line under the lists shows the quality's
bonus, the weight and the points of each part.

A design saves `weapon_quality`, `shield_rim`, `shield_quality`, and each
armour entry as `[piece, metal, quality]`. Designs saved before this load as
Q0, no rim, in full condition. Bad values are cleaned up (a quality of 9
becomes 5, an unknown rim metal none). Standard shop regiments carry Q0.

## 7. What the numbers say (docs/GEAR_GRADES.txt)

All against the mixed army, 300 quick duels and 100 detailed duels per
configuration, the same opponents and dice for each.

- **Metal matters much more than quality.** A copper sword wins 55 % of the
  quick duels, steel 69 %. Q0 to Q5 adds about 1-4 points: copper 55 -> 59 %,
  steel 69 -> 72 %.
- **Mail quality hardly shows in one fight**: mail already covers almost all
  of what it covers, and quality doesn't add resistance. Its worth is in
  lasting longer.
- **Bronze Q5 vs iron Q0 breastplate**: the same price (85 gold for the
  regiment) and the same quick win share (67 %). Bronze Q5 lets more cuts
  through (16 % vs 12 % of the blows that reach it), iron has more gaps
  (28 % vs 20 %). Steel Q0 costs 90 and lets 2 % through.
- **Series of 10 fights with the same kit**: after nine fights without
  repairs a breastplate is 67 % (iron Q0), 70 % (bronze Q5) or 75 % (steel
  Q0) sound, and the worn kit wins about 5-6 points less than a repaired one
  against the same opponent. Sword edges are 70-76 % sharp by then. Nothing
  broke or fell off in these duels: that takes long battles or many more
  fights without repairs.

So the spec's balance question has a first answer: **a well-made bronze
breastplate is worth about as much as an ordinary iron one** (it is weaker
per blow but covers better and lasts longer), and steel is clearly better.
Bronze Q5 needs a master smith and 1.8 x the work, so whether "more soldiers
in good bronze" beats "fewer in steel" is decided by step 3: what metal and
work cost.

## 8. Prices

The Armoury price is the soldier's worth in a fight, measured as before (300
practice duels, `combat/design_rater.gd`). Saved designs are measured again
by themselves because the rules stamp now includes the quality, condition and
construction tables. Measured again after this change:

- shop prices (`tests/price_units.gd`): five unit types keep their price
  (levies 75, spearmen 90, swordsmen 80, macemen 75, knights 85); axemen and
  cutthroats came out 1-4 % weaker than before and berserkers 4 %, each just
  past a rounding step, so they now cost 5 gold less (axemen 70, cutthroats
  70, berserkers 55);
- the pricing slope (`tests/price_designs.gd`): 0.33, as before; its check
  against real field battles (`-- field`) puts three of six test designs
  within about 10 %, cutthroats with spears and berserkers in mail 15-20 %
  too cheap, copper levies too dear (tables in `docs/COMBAT_RULES.md`,
  section 11);
- every campaign battle can still be won with its gold (`tests/campaign_check.gd`).

Because the price is fighting worth, quality moves it only a little: a
masterwork sword adds 0-5 gold to a regiment, a masterwork mail shirt
nothing. What a masterwork costs to *make* belongs to step 3.

## 9. Speed

Wear costs about 9 % more time in a 1000 v 1000 quick battle (one blow in
three does the wear; a cache keeps each item's maximum points; hit tables
and armour per body area are cached on the soldier).

## 10. Step 3: the workshop and the economy

**Done on 15 December 2026: see `docs/CAMPAIGN_COMPANY.md`** (the company that
keeps its survivors and their kit, and the smithy). Points 1-4 below are in;
point 5, the two prices, is not yet. The proposal as it was:

What the data already holds and step 3 would use: work time and trade value
per quality, the smith's skill per quality, condition per part, sharpness,
`Gear.repair` and `Gear.sharpen`.

1. **The kit stays with the regiment between campaign battles.** Survivors
   keep their gear in its condition (this needs the "survivors carry over"
   campaign idea). Between battles a regiment shows its kit like
   "breastplates 72 %, swords dull".
2. **A smithy screen between battles** with four jobs:
   - *Sharpen*: cheap and quick, brings back edges;
   - *Mend*: puts back points; costs metal and hours by how many points and
     the part's metal and quality;
   - *Replace a part*: straps, a hilt, a grip, a haft (leather and wood, cheap);
   - *Forge new*: a new item of a chosen metal; its quality comes from the
     smith's skill (mostly the level for that skill, sometimes one up or down),
     and it takes the quality's work time.
3. **Smiths** with a skill of 0-10 and a number of working hours between
   battles. Better smiths can be hired for more gold, or get better by working.
4. **Metal stock**: copper cheap and plentiful, bronze needs tin (scarce),
   iron common, steel scarce and dear. Each campaign battle gives some metal as
   loot. This is where "more soldiers in good bronze or fewer in steel"
   becomes a real choice.
5. **Two prices**: the Armoury price stays the fighting worth (what the
   regiment adds to a battle); the cost of making it (metal + hours, by the
   trade value formula) is what you pay. A cheap metal made well can then be
   a bargain, and a masterwork a luxury.

Dominika's answers (15 December 2026): yes, the campaign keeps its survivors
and their kit; yes, metal and smith hours are separate resources; yes,
repairs are done by hand in the smithy. Each battle's pay comes in full.

## 11. Files and tests

| File | What |
|---|---|
| `data/gear_quality.gd` | quality levels, condition steps, sharpness |
| `data/gear_parts.gd` | every item's parts, and the wear numbers (`WEAR`) |
| `data/material_data.gd` | metals: durability, weight, hardness (new), edge and armour |
| `combat/gear.gd` | everything about one item: points, condition, wear, cover, sharpness, weight |
| `combat/combat_resolver.gd` | where blows wear gear (`_wear_detailed`, `_wear_quick`, `_defence_wear`, `_gear_changes`) |
| `scenes/armoury.gd` | the quality and rim lists |
| `tests/gear_tests.gd` | 121 checks: the spec's numbers, old saves, wear, breaking, sharpness, both kinds of fight |
| `tests/gear_grades.gd` | the 72-configuration comparison and the series; `-- write` saves `docs/GEAR_GRADES.txt` (about 2 minutes) |

Numbers worth trying: `WEAR` in `data/gear_parts.gd` (how fast things wear),
`CONDITION` in `data/gear_quality.gd` (the steps), `SHARP_MIN` (how much a blunt
edge still cuts), `QUICK_WEAR_EVERY` in `combat/combat_resolver.gd`.
