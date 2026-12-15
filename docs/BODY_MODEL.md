# The body model (stage 1 of the full character model)

Every person in Game3D has one body for life: who they are, how they are
built, which hand they favour, and the state of every tissue of every part,
with the history of what happened to it. Combat writes its wounds on this
body, and the character sheet shows it.

Stage 1 (this one) is the body and the health card. Stage 2 adds how injuries
heal, worsen and scar; stage 3 life outside combat (work, needs, relations);
stage 4 ideas for the 3D.

## The files

| File | What it is |
|---|---|
| `data/human_anatomy.gd` | The human body plan as data: tissues, 79 parts, body functions, activities. All numbers live here. |
| `body/anatomy.gd` | Turns the data into lookup tables (sides, nerve paths, combat areas) once per species. |
| `body/body_profile.gd` | One person's own body: identity, build, tissues, lost parts, history. Also makes random people. |
| `body/body_functions.gd` | Works out what a body can do, with the reasons. |
| `body/body_map.gd`, `body/meter_list.gd` | The body picture and the bars of the character sheet. |
| `scenes/character_sheet.gd` | The character sheet screen. |
| `tests/body_tests.gd` | The checks (about 100). |

## The body plan

**Tissues** (16): skin, linings, fat and fascia, muscle, tendons, ligaments,
cartilage and joint capsules, bone, teeth, nerves, spinal cord, brain tissue,
blood vessels, eyeball, inner ear, organ tissue. Each has how hard it is to
cut, how much it bleeds and hurts, and how much a cut or a stab takes from it.

**Parts** (79 once both sides are counted): head, skull, brain, both eyes and
ears, nose, jaw, upper and lower teeth (16 each, lost one by one), tongue,
throat, neck and the neck spine; chest, sternum, both sets of ribs, both
lungs, the heart, the upper spine, the diaphragm; belly, liver, stomach,
spleen, guts, both kidneys, the lower spine; pelvis, sacrum, bladder; for
each arm the shoulder, upper arm, elbow, forearm, wrist, hand, thumb and four
fingers; for each leg the hip, thigh, knee, shin, ankle, foot, big toe and
four toes.

Each part says what it hangs from (**connection**: lose the forearm and the
hand and fingers go with it), where its nerves come from (**functional
dependence**: following `nerve_from` or the parent always leads to the brain,
and a cut spinal cord silences everything below it), its tissues from the
outside in, and where the character sheet draws it.

## Functions and activities

A **body function** is one thing the body does, from 0 to 1: power grip and
precision grip (per hand), feeling in the hand, leaning on the hand, arm
movement, bearing weight and leg movement (per leg), balance, back strength,
sight, hearing, smell, speech, chewing, swallowing, breathing, heartbeat,
awareness, digestion, cleaning the blood, bladder control, fighting sickness.

How a function is worked out:

1. Each part doing the work gets a capacity: every tissue that matters takes
   away weight x (1 - its condition). A lost part has none.
2. If the function needs the brain's signal, the weakest nerve on the way to
   the brain lowers it too.
3. The capacities are added up by their shares. `spare` lets the best part
   cover for the rest (one eye still sees fairly well).
4. Links of a chain (`chain`: the bones of a leg) and parts it can't do
   without (`needs`: the wrist for a grip) take away their own share from
   the whole: a broken shin bone stops the leg bearing weight, not just a
   sixth of it.

An **activity** mixes functions: walk, run, fight with a one-handed or a
two-handed weapon, hold a shield, heavy work, fine handwork, seated work,
keep watch, talk, eat. "main" and "off" mean the person's own favoured hand
and the other one, so a left-hander loses less fine work with a hurt right
hand. Some activities need a function to reach a minimum (`requires`): a
weapon can't be held with a power grip under 55%.

Pain, tiredness, fever and blood loss lower what someone can do **today**
without changing the body itself.

The stage 1 check: losing the right index finger takes the right hand's
precision grip to 70% and its power grip to 87%, and leaves the left hand at
100%.

## Combat

The combat rules use this body (Dominika's choice for stage 1: combat on the
new body right away).

- A blow still lands on one of the 16 body **areas** first (armour covers
  areas, the 3D cuts areas, the crowd hides areas), then on a real part in
  that area, picked by size: the hand area means the palm, the thumb or a
  finger. The 16 areas and their main parts are in `COMBAT_REGIONS`.
- The blade goes through that part's tissues from the outside in, then into
  what is inside it (ribs, then a lung or the heart), or behind it (through
  the eye into the brain). Edges cut, points pierce, blunt blows break bones
  and crush.
- A part that can come off and whose every layer is cut comes off with
  everything hanging from it. Losing a finger, an ear or the nose is written
  on the body only; losing an arm, a leg, a hand, a foot or the head is also
  a lost area for the 3D.
- What the soldier can still do comes from the functions above
  (`BodyFunctions.combat_caps`, only worked out again for the functions a
  wound touched): the weapon drops below the grip minimum, the soldier falls
  when a leg can't bear weight, and a hurt weapon hand fights worse.
- **Precision**: wounds from blows watched up close are known to the tissue
  ("right index finger, tendons"). Off-screen, the quick tables only know the
  area, so the wound is written on the area's main part ("right forearm,
  broken bone") and marked "region". Either way it is the same body.
- In fights of more than 60 soldiers the injuries change the body but are not
  written in the history (thousands of records nobody reads would only slow
  the battle down).

The quick tables, the balance table in `COMBAT_RULES.md`, the shop prices and
the Armoury's price rule were all measured again with this body.

## The character sheet

Menu > **Character sheet** shows three random people (New person makes
more); after a duel, **Health cards** on the result banner shows both
fighters as the fight left them, and Back returns to the same fight.

- **Body & health**: the body map (Body, Skeleton, Organs and Nerves views,
  close-ups of the head, hands and feet; green to red by health, lost parts
  dashed). Click a part to see its tissues, what it takes part in and what
  happened to it. The sliders and the Cut off and Heal buttons let you try
  wounds; they are written in the history as "tried on the character sheet".
  On the right: what is limited now, every activity and function as a bar,
  and the Why box: click a bar to see what lowers it, down to the tissue.
- **Profile**: who they are, their build, their health in short.
- **History**: everything that happened to their body, newest first.
- **Skills** and **Equipment**: a fighter's skills (with what their wounds
  leave of them) and gear. Trades, belongings and **Relations** come with
  stage 3.
- **Reset body** undoes everything tried on the screen.

## Adding to it

- A new part: add it to `PARTS` with its parent, region, tissues and map
  entry; run `tests/body_tests.gd`, which checks that every part leads to the
  brain and that every function and activity points at real things.
- A new function or activity: add it to `FUNCTIONS` or `ACTIVITIES`. The
  sheet shows it at once.
- Another species: another data file like `human_anatomy.gd`, named in
  `Anatomy.species_data()`.
