# Combat rules

The game has two layers:

- **The rules layer** decides what happens, with dice and tables. It runs for
  every soldier and never needs graphics.
- **The visual layer** (Step 2 onward) only acts out what the rules decided,
  and only near the camera.

Fights near the camera use the **detailed simulation**. Fights off-screen use
the **quick tables**. Both change the same soldier, so a soldier who lost a
hand off-screen is still missing it when the camera arrives.

Time moves in ticks. One tick is half a second.

---

## 1. One blow, step by step (detailed simulation)

### Choosing the attack
Each weapon has a few attacks, for example a sword can slash (edge), stab
(pierce) or strike with the pommel (blunt). One is picked at random by its
`chance`. Skilled fighters facing metal armour prefer thrusts and blunt blows,
because cuts glance off metal.

A soldier who has lost the use of their weapon arm drops the weapon and fights
on with punches, kicks and, if it comes to that, bites.

### Defence rolls
In order, any one of these stops the blow:

1. **Miss**: the attacker simply misses (rarer for skilled attackers).
2. **Block**: needs a shield and a working shield arm. Shield skill helps.
3. **Parry**: needs a usable weapon. Weapon skill helps.
4. **Dodge**: dodge skill and agility help, heavy armour hurts.

A better attacker makes every defence less likely. Someone lying on the
ground defends badly, and someone unconscious can't defend at all.

### Where it lands
First one of the 16 body **areas** is picked by its `hit_weight` (the upper
body is hit most, hands and feet least). Skilled fighters sometimes **aim**:
they pick the less protected of two spots and find armour gaps more easily.
Armour covers areas. Then the blow lands on a real part of the body inside
that area, picked by size: in the hand area that may be the palm, the thumb or
one of the fingers; in the head area the face, an eye, an ear, the nose or the
jaw. The full body has 79 parts (see `docs/BODY_MODEL.md` and
`data/human_anatomy.gd`).

### How hard
`force = base force × strength × √weapon weight × attack power × skill bonus
× dice (75% to 125%) × material`

Two-handed weapons get a bonus. Steel holds the best edge; wood is poor for
cutting but still fine for clubbing.

### Armour
Pieces are tested from the outside in (breastplate, then mail, then padding,
then the clothes: coat, tunic, shirt). Each piece only covers some parts,
and has **gaps** (`covers` below 1.0). Clothes are armour pieces too, with
small numbers (a tunic stops 1.5 cutting force); their layers follow Dwarf
Fortress's (see `docs/CLOTHING.md`).

- **Cuts and thrusts**: if the force is bigger than the piece's `cut` or
  `pierce` value, the blow goes through and loses that much force.
  Otherwise it is **stopped**, but part of it still lands as a blunt thump.
- **Blunt blows**: each piece soaks up a share (`blunt_absorb`). The rest
  goes through. This is why maces and hammers beat mail.

Mail is great against cuts, weaker against thrusts. Plate is strong against
everything except heavy blunt blows.

### Flesh and bone
Every part has its own tissue layers from the outside in, for example the
forearm: skin, fat, muscle, tendons, nerves, blood vessels, bone. A layer cut
all the way through loses most of its condition; one only cut into loses part
of it. Nerves and vessels are thin, so a blade crossing those layers only
sometimes really hits them.

- **Edges** cut layer by layer. Each layer costs `thickness × cut_resist`.
  If the force runs out inside the bone, the bone may crack.
- **Points** need about half the force for flesh, but bone stops them as well
  as it stops edges. Thrusts are how you reach organs.
- **Blunt** force is soaked up by the soft layers, then tested against the
  bone: enough force cracks it, a lot more shatters it.

### Organs
A blow that gets through all the layers of a part with something inside it
goes on into one of those parts (picked by size): under the chest muscles are
the ribs, then the lungs and the heart; in the belly the guts, liver, stomach,
spleen, kidneys and the lower spine; under the skull the brain. Through an
eye, a blade reaches the brain.

- Heart or brain pierced: dead on the spot.
- Lung, liver, guts: heavy bleeding and pain.
- Spine (lower body): the legs stop working.
- A blunt blow to the head can knock someone out cold for 5 to 20 seconds,
  or crush the skull.
- A cracked spine in the neck paralyses; a shattered one kills.

