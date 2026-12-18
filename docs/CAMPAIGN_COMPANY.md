# The company and the smithy (gear step 3)

Step 3 of Dominika's spec "Gradacja ekwipunku w Game3D na przykładzie Dwarf
Fortress": the workshop and the economy. Steps 1 and 2 (quality Q0-Q5, materials,
wear per part) are in `docs/GEAR_QUALITY.md`.

Dominika's answers (15 December 2026):

- **Yes**, the campaign keeps its survivors and their kit between battles.
- **Yes**, metal and smith hours are resources of their own, apart from gold.
- **Yes**, repairs are done by hand, in a smithy screen.
- Gold: **each battle's pay comes in full**; the survivors, their kit and the
  gold you didn't spend are extra. Since 18 December 2026 this is the **Easy**
  difficulty, and Dominika's second option, **gold only from loot**, is the
  **Medium** difficulty, picked on the battle list (section 2).

## 1. How a campaign goes now

One **company** plays the whole campaign, battle after battle
(`combat/company.gd`):

1. **Before a battle** its pay comes in on Easy (once, also if you lose and
   try again; on Medium only a won battle brings gold, see section 2), the
   smiths have their hours, the market has metal to sell, and two smiths
   look for work.
2. **Planning**: buy new regiments as before. Regiments that fought before are
   on the shop's third tab, **Company** ("Spearmen: 16 of 20, gear 82%"):
   click one to place or move it, **+4: 18g** fills it up with new recruits.
   Right-click a placed regiment: a new one goes home and its gold comes back;
   one that has fought waits in the reserve. **Line up** puts everybody in
   rows across the yellow box. **Smithy** opens the smithy.
3. **Fight.** Only the company's next battle can be fought; the battles before
   it are won (they show their medal).
4. **Win**: the battle is written into the company (once: "Watch again"
   replays it without counting it twice), and the result box says what
   happened: "Your company: 30 go on (17 were wounded; after 21 days in camp
   5 still heal and sit out the next battle), 10 fell (1 of them died of
   their wounds after the battle). 39 pieces of gear of the fallen go to the
   stores; the enemy's gear gives 3 kg iron, 1 kg bronze."
5. **Lose**: nothing changes. You fight the same battle again with the company
   exactly as it was before it (new dice).

### What a won battle does

| Who | What happens |
|---|---|
| The dead | buried; their weapons, shields and armour go to the stores (their shirts, tunics and trousers are buried with them) |
| The wounded | spend the 21 days between battles in camp (`BREAK_DAYS`) with the company's barber-surgeon (basic care: bandages, splints) on light duties, and their wounds go their course exactly as on the character sheet (stage 2 of the body model, `body/healing.gd`): bleeding goes on after the battle until it is tied off, wounds swell, some get infected, each tissue heals at its own pace, and a severe injury can leave something for good (a scar, a badly set bone, a loose joint, chronic pain) |
| Who dies of his wounds | a survivor who had almost no blood left, or whose wound turned bad (a pierced gut, blood poisoning). He counts among the dead, and his gear goes to the stores |
| What doesn't heal | lost parts (a hand, fingers, an ear) stay lost; a destroyed eye, ear, spinal cord or brain never comes back |
| Who sits out the next battle | a survivor who after the 21 days can't yet hold a weapon well (below 60%), walk well (75%) or see (50%), but will once healed (`READY_IF`): he stays in his regiment (the shop says "20 of 20 (3 healing)"), isn't taken into battle, and heals on in camp. In the next result box: "3 who sat this battle out have healed and fight again" |
| Who goes home | a survivor who even once healed can't hold a one-handed weapon in his good hand, can't walk (a lost foot is enough) or can't see. His gear goes to the stores |
| Into the next battle | the survivors carry what is left of their wounds: less blood if they lost much, the pain of wounds still healing and of old injuries, and whatever their body can't do fully any more |
| Everyone else | goes on with his own body and his gear as the battle left it: dents, torn straps, dull edges. One more battle and his kills are counted |
| Broken gear | a weapon whose blade or head snapped can't be mended: it is melted down (half its metal back). A broken shield or a piece with snapped straps stays with its owner but can't be taken into battle until mended |
| A regiment with nobody left | is gone |
| The enemy's gear | a quarter of the metal the enemy carried comes home (`LOOT_SHARE`) |

