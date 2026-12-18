# The body model (stages 1 and 2 of the full character model)

Every person in Game3D has one body for life: who they are, how they are
built, which hand they favour, and the state of every tissue of every part,
with the history of what happened to it. Combat writes its wounds on this
body, and the character sheet shows it.

Stage 1 is the body and the health card. Stage 2 (see "Injuries over time"
below) is how injuries go on after they happen: they swell, bleed, get
infected or worse, heal fully or leave something for good. Stage 3 is life
outside combat (work, needs, relations); stage 4 ideas for the 3D.

## The files

| File | What it is |
|---|---|
| `data/human_anatomy.gd` | The human body plan as data: tissues, 79 parts, body functions, activities. All numbers live here. |
| `body/anatomy.gd` | Turns the data into lookup tables (sides, nerve paths, combat areas) once per species. |
| `body/body_profile.gd` | One person's own body: identity, build, tissues, lost parts, history. Also makes random people. |
| `body/body_functions.gd` | Works out what a body can do, with the reasons. |
| `body/body_map.gd`, `body/meter_list.gd` | The body picture and the bars of the character sheet. |
| `data/healing_data.gd` | Stage 2: how each tissue heals, care, rest, infection, bleeding after a fight, accidents. All its numbers live here. |
| `body/healing.gd` | Stage 2: lets time pass for a body (`Healing.advance(body, days)`), accidents, the forecast. |
| `scenes/character_sheet.gd` | The character sheet screen. |
| `tests/body_tests.gd` | The checks (about 150, stage 2 included). |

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
- **Time and care** (top right, stage 2): the day of their story, buttons
  **+6 hours**, **+1 day**, **+1 week**, **+1 month**, who looks after the
  wounds (No care, Basic care, A healer), what they do meanwhile (Bed rest,
  Light work, Normal work, Hard work or fighting), and accidents to try
  (**Happen** puts it on the side of the picked part). Under it, what time
  brought. Each healing tissue says how it is ("swollen, mends to whole again
  in about 14 days", "infected"), the **Recovery forecast** shows what they
  can do in a week, a month, three months and a year, and warnings say when
  they bleed or a wound is infected.
- **Reset body** undoes everything tried on the screen.

## Injuries over time (stage 2)

`Healing.advance(body, days)` lets time pass. What it does follows
Dominika's spec, section "Urazy":

**One event, several injuries.** An accident or a blow writes one event in
the history (day, cause) with a record per hurt tissue: side, part, tissue,
kind, severity, how precisely it is known, and its status. The status goes
fresh -> healing -> healed, or **lasting** (with what stays: "badly set",
"loose", "stiff", "numb and weak"...), or **permanent** for a lost part. The
record also keeps its course ("day 2 got infected", "day 9 the infection is
gone", "day 47 healed (scarred)"), so a healed injury stays in the history.

**From damage to limitation.** The tissue's condition is what the body
functions read (stage 1), so every change below changes at once what they
can do, and the Why box says why.

**The course of each hurt tissue** (`BodyProfile.healing`, one state per
part and tissue):

- *Swelling*: the first day it gets worse (worst a day after, gone after
  four days), so a twisted ankle is worse the morning after.
- *Healing*: the tissue climbs back at its own speed (`TISSUES` in
  `healing_data.gd`: skin 12 days from destroyed to whole, muscle 40, bone
  70, ligaments 120, tendons and cartilage 150, nerves 250), faster in bed
  (x1.25), slower with work (light x1, normal x0.8, hard x0.55), with little
  blood, with fever, and after 30 years of age.
- *How far*: a light injury heals fully; a severe one only partly, more with
  care (`regain`). A broken bone only gets the splint's help in its first
  three days. Healing to within 5% of how it was counts as healed; less
  leaves a lasting injury. A tissue can't heal past what it was before the
  injury (an old badly set bone broken again).
- *Getting worse*: crushing, burns and frostbite go on getting worse for a
  day to three; strain from overuse grows with daily work and heals with
  rest; hard work can tear a healing joint, tendon, muscle or bone again.
- *Infection*: an open wound (skin or a lining torn by at least 25%, or a
  pierced gut, stomach, bladder...) may get infected each day: 7% without
  care, 2.5% with basic care, 0.8% with a healer; a pierced gut far more
  often. While infected the part stops healing and loses ground, fever and
  pain rise, the body may turn it round by itself, a healer fights it, and if
  it spreads to the blood it can kill.
- *Bleeding after a fight*: what the combat rules left bleeding goes on hour
  by hour. Cuts clot by themselves; an open artery or a limb's stump bleeds
  until someone stops it (any care does, within minutes); a wounded organ
  bleeds inside and slows down by itself (rest and a healer help). Blood
  comes back over weeks.
- *What stays*: a skin wound of 30% or more leaves a scar; a joint, tendon,
  bone or nerve that never healed fully leaves chronic pain for good.
- *Death*: too little blood, blood poisoning, or a vital function (breathing,
  circulation, consciousness) failing.

- *What never comes back*: a destroyed eye, inner ear, spinal cord or
  brain (`NO_REGROW`), and lost parts.

**In the campaign** the survivors of a won battle spend 21 days in camp with
basic care and light duties (`BREAK_DAYS`, `CAMP_CARE`, `CAMP_ACTIVITY` in
`data/smithy_data.gd`): the same course as on the character sheet, so some
die of their wounds, some sit out the next battle, and all carry what is
left into the next fight (see `docs/CAMPAIGN_COMPANY.md`).

Care: **No care**, **Basic care** (cleaned, bandaged, splinted: stops
bleeding, fewer infections, bones set well), **A healer** (also fights
infections and helps severe injuries heal further).

Everything is the same every time for the same body and the same steps (the
dice come from the body's seed and the time); a saved body heals on exactly
as before. `Healing.forecast(body, [7, 30, 90, 365])` looks ahead on a copy
without the dice.

**From the big battle to the camera.** A soldier has one body in every kind
of fight. The quick tables of a big battle write their wounds on the main
part of the hit body area (precision "region"; in battles of more than 60
soldiers nothing is written down, the body just changes). When the camera
comes close, the detailed dice hit the same tissues: nothing is reset or
recalculated, so every limit stays. The health card of such a soldier writes
the unrecorded damage as "wounds from a big fight (only the body area is
known)", and it heals like any other wound.

**Measured** (`tests/body_tests.gd`):

| Trial | Result |
|---|---|
| Open fracture of the forearm (skin, muscle, bone, vessels), basic care, bed rest | worse the day after (swelling); skin closed after 3 weeks with a scar, bone healed by 3 months, grip back to 97% |
| The same without care | the bone heals badly set: grip 85% for good |
| 80 open fractures, 30 days | infected 26 / 10 / 5, dead 5 / 0 / 0 (no care / basic / healer) |
| 60 stabs in the belly (pierced gut), 30 days | dead 53 / 44 / 6 |
| Survivors of 80 duels | 73 of 128 bleed to death after the fight without care, 29 with basic care; with care two in three are worse the next morning, and after four months nobody is worse and 98 of 99 are better |
| Dislocated shoulder without care, a year | ligaments stay loose, chronic pain |
| 80 soldiers off camera, then the camera | every wounded soldier can do exactly what they could before; the detailed blows add to the old wounds |

## Adding to it

- A new part: add it to `PARTS` with its parent, region, tissues and map
  entry; run `tests/body_tests.gd`, which checks that every part leads to the
  brain and that every function and activity points at real things.
- A new function or activity: add it to `FUNCTIONS` or `ACTIVITIES`. The
  sheet shows it at once.
- Another species: another data file like `human_anatomy.gd`, named in
  `Anatomy.species_data()`.
- A new tissue's healing, a new accident, other infection or bleeding
  numbers: `data/healing_data.gd`. Run `tests/body_tests.gd`, or open the
  Character sheet and press **+1 week** to watch it.