### Cutting limbs off
If an edge cuts through **every** layer of a part that can come off (an arm,
leg, hand, foot, finger, toe, ear, the nose or the neck), the part comes off,
with everything that hangs from it (lose the forearm and the hand and fingers
go too). To take the head off, the blade must also cut through the spine in
the neck. Cutting someone in two at the waist needs an enormous blow.
Losing a finger or an ear doesn't count as a lost limb in the 3D (the 16-part
model keeps its hand), but the body has lost it for good: see the character
sheet.

What a lost or hurt part does comes from the body model: a soldier drops the
weapon when the power grip or the arm movement of the weapon hand falls under
the minimum (`requires` in `data/human_anatomy.gd`), falls when a leg can't
bear weight, and fights worse with a hurt weapon hand (skill goes down by
(1 - what the body can still do) x `INJURY_SKILL` in `combat/soldier.gd`).

Each cut records a **slice angle** and **position along the limb**. The 3D
slicer cuts the body at exactly that angle and place (see section 8).

---

## 2. What wounds do

- **Bleeding**: cuts bleed and slowly clot (about half the bleeding stops
  every 35 seconds). Arteries, stumps and organs bleed and never clot.
  Cutting through the muscle at the neck, upper arm or thigh opens an artery
  40% of the time. At 35% blood left a soldier faints; at 15% they die.
- **Pain** adds up with every wound. It lowers all skills, and past the
  soldier's limit (higher for tough soldiers) they pass out.
- **Limbs**: an arm or leg stops working if any of its parts is cut off, has a
  broken bone, or has its muscle cut through. A useless weapon arm drops the
  weapon, a useless shield arm drops the shield, and a useless leg puts the
  soldier on the ground (where they still fight, badly).
- **Finishing blows**: when an enemy goes down, the attacker may strike once
  more before moving on. How likely depends on the unit type's `ruthless`
  value (berserkers almost always, levies rarely).

---

## 3. Off-screen fights (quick tables)

Off-screen blows use the **same** miss, block, parry and dodge rolls. Only the
wound itself is different: instead of armour layers and tissues, it is one roll
on a table.

1. Work out the **margin**: the force of an average blow with this attack,
   minus the defender's average armour against that kind of attack
   (for blunt blows: how much force gets through).
2. Find the row for that margin in the table for **cuts**, **thrusts** or
   **blunt blows**.
3. Roll: nothing, light, serious, maimed (limb off), down (knocked out) or
   killed.
4. Apply it to the real body: a serious wound breaks a bone or cuts a muscle
   through, so limbs stop working just like in a detailed fight. Pain and
   bleeding come from the average wound of that kind. Off-screen only the
   body area is known, so the wound is written on that area's main part (the
   forearm, not the index finger) and marked "region" in the body's history.

Nobody invents these numbers by hand. **Calibrate quick tables** runs 4000
detailed duels, measures what really happens at each margin, and prints new
tables. With the current numbers, both systems agree on who wins to within a
few percent on most matchups (see the Tuning report).

---

## 4. Battles

- Each soldier attacks again once their weapon recovers (`speed` in ticks;
  daggers are fastest, great axes slowest). Agility speeds this up.
- Longer weapons (spears) strike first when a fight starts.
- Soldiers pick the nearby enemy with the fewest attackers.
- **The line**: in big battles only a set number per side (`frontage`) fight at
  once. The rest wait in reserve and step up when someone falls.
- **The camera**: in the watched battle, 3 soldiers per side are "on camera"
  and get the detailed simulation. When that fight is over, the camera moves
  to another spot in the line. Anyone fighting someone on camera is also shown
  in detail.

---

## 5. Unit types

| Type | Weapon | Armour | Notes |
|---|---|---|---|
| Levy | spear, club, hatchet or pitchfork | little or none | cheap, unskilled |
| Spearman | spear and shield | padding, cap or helm | strikes first |
| Swordsman | sword and shield | padding, mail, helm | all-rounder |
| Axeman | battle axe (+shield) or great axe | mixed | takes limbs off |
| Maceman | mace or war hammer, shield | mail, helm | breaks bones through armour |
| Knight | longsword, sword, mace or hammer | full mail, often plate | elite, rare |
| Berserker | great axe | almost none | very strong, ruthless |
| Cutthroat | dagger, buckler | leather | very quick, finds gaps |