## 2. Difficulty: how gold comes in

Picked at the top of the battle list (`DIFFICULTIES` in `data/smithy_data.gd`);
the company keeps it, and it can be changed at any time.

| | Easy | Medium (a new campaign starts here) |
|---|---|---|
| Before battle 1 | its gold (210) | the same 210 to start with |
| Before every other battle | its gold (`gold` in `data/campaign.gd`) | nothing |
| A won battle | no gold | its loot (`loot` in `data/campaign.gd`) |
| A lost battle | nothing changes | nothing changes, no gold |

On Medium the result box says "Loot: 320 gold." and the shop "Gold: 360 (a
win brings 310)". A company that can't win its next battle on Medium (too
few soldiers left, no gold) can switch to Easy: the battle it is on pays its
gold at once, once.

**What each battle gives** (set on 18 December 2026):

| Battle | Enemy | Easy: pay before the battle | Medium: loot after a win |
|---|---|---|---|
| 1. A village quarrel | 60 | 210 | 320 |
| 2. The spear wall | 90 | 410 | 310 |
| 3. Hired blades | 100 | 440 | 260 |
| 4. Raiders from the north | 110 | 460 | 300 |
| 5. The baron's men | 120 | 500 | 550 |
| 6. Iron and oak | 210 | 820 | 420 |
| 7. The holy order | 80 knights | 680 | 1500 |
| 8. The king's host | 560 | 2030 | 1500 (the campaign is over) |
| Gold for the whole campaign | | 5550 | 210 + 3660 = 3870 (70%) |

**How the loot was chosen.** `tests/campaign_run.gd` (section 4) played the
whole campaign with 9 different loot tables, each on the same 12 sets of dice
(`dice=0` to `dice=11`, at most 4 tries per battle). The aim: a simple player
still wins, but with a much smaller army than on Easy and little to spare.
The results of the table above:

| | Campaigns won (of 12) | Tries | Army before battle 8 (enemy 560) |
|---|---|---|---|
| Easy | 12 | every battle at the first try | 865 to 882 |
| **Medium** | **11** | every battle at the first try; the 12th lost battle 2 three times, came out of it with only 77 soldiers and got stuck at battle 6 | 506 to 603 |
| Medium without the smithy | 10 | stuck once at battle 5 and once at battle 8 | 474 to 642 |

