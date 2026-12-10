# Combat rules (Step 1)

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
A body part is picked by its `hit_weight` (the upper body is hit most, hands
and feet least). Skilled fighters sometimes **aim**: they pick the less
protected of two spots and find armour gaps more easily.

### How hard
`force = base force × strength × √weapon weight × attack power × skill bonus
× dice (75% to 125%) × material`

Two-handed weapons get a bonus. Steel holds the best edge; wood is poor for
cutting but still fine for clubbing.

### Armour
Pieces are tested from the outside in (breastplate, then mail, then padding).
Each piece only covers some parts, and has **gaps** (`covers` below 1.0).

- **Cuts and thrusts**: if the force is bigger than the piece's `cut` or
  `pierce` value, the blow goes through and loses that much force.
  Otherwise it is **stopped**, but part of it still lands as a blunt thump.
- **Blunt blows**: each piece soaks up a share (`blunt_absorb`). The rest
  goes through. This is why maces and hammers beat mail.

Mail is great against cuts, weaker against thrusts. Plate is strong against
everything except heavy blunt blows.

### Flesh and bone
Every part has layers from the outside in: skin, fat, muscle, bone.

- **Edges** cut layer by layer. Each layer costs `thickness × cut_resist`.
  If the force runs out inside the bone, the bone may crack.
- **Points** need about half the force for flesh, but bone stops them as well
  as it stops edges. Thrusts are how you reach organs.
- **Blunt** force is soaked up by the soft layers, then tested against the
  bone: enough force cracks it, a lot more shatters it.

### Organs
Under the ribs are the heart and lungs, in the belly the guts, liver and spine,
under the skull the brain.

- Heart or brain pierced: dead on the spot.
- Lung, liver, guts: heavy bleeding and pain.
- Spine (lower body): the legs stop working.
- A blunt blow to the head can knock someone out cold for 5 to 20 seconds,
  or crush the skull.
- A cracked spine in the neck paralyses; a shattered one kills.

### Cutting limbs off
If an edge cuts through **every** layer of an arm, leg, hand, foot or the neck,
the part comes off, with everything below it (lose the upper arm and the hand
goes too). Cutting someone in two at the waist needs an enormous blow.

Each cut records a **slice angle** and **position along the limb**. Step 2's
slicer will cut the 3D body at exactly that angle and place.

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
   bleeding come from the average wound of that kind.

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

| Red vs Blue | Red wins | Avg length | A limb comes off |
|---|---|---|---|
| levy vs levy | 54% | 14 s | 2% |
| spearman vs levy | 89% | 8 s | 0% |
| swordsman vs spearman | 49% | 12 s | 12% |
| swordsman vs axeman | 55% | 14 s | 39% |
| maceman vs swordsman | 41% | 17 s | 9% |
| knight vs swordsman | 90% | 13 s | 22% |
| knight vs berserker | 78% | 10 s | 49% |
| cutthroat vs swordsman | 42% | 12 s | 8% |
| berserker vs axeman | 60% | 10 s | 62% |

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