Every soldier is rolled from the template: stats, skills, weapon, materials
and armour pieces all vary, so no two are the same.

---

## 6. Current balance (100 duels each)

Measured with the full body model (December 2026). The quick tables were
calibrated again for it; "quick" is the same duels with the quick tables.

| Red vs Blue | Red wins | Red wins (quick) | Avg length | A limb comes off |
|---|---|---|---|---|
| levy vs levy | 52% | 53% | 14 s | 0% |
| spearman vs levy | 86% | 88% | 7 s | 0% |
| swordsman vs spearman | 48% | 45% | 11 s | 6% |
| swordsman vs axeman | 66% | 62% | 13 s | 31% |
| maceman vs swordsman | 50% | 52% | 15 s | 5% |
| knight vs swordsman | 87% | 89% | 13 s | 18% |
| knight vs berserker | 81% | 87% | 10 s | 51% |
| cutthroat vs swordsman | 44% | 42% | 12 s | 6% |
| berserker vs axeman | 51% | 54% | 10 s | 73% |

---

## 7. Knobs worth trying

| Want | Change |
|---|---|
| Longer fights | lower `BASE_FORCE` in `combat/combat_resolver.gd`, or raise the defence chances in `_roll_defense` |
| Fewer bleed-outs in long battles | lower `ARTERY_BLEED` or `ARTERY_CHANCE` in `combat/combat_resolver.gd` |
| More severed limbs | lower muscle or bone `thickness` in `data/body_data.gd` |
| Tougher knights | raise `cut` and `pierce` of `breastplate` in `data/armor_data.gd` |
| More mercy | lower `ruthless` in `data/unit_types.gd` |

After changing how fights work, press **Calibrate quick tables** and paste the
result into `data/quick_tables.gd`.

---

## 8. How the 3D scenes act out the dice (Step 2)

The 3D duel never decides anything by itself. It rolls the whole fight first
with the rules above (the same seed gives the same fight as the text
simulator), saves the state of both soldiers after every tick, and then plays
the events back on a clock.

| Event from the dice | What the arena shows |
|---|---|
| An attack | The swing starts about a third of a second early, so it lands on the tick the dice chose. The swing type follows the attack (slash, chop, thrust, bash, punch). |
| Dodge, parry, block | The defender leans away, parries with the weapon, or raises the shield. |
| Armour stops the blow | Sparks from metal, a small flinch and a quick red flash. |
| The blow cuts flesh, an artery or an organ | Blood spray and pools on the floor, a stronger flinch and a red flash. |
| A part comes off | A cutting plane goes through that limb at the rolled **position** (0 = the joint nearest the body, 1 = the far end) and turned by the rolled **angle** (0° = straight across); which way the tilt leans round the limb (**turn**) is worked out from the tick and the soldiers' ids, so it is the same every time. The cut piece falls and tumbles with physics, the cut faces show flesh and bone, the stump keeps bleeding, and time slows down for a second. If the cutting rules don't allow a live cut (too small on screen, too many triangles, no room in the frame), the limb comes off at its joint instead. |
| A wound that takes nothing off, a dent, a hole | A mark on that part or armour plate, from the soldier's injury record. |
| A small part comes off (a finger, an eye) | Its solid drops off and a ready-made stump (or an empty socket) shows where it was. |
| A limb works badly (BodyFunctions) | An arm that can't move hangs; a leg that can't bear weight limps. |
| Falls | The soldier sits on the ground. |
| Passes out, paralysed, dies | The soldier lies down. |
| Wakes up | The soldier sits up again. |
| Drops a weapon or shield | It falls from the hand and lands on the floor; an unarmed soldier raises fists. |

Every soldier keeps an injury record (`combat/injury_record.gd`) of all of
this, so a model built again later (zooming back in) shows the same thing. See
`docs/INJURIES_3D.md`.

The cards at the top of the screen read the saved state for the current tick,
so blood, pain and lost limbs change exactly when the matching log line
appears.

### The slicer in short