Where it tips over: with 1000 loot for battle 7 instead of 1500 the player
reached the king's host with 260 to 440 soldiers and lost it on 9 sets of
dice of 12; with 1300 it still won 11 of 12 with 460 to 540. With 300 loot
for battle 1 instead of 320, 3 of 12 got stuck at battle 2 already. So the
two places where Medium can bite are the spear wall (few soldiers, little
gold) and the king's host. Against the 80 knights of battle 7 the simple
player buys macemen and axemen (the battle's text hints at it); swordsmen
and spearmen do badly there. Without the smithy the gold that would mend
gear buys more recruits, so some armies are bigger, but the company is less
steady: the smithy is worth it on Medium.

## 3. The smithy

The smithy screen (`scenes/smithy.gd`) opens from the planning screen and goes
back to it. Everything is saved at once.

**Three things to spend:**

| | Where it comes from | What uses it |
|---|---|---|
| Gold | each battle's pay (Easy) or loot from won battles (Medium) | recruits, metal, hiring smiths, leather, wood and cloth for mending |
| Metal (kg of copper, bronze, iron, steel) | 20/10/30/5 kg at the start, the market, loot, melting | mending and making metal gear |
| Smith hours | every smith works 60 hours between two battles | everything the smithy does |

**The jobs** (pick a regiment in the middle; each row is one kind of item):

| Job | Takes | Note |
|---|---|---|
| Sharpen | 0.25 h per edge or point | brings the edge back to sharp |
| Mend metal | 3 h per 100 points for plate, 4 for mail, 2 for a blade, 1.5 for a head, 1 for a rim; metal = 0.3 x the part's weight x the share of points missing | a cover is kept per body area, so one dented spot of a breastplate costs only its share |
| Mend cloth (padding, gambeson) | 1 h per 100 points, and the cloth in gold | |
| New straps, grip, haft, shield board | 0.5 / 0.5 / 1.5 / 3 h each, and the leather or wood in gold | leather and wood are made new, not patched |
| Make new gear | the item's hours (sword 12, mail shirt 60, breastplate 24...) x the quality's work time (Q2 x 1.2); its metal x 1.25 (offcuts); cloth or leather in gold | goes to the stores |

Mending often costs only part of a gold piece (a new strap, a patch of
cloth); those parts add up and whole coins leave the treasury as they do
(`small_change` in the company). Until 18 December every such job cost a
whole coin, which made "Do all the work" cost about 60 gold after the first
battle instead of about 14.

**Do all the work** sharpens, then mends, every regiment as far as the hours,
metal and gold go, worst items first. Mending and sharpening use the least
skilled smiths' hours first, so the masters are free to make things.

**Smiths** have a skill 0-10. Making something, you pick the smith: he makes
the quality his skill belongs to (`GearQuality.LEVELS`: skill 4 makes "fine",
Q2), one worse 20% of the time and one better 15% of the time (400 daggers by
Hild, skill 4: 79 Q1, 264 Q2, 57 Q3). Every 120 hours of work makes a smith one
level better. You start with Hild (skill 4) and Odo (skill 1); two smiths look
for work before each battle (cost 10 + 1.5 x skill², so skill 6 asks 64 gold),
up to 5 smiths.

**The stores** list spare gear in groups ("2 x iron spear, 100%"):
**Give** hands them to the picked regiment, first to soldiers who have nothing
there, then to those whose own is worse (theirs comes back to the stores);
weapons only go to soldiers trained with them. **Mend** mends the group.
**Melt** melts it down: half its metal back.

**The market** sells metal by 10 kg before each battle: copper 0.1 gold a kg
(200 kg on sale), bronze 0.3 (60 kg), iron 0.2 (150 kg), steel 0.6 (30 kg).

## 4. What the numbers say

`tests/campaign_run.gd` plays the whole campaign with a simple player: before
each battle the smithy does all the work and hands out the stores, depleted
regiments are filled up, the rest of the gold buys a mix (spearmen, swordsmen,
macemen, axemen, knights; against an army that is mostly knights macemen and
axemen) while it still fits on the field, everybody lines up.
It fights with the quick tables (like an unwatched battle).

The table below is **Easy** (full pay before every battle), measured on 16
December 2026, after the wounded started healing over 21 days in camp instead
of all at once (the numbers before are in brackets). Medium is in section 2.

| Battle | Your army | Survive | Dead (of wounds) | Sit out next | Go home | Stores after | Smith hours used |
|---|---|---|---|---|---|---|---|
| 1. A village quarrel | 40 (40) | 30 (31) | 10 (9), 1 of wounds | 5 | 0 (0) | 39 | 0 of 120 |
| 2. The spear wall | 115 (120) | 99 (102) | 16 (18), 4 | 9 | 0 (0) | 80 | 59 of 120 |
| 3. Hired blades | 171 (180) | 141 (153) | 30 (26), 6 | 9 | 0 (1) | 156 | 120 of 120 |
| 4. Raiders from the north | 231 (240) | 196 (214) | 30 (20), 6 | 8 | 5 (6) | 248 | 120 of 120 |
| 5. The baron's men | 292 (320) | 282 (306) | 9 (14), 5 | 20 | 1 (0) | 230 | 120 of 120 |
| 6. Iron and oak | 430 (470) | 387 (439) | 43 (30), 8 | 29 | 0 (1) | 363 | 120 of 120 |
| 7. The holy order | 531 (580) | 496 (558) | 34 (21), 6 | 20 | 1 (1) | 396 | 120 of 120 |
| 8. The king's host | 870 (890) | 686 (763) | 184 (127), 13 | 56 | 0 (0) | 1119 | 120 of 120 |

Every battle was still won at the first try (18 seconds for the whole
campaign), but with about a third more dead over the campaign (356 instead of
265; 49 of them died of their wounds after a battle) and a smaller army in
the field, because some veterans sit a battle out and the others fight with
their old wounds. Without the smithy the same: all eight won at the first
try, 397 dead instead of 308. So the campaign is a bit harder, but still
easy for a player who keeps buying:

**With full pay and survivors (Easy) the campaign is much easier than before**
(that is why Medium was added, section 2): the
army snowballs (890 soldiers against the king's 560), because every battle's
gold buys new regiments on top of the veterans. The same player **without the
smithy** also wins all eight at the first try (and has more gold for recruits).
One battle wears gear only a little (a regiment comes out at about 95-99%),
the steel loot from the knights of battles 3, 5 and 7 piles up (almost a tonne
by the end), and no blade snapped in the whole campaign. So today the smithy
is about keeping your veterans' gear whole and arming those whose weapon broke;
it doesn't yet decide battles.

Knobs if the campaign should be harder or the smithy matter more:

- the pay: `gold` of each battle in `data/campaign.gd` (Easy; it was set for
  a fresh army each battle), or play on Medium and change each battle's
  `loot` (section 2);
- `LOOT_SHARE` (0.25), `MARKET_KG`, `METAL_PRICE`;
- how fast gear wears: `WEAR` in `data/gear_parts.gd`;
- `HOURS_PER_BREAK` (60) and the job hours in `data/smithy_data.gd`;
- the weeks in camp: `BREAK_DAYS` (21; fewer days = more veterans still
  hurt or sitting out), `CAMP_CARE` ("none" makes infections and bleeding
  after a battle far deadlier, "healer" much less), `CAMP_ACTIVITY` and
  `READY_IF` in `data/smithy_data.gd`; how wounds heal in
  `data/healing_data.gd`.

## 5. Saving

The company is saved in `company.dat` (binary, so every number comes back
exactly), next to `campaign.cfg`, which keeps the medals. A campaign saved
before the company existed carries on at its furthest battle with a new,
empty company that gets that battle's gold to start with. A company saved
before difficulties existed carries on as Easy (the way it was played).
**Start over** (two clicks) forgets the company and the medals, but keeps the
difficulty you picked.
A regiment of an Armoury design that you later deleted carries on as its
soldiers' unit type.

## 6. Not done yet

- The "two prices" idea of the proposal: recruits still come with new gear at
  the shop price; making their gear in the smithy instead is not there.
- No wages for smiths, and the stores can't be sold.
- Recruits for a regiment get its usual new gear, not the stores' gear
  (use **Give** for that).

## 7. Files and tests

| File | What |
|---|---|
| `data/smithy_data.gd` | every number of the company, the smithy and the market; the difficulties |
| `combat/company.gd` | the company: regiments and soldier records, pay, recruits, after a battle, healing, the jobs, making, the stores, saving |
| `scenes/campaign.gd` | the linear campaign, the difficulty buttons, the Company tab, Line up, the report after a battle |
| `scenes/smithy.gd`, `scenes/smithy.tscn` | the smithy screen |
| `data/campaign.gd` | each battle's `gold` and `loot`; regiments with fewer soldiers than full (`footprint(type, count)`, `fits(..., count)`, `line_up` of placements) |
| `tests/company_tests.gd` | 119 checks: records, pay and the two difficulties (loot, switching, old saves), refunds, reinforcing, healing in camp (a cut muscle after three weeks, a broken shin that sits a battle out, a stump tied off, who goes home), a won battle, mending, sharpening, making and its qualities, the stores, metal, smiths, small change, saving and broken saves |
| `tests/smithy_smoke.gd` | presses every button of the smithy, then goes back to the campaign |
| `tests/campaign_smoke.gd` | plays the campaign with one company on Medium: buying by clicks, refunds, the reserve, reinforcing, a lost battle changing nothing, the loot of a win, Watch again not counting twice, switching to Easy |
| `tests/campaign_run.gd` | the whole campaign with one company (`-- 4 medium dice=0`; `easy`, `nosmithy`, other dice `dice=N`, `upto=N` to stop after battle N) |
| `tests/shot_smithy.gd` | screenshots: `screenshots/smithy/` |
