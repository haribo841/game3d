# The company and the smithy (gear step 3)

Step 3 of Dominika's spec "Gradacja ekwipunku w Game3D na przykładzie Dwarf
Fortress": the workshop and the economy. Steps 1 and 2 (quality Q0-Q5, materials,
wear per part) are in `docs/GEAR_QUALITY.md`.

Dominika's answers (15 December 2026):

- **Yes**, the campaign keeps its survivors and their kit between battles.
- **Yes**, metal and smith hours are resources of their own, apart from gold.
- **Yes**, repairs are done by hand, in a smithy screen.
- Gold: **each battle's pay comes in full**; the survivors, their kit and the
  gold you didn't spend are extra (`SmithyData.PAY_MODE = "full"`).

## 1. How a campaign goes now

One **company** plays the whole campaign, battle after battle
(`combat/company.gd`):

1. **Before a battle** its pay comes in (once, also if you lose and try
   again), the smiths have their hours, the market has metal to sell, and
   two smiths look for work.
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
   happened: "Your company: 33 go on (21 wounded, they heal before the next
   battle), 7 fell. 25 pieces of gear of the fallen go to the stores; the
   enemy's gear gives 2 kg iron, 1 kg bronze."
5. **Lose**: nothing changes. You fight the same battle again with the company
   exactly as it was before it (new dice).

### What a won battle does

| Who | What happens |
|---|---|
| The dead | buried; their weapons, shields and armour go to the stores (their shirts, tunics and trousers are buried with them) |
| The wounded | heal fully before the next battle: every tissue back to whole, blood back, pain gone. A deep cut (30% or more) leaves a scar |
| What doesn't heal | lost parts (a hand, fingers, an ear) stay lost, and eyes, ears, nerves, the spinal cord and the brain stay as they are if they were destroyed (below 15%) |
| Who goes home | a survivor who after healing can't hold a one-handed weapon in his good hand, can't walk (a lost foot is enough) or can't see. His gear goes to the stores |
| Everyone else | goes on with his own body and his gear as the battle left it: dents, torn straps, dull edges. One more battle and his kills are counted |
| Broken gear | a weapon whose blade or head snapped can't be mended: it is melted down (half its metal back). A broken shield or a piece with snapped straps stays with its owner but can't be taken into battle until mended |
| A regiment with nobody left | is gone |
| The enemy's gear | a quarter of the metal the enemy carried comes home (`LOOT_SHARE`) |

## 2. The smithy

The smithy screen (`scenes/smithy.gd`) opens from the planning screen and goes
back to it. Everything is saved at once.

**Three things to spend:**

| | Where it comes from | What uses it |
|---|---|---|
| Gold | each battle's pay | recruits, metal, hiring smiths, leather, wood and cloth for mending |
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

## 3. What the numbers say

`tests/campaign_run.gd` plays the whole campaign with a simple player: before
each battle the smithy does all the work and hands out the stores, depleted
regiments are filled up, the rest of the gold buys a mix (spearmen, swordsmen,
macemen, axemen, knights) while it still fits on the field, everybody lines up.
It fights with the quick tables (like an unwatched battle).

| Battle | Your army | Survive | Dead | Go home | Stores after | Smith hours used |
|---|---|---|---|---|---|---|
| 1. A village quarrel | 40 | 31 | 9 | 0 | 35 | 0 of 120 |
| 2. The spear wall | 120 | 102 | 18 | 0 | 88 | 59 of 120 |
| 3. Hired blades | 180 | 153 | 26 | 1 | 151 | 120 of 120 |
| 4. Raiders from the north | 240 | 214 | 20 | 6 | 197 | 120 of 120 |
| 5. The baron's men | 320 | 306 | 14 | 0 | 209 | 120 of 120 |
| 6. Iron and oak | 470 | 439 | 30 | 1 | 285 | 120 of 120 |
| 7. The holy order | 580 | 558 | 21 | 1 | 274 | 120 of 120 |
| 8. The king's host | 890 | 763 | 127 | 0 | 791 | 120 of 120 |

Every battle was won at the first try, in 21 seconds for the whole campaign.
**With full pay and survivors the campaign is much easier than before**: the
army snowballs (890 soldiers against the king's 560), because every battle's
gold buys new regiments on top of the veterans. The same player **without the
smithy** also wins all eight at the first try (and has more gold for recruits).
One battle wears gear only a little (a regiment comes out at about 95-99%),
the steel loot from the knights of battles 3, 5 and 7 piles up (almost a tonne
by the end), and no blade snapped in the whole campaign. So today the smithy
is about keeping your veterans' gear whole and arming those whose weapon broke;
it doesn't yet decide battles.

Knobs if the campaign should be harder or the smithy matter more:

- the pay: `gold` of each battle in `data/campaign.gd` (it was set for a
  fresh army each battle; with survivors it could be much lower), or a
  different `PAY_MODE` in `data/smithy_data.gd` (only "full" exists now);
- `LOOT_SHARE` (0.25), `MARKET_KG`, `METAL_PRICE`;
- how fast gear wears: `WEAR` in `data/gear_parts.gd`;
- `HOURS_PER_BREAK` (60) and the job hours in `data/smithy_data.gd`.

## 4. Saving

The company is saved in `company.dat` (binary, so every number comes back
exactly), next to `campaign.cfg`, which keeps the medals. A campaign saved
before the company existed carries on at its furthest battle with a new,
empty company. **Start over** (two clicks) forgets the company and the medals.
A regiment of an Armoury design that you later deleted carries on as its
soldiers' unit type.

## 5. Not done yet

- The "two prices" idea of the proposal: recruits still come with new gear at
  the shop price; making their gear in the smithy instead is not there.
- No wages for smiths, and the stores can't be sold.
- Recruits for a regiment get its usual new gear, not the stores' gear
  (use **Give** for that).

## 6. Files and tests

| File | What |
|---|---|
| `data/smithy_data.gd` | every number of the company, the smithy and the market |
| `combat/company.gd` | the company: regiments and soldier records, pay, recruits, after a battle, healing, the jobs, making, the stores, saving |
| `scenes/campaign.gd` | the linear campaign, the Company tab, Line up, the report after a battle |
| `scenes/smithy.gd`, `scenes/smithy.tscn` | the smithy screen |
| `data/campaign.gd` | regiments with fewer soldiers than full (`footprint(type, count)`, `fits(..., count)`, `line_up` of placements) |
| `tests/company_tests.gd` | 92 checks: records, pay, refunds, reinforcing, healing and who goes home, a won battle, mending, sharpening, making and its qualities, the stores, metal, smiths, saving and broken saves |
| `tests/smithy_smoke.gd` | presses every button of the smithy, then goes back to the campaign |
| `tests/campaign_smoke.gd` | plays the campaign with one company: buying by clicks, refunds, the reserve, reinforcing, a lost battle changing nothing, Watch again not counting twice |
| `tests/campaign_run.gd` | the whole campaign with one company (`-- 4 nosmithy` for the comparison without the smithy) |
| `tests/shot_smithy.gd` | screenshots: `screenshots/smithy/` |