Every body part, weapon and prop is a few solid, convex pieces (boxes and
prisms with pixel textures). A cut splits each piece under the plane in two,
fills the cut face with a "cap" texture (flesh and bone, metal, wood, leather,
cloth or straw, from the small 256x256 atlas, see docs/TEXTURES.md)
and checks what is still connected. Whatever is no longer held to the body
becomes a loose physics piece, which can be cut again. Because the pieces are
always convex, cuts at any angle stay exact and cheap enough to run during
play.


---

## 9. Armies on a field (Step 3)

The battle scene uses the same soldiers, the same dice and the same wound
rules as everything above. What is new is that soldiers now stand somewhere:
`combat/field_battle.gd` moves every soldier on the ground in steps of a
quarter second (two steps per half-second rules tick) and lets them strike when
an enemy is within reach of their weapon.

### Lining up

- Each army is split into **regiments** of one unit type, about an eighth of
  the army each (at least 12, at most 120 soldiers).
- Regiments form a block about twice as wide as it is deep, with a little
  untidiness so ranks don't look like a grid of clones.
- Where a unit type likes to stand (`ROLES`): swordsmen in the centre, then
  macemen and axemen, spearmen, levies, and berserkers, knights and cutthroats
  out on the flanks. With more than six regiments, the last 40% (the flank
  troops) make a **second line** 9 m behind the first.
- The two front lines start 44 m apart.

### Marching and charging

- A regiment marches (1.25 m/s) towards the nearest enemy regiment, turning
  slowly as a block.
- When an enemy regiment is within 11 m it **charges**: from then on every
  soldier in it acts alone.
- A charging soldier looks for the best nearby enemy: close by, and not already
  fought by many (each extra attacker counts like 1.6 m of distance). He runs
  (2.7 m/s) until close, then walks in to his weapon's fighting distance:
  0.95 m for most weapons, 1.3 m for long ones, 1.95 m for spears (never closer
  than 0.85 m). If nobody is free, he closes in on the enemy regiment without
  barging into the press.
- Soldiers push each other apart so they don't overlap.

### Fighting

- Reaching an enemy starts the clock: longer weapons strike first, as in
  section 4. After that each soldier strikes again when his weapon recovers
  (the same `speed` in ticks, plus a little jitter so a whole regiment doesn't
  swing in step).
- Every blow goes through the same resolver as the duels. It uses the
  **detailed** simulation (armour layers, tissue, organs, free-angle cuts) if
  either soldier is drawn in full (LOD0, close to the camera), and the **quick tables**
  otherwise. Bleeding, passing out and waking up are checked every half second
  exactly as in Step 1.
- Ruthless soldiers may stop to finish off an enemy who went down; the others
  look for a new opponent.
- The battle ends when one side has nobody left who can fight (or after 30
  minutes of battle time).

### What you see

- The simulation runs one step ahead of the picture, so its work can be spread
  over several frames, and the picture blends smoothly between steps.
- **Levels of detail** (see `docs/MODEL_LOD.md`): a soldier who would stand
  at least 160 px tall on a 720 px screen (about 7.7 m from the battle
  camera) is drawn as a full 3D fighter (LOD0), like in the duel, and gets the
  detailed dice; at most 16 at once. When the dice cut a limb off one of them,
  the blade cuts it at the rolled angle and spot, as in section 8, and a lost
  finger, eye or ear falls off on its own.
- **Everyone else** is drawn by the crowd renderer at LOD1 (from 80 px, at
  most 64), LOD2 (from 26 px) or LOD3: one mesh per level and stance, with
  each soldier's own armour, colours and gear read from a texture, so 2000
  different soldiers take a few dozen draw calls. Crowd figures walk,
  swing, sit, fall, lose limbs (the limb drops on the ground) and drop weapons
  and shields when the dice say so.
- Because the detailed dice are only rolled near the camera, where you look
  can change a battle a little. The same seed with the same camera moves
  always gives the same battle.

### Speed

1000 against 1000 takes about 8 ms per step for most of the battle and up to
about 40 ms at the peak of the melee (the full body model of December 2026
added about 5 to 10% to each step). There are four steps per second of
battle, so even at the peak the simulation needs less than a sixth of one
processor core at normal speed. The work of each step is spread over the
frames before it is needed, so the picture stays smooth.

---

## 10. The campaign (Step 4)

The autobattler adds no new combat rules. You buy regiments, place them in
your zone, and the battle runs exactly like section 9, with your regiments
standing where you put them instead of lining up on their own.

### Prices

`tests/price_units.gd` lets an army of one unit type fight a mixed army of
150 soldiers (the "mixed army (A)" shares), many times, and finds how many of
that type it takes to win half the time:

| Unit | Needed to beat 150 mixed | Gold per soldier (swordsman = 4) | Regiment | Price |
|---|---|---|---|---|
| Knight | 64 | 9.25 | 10 | 90 |
| Spearman | 130 | 4.55 | 20 | 90 |
| Swordsman | 148 | 4.00 | 20 | 80 |
| Maceman | 151 | 3.92 | 20 | 80 |
| Berserker | 151 | 3.92 | 15 | 60 |
| Axeman | 156 | 3.79 | 20 | 75 |
| Cutthroat | 170 | 3.48 | 20 | 70 |
| Levy | 238 | 2.49 | 30 | 75 |

(Measured again with the full body model in December 2026: knights got
cheaper, 95 to 85, and cutthroats dearer, 70 to 75. Measured again with gear
wear (section 12) the same month: axemen and cutthroats 75 to 70, berserkers
60 to 55; everyone else kept their price. Measured again on 15 December when
every soldier got a real tunic and trousers, which soften each blow a little
and so help the hard hitters: axemen 70 to 75, macemen 75 to 80, berserkers
55 to 60, knights 85 to 90.)

So on average every gold piece buys the same strength, and what decides a
battle is the match-up and how you place your regiments. Match-ups are real:
against the 80 knights of battle 7, macemen win easily while swordsmen and
cutthroats lose every time, because blunt weapons work through plate.

### The battles

Each battle has a fixed enemy army (regiment types and places in
`data/campaign.gd`) and a gold budget: about 1.4 times what the enemy army
would cost in the first battle, falling to about 0.9 to 0.95 in the last ones.
`tests/campaign_check.gd` tries twelve simple armies on every battle (all of
one type, and some mixes, lined up in rows) over three seeds:

| Battle | Gold | Enemy worth | Best simple army wins | Half the simple armies win at least |
|---|---|---|---|---|
| 1. A village quarrel | 210 | 150 | 3 of 3 | 3 of 3 |
| 2. The spear wall | 410 | 345 | 3 of 3 | 3 of 3 |
| 3. Hired blades | 440 | 380 | 3 of 3 | 3 of 3 |
| 4. Raiders from the north | 460 | 390 | 3 of 3 | 3 of 3 |
| 5. The baron's men | 500 | 500 | 3 of 3 | 3 of 3 |
| 6. Iron and oak | 820 | 805 | 3 of 3 | 2 of 3 |
| 7. The holy order | 680 | 680 | 3 of 3 | 2 of 3 |
| 8. The king's host | 2030 | 2085 | 3 of 3 | 1 of 3 |

(Checked again with gear wear and the new prices, December 2026.)

A thoughtful army, placed well, does better than these simple ones.

### Medals and dice

A win gives a bronze medal, silver if more than 35% of your soldiers are
still standing, gold above 60%. Every new try rolls new dice ("Watch again"
replays the same ones), so a close battle can go either way.

### One company from battle to battle

Since 15 December 2026 the whole campaign is played by one company
(`combat/company.gd`, `docs/CAMPAIGN_COMPANY.md`): the soldiers who survive a
won battle go on to the next one with their own bodies (healed, but lost
parts stay lost) and their gear as the battle left it, the smithy mends it
between battles. On **Easy** each battle's gold still comes in full: the
table above is for a fresh army each battle, and with the veterans on top a
simple player wins all eight battles at the first try. On **Medium** (since
18 December 2026, the default) gold comes only from loot: the first battle's
gold to start with, then each won battle's `loot` (`data/campaign.gd`),
measured so that a simple player still wins (`tests/campaign_run.gd`, see
`docs/CAMPAIGN_COMPANY.md`).

## 11. Your own regiments (the Armoury)

A design (`data/designs.gd`) is a unit type plus fixed gear: one weapon and its
material, a shield, and at most one armour piece per slot (helmet, coif,
padding, body, chest plate, forearms, hands, legs, shins, feet). Its soldiers
are rolled like any other (`UnitFactory.make_design`): build, skills, name and
looks come from the unit type, so a design changes only what they carry. The
weapon skill range of the unit type applies to whatever weapon the design
gives them (a levy with a longsword is a raw swordsman). A two-handed weapon
and a shield never go together.

### Prices

Every design is priced by `combat/design_rater.gd`:

1. 300 soldiers of the design fight one practice duel each against a soldier of
   the mixed army (A), with the quick tables. The standard soldiers of the
   same unit type (random gear, as in the shop) fight the very same 300 duels:
   same opponents, same builds, same dice.
2. Each side's share of wins `w` becomes log-odds, `ln(w / (1 - w))`.
3. price = shop price of the unit type x exp(0.33 x (log-odds of the design -
   log-odds of the standard soldiers)), rounded to 5 gold, at least 10.

0.33 is not a guess: across the eight unit types, the log of the shop price
per soldier rises by 0.33 for each step of log-odds in these duels
(`tests/price_designs.gd` fits it). The price is kept with the design together
with a stamp of the rules it was measured with; if a later version changes
the gear, unit or campaign numbers, designs are measured again.

`tests/price_designs.gd -- field` checks the rule against real field battles,
measured exactly like the shop prices in section 10:

| Design | Armoury price | Real battles say |
|---|---|---|
| Levies in full steel (spear, kite shield, helm, mail, breastplate, vambraces, leggings, greaves) | 185 | 200 |
| Knights in rags (wooden club, no armour) | 25 | 22 |
| Swordsmen in plate (steel sword, kite shield, great helm, mail, breastplate) | 120 | 118 |
| Berserkers in mail (steel great axe, iron helm and mail shirt) | 55 | 65 |
| Cutthroats with spears (spear, round shield, leather jerkin) | 85 | 106 |
| Levies with copper hatchets and nothing else | 60 | 46 |

Measured again with gear quality and wear (December 2026): levies in steel,
knights in rags and swordsmen in plate land within about 10% of what real
battles say. The furthest off are cutthroats with spears (about 20% cheaper
than their worth), berserkers in mail (15% cheap) and levies with copper
hatchets (priced dear): the practice duels see big changes of gear a little
less sharply than real battles do.

## 12. Gear quality and wear

Every weapon, shield and armour piece is graded by its construction (its
parts: blade and hilt, plate and straps, board, rim and grip), its material,
its quality (Q0 ordinary to Q5 masterwork) and its condition (points left on
each part, and the edge's sharpness). The full rules and numbers are in
`docs/GEAR_QUALITY.md`; in short, for one blow:

- **Defence rolls**: the attacker's weapon quality lowers the chance to miss,
  the shield's quality raises the chance to block (1 percentage point per
  level), and a worn shield board or parrying weapon blocks or parries less
  (85 % below 70 % condition, 60 % below 30 %).
- **Force**: cutting and piercing force x (0.6 + 0.4 x sharpness).
- **Armour**: the coverage roll gets +1 point per quality level where the
  piece covers at all; a worn spot resists less (85 % / 60 %) and softens
  blunt force less; a spot at 0 % is bare.
- **After the blow**: every layer met loses points at that body area (the
  whole of a stopped cut's force, the share it stopped of one that went
  through x1.5, the share of a blunt blow it softened, all times the wear
  numbers in `data/gear_parts.gd`); some blows strain a piece's straps; the
  attacker's edge loses points and sharpness on every hard thing it met;
  blocks wear the shield (and a rim takes half), parries wear both weapons.
- **Losses**: straps at 0: the piece falls off. Blade, head or haft at 0: the
  weapon breaks (fists from now on). Board or grip at 0: the shield is lost.
  In 3D a broken weapon or shield is cut once at LOD0 (an element of at most
  64 triangles) and falls; a piece that falls off drops whole.

The quick tables do the same from the averages: one blow in three wears the
armour of the body area it hit (and the weapon) by three times the expected
amount, and when a part crosses 70 %, 30 % or 0 the soldier's averaged
protection is worked out again. Weight changes only handling: weapon recovery
x the square root of the metal's weight factor (copper 1.14) and armour's
dodge penalty x the same factor.
