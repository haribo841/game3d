# Game3D Step 9 (0.9)

A small autobattler with Quake-style graphics. You get gold, buy regiments of
soldiers, place them on your side of a field and press **Fight**. Then you
watch: every blow is decided by Dwarf Fortress-style combat dice (body part,
armour layers, tissue, organs, cut limbs), and the soldiers near the camera are
drawn in full 3D, so when the dice say a limb comes off, the blade cuts it
along a free plane at the rolled angle. Win to open the next battle, lose and
try another army.

New: the **Armoury**, a character editor. Pick who your soldiers are, then
their weapon, shield and every piece of armour (and whether it's copper,
bronze, iron or steel), and watch the 3D fighter put it on. Each design gets a
fair campaign price and joins the campaign shop as a regiment of your own.
Sliders set how strong, quick and tough the soldiers are, and the body shows
it: strong soldiers get broad shoulders and thick arms, tough ones a thick
neck and a heavy middle, quick ones are leaner and longer-legged.

Newest: **clothes and light armour** from Dwarf Fortress's clothing chart:
shirts, tunics, vests, coats, braies, loincloths, trousers, leather leggings,
socks, sandals, shoes, high boots, mail chausses, gloves, mittens, hoods and
turbans (17 new pieces, 31 in all). The Armoury sorts them into tabs (Head,
Body, Arms, Legs, Feet), every soldier now really wears his tunic and
trousers, and each piece shows on the fighter. See `docs/CLOTHING.md`.
Then **hanging cloth**: cloaks, capes, robes, dresses, togas and short,
ordinary and long skirts, real 3D shapes that swing with the legs and hang
behind the body (8 more pieces, 39 in all).

Also new: an **Options** screen in the menu for the window size or full
screen, how chunky the pixels are, and whether the camera turns by itself.

Newest: **a full body for every person** (stage 1 of the full character
model). Each soldier now has a real human body: 79 parts down to every finger,
toe, tooth, eye and organ, each made of its own tissues (skin, muscle,
tendons, nerves, vessels, bone...). The combat dice cut and break those
tissues, and what the person can still do (grip a weapon, walk, see, do fine
handwork) is worked out from them. The **Character sheet** shows it all:
click a part, cut off a finger, and watch the precision grip of that hand
drop while the other hand stays whole. See `docs/BODY_MODEL.md`.

And now **injuries go on over time** (stage 2 of the full character model).
On the character sheet you can let time pass (+6 hours, +1 day, +1 week, +1
month), choose the care (none, basic, a healer) and what the person does
meanwhile (bed rest to hard work), and try accidents (a twisted ankle, an
open fracture, a stab in the belly...). Wounds swell the day after, bleed on
after a fight, may get infected, heal at each tissue's own pace, and leave
scars, a badly set bone, a loose joint or chronic pain. A forecast shows what
they will be able to do in a week, a month and a year.

Newest of all: **profiling the 1500 v 1500 battle** (stage 4 of
"Docelowy model postaci", the last one). The quick battle has a **Profile
1500 v 1500** button: a big battle on a fixed script (marching, the melee up
close, four bursts where every close-up soldier loses a limb at the same
moment, the middle distance, the whole field) that measures separately where
each frame's time goes (combat rules, rebuilding meshes, debris physics, the
graphics card) and shows a report with percentiles. It then suggests cutting
limits for your PC, which one button saves. The cutting budget now covers all
of the cutting work, so a burst stays within it. See `docs/PROFILING.md`.

Before that: **textures 1024 x 512** (stage 3 of "Docelowy model
postaci"). The shared sheet every soldier is painted from is now twice as
sharp, with the field sizes of Dominika's table (face 64 x 64, breastplate
128 x 128, blade 32 x 96...), and its mask also says how rough and how
metallic each pixel is and how strongly it takes the soldier's colours, so
metal catches the light. Eyes and ears have shared fields of their own, the
belly and seat have a back, bare feet have soles. Further away the game reads
smaller copies of the sheet (512 x 256, 256 x 128, 128 x 64), and the mask's
copies never mix skin with metal. Cut faces (bone, flesh, metal, wood, now
also leather and cloth) moved to the small 256 x 256 atlas with the wound
marks. All three textures take 4.25 MiB (5.67 MiB with the copies). See
`docs/TEXTURES.md`.

Before that: **injuries in 3D and the cutting rules** (stage 2 of
"Docelowy model postaci"). Wounds now leave marks on the body and on armour
(cuts, gashes, bruises, dents, holes), a lost finger leaves a stump, a hurt leg
limps and a useless arm hangs. A cut-off limb is cut where the dice said only
when Dominika's rules allow it (big enough on screen, few enough triangles, room
in the frame); otherwise it comes off at the joint. Every soldier keeps an
injury record, so zooming out and back in shows the same cut, the same
cross-section and the same lost gear, and nothing falls twice. In battles,
debris follows the rules too (32 moving pieces, then shared drawing). See
`docs/INJURIES_3D.md`.

Before that: **the target 3D model with levels of detail** (stage 1 of
"Docelowy model postaci"). Close up, a soldier now has a real face (eyes,
ears, nose, jaw, hair or a beard), hands with a thumb and four fingers that
can each be cut off, and armour as solid plates, helmets, bracers, gauntlets,
greaves and boots. Further away the same soldier is drawn simpler, in four
levels (LOD0 568 triangles for the body, LOD1 288, LOD2 192, LOD3 72), each
exactly by Dominika's tables. See `docs/MODEL_LOD.md`.

Latest: **gear quality and wear** (steps 1 and 2 of "Gradacja ekwipunku").
Every weapon, shield and armour piece now has a quality from Q0 (ordinary)
to Q5 (masterwork) besides its metal, and fights wear it down part by part:
plates dent, mail loses rings, straps snap and the breastplate falls off,
edges go dull, blades and hafts break, shields splinter. The Armoury has a
quality list for every piece. See `docs/GEAR_QUALITY.md`, and
`docs/GEAR_GRADES.txt` for how 72 versions of a sword, a mail shirt and a
breastplate compare.

The earlier steps are still in the menu: the quick battle (any two armies of
up to 1500 a side), the duel arena, blade mode and the text combat simulator.

## How to play (Windows)

1. Unzip **Game3D-windows.zip** anywhere (right-click it, **Extract All...**).
2. Double-click **Game3D.exe**.
3. The first time, Windows may show a blue box saying *"Windows protected your
   PC"*. That's because the game isn't signed by a known company. Click
   **More info**, then **Run anyway**. It only asks once.

That's all: no installer, no Godot needed. Press **F11** (or Alt+Enter) to
switch between a window and full screen, or pick it in **Options**.

Your campaign is saved by itself in `%APPDATA%\Game3D\`: your company (its
soldiers, gear, stores, metal and smiths) in `company.dat` and the medals in
`campaign.cfg` (paste `%APPDATA%\Game3D` into the address bar of a File
Explorer window to find it). Delete both files, or press **Start over** in
the campaign, to begin again. Your Armoury designs
are saved next to it, in `designs.cfg`; delete that file to forget them all.
The Options are in `settings.cfg` in the same folder.

The game needs a graphics card that does OpenGL 3.3, which almost every PC
from the last ten years has.

## How to open the project in Godot (to change things)

1. Download **Godot 4.7** from https://godotengine.org/download/windows/
   (the normal version, not the ".NET" one). It's a zip with a single program inside.
2. Unzip it anywhere and double-click the Godot program.
3. In the Project Manager, click **Import**, go into this `game3d` folder,
   pick `project.godot`, and confirm. (If you already imported an earlier
   step, import this new folder too; it's a separate copy.)
4. The first time, Godot spends a few seconds importing the textures.
5. When the editor opens, press **F5** (or the ▶ Play button, top right).

### Making the .exe yourself

1. In the Godot editor: **Editor** menu, **Manage Export Templates...**,
   **Download and Install** (about 1 GB, only once).
2. **Project** menu, **Export...**. The **Windows Desktop** preset is already
   set up (one .exe with everything inside, with the game's icon).
3. Click **Export Project...**, untick **Export With Debug**, pick a folder,
   and save as `Game3D.exe`.

## The menu

| Button | What it does |
|---|---|
| **Campaign** | The autobattler: eight battles, each with its own enemy army and gold to spend. |
| **Armoury** | The character editor: give your own regiments their weapons, shields and armour. |
| **Quick battle** | Two armies of 500 clash on a field (you can pick other sizes and units). |
| **Watch a duel** | Red against Blue in the arena. The fight is rolled with the Step 1 dice, then acted out in 3D. |
| **Blade mode** | Three standing targets, crates, a barrel and a straw dummy. Drag the mouse to cut through anything. |
| **Combat simulator (text)** | The Step 1 fight-log screen, unchanged (duels, skirmishes, big battles, tuning). |
| **Character sheet** | A person's card: their whole body, every wound, and what they can still do (see below). |
| **Options** | Screen size, full screen, pixel size and the turning camera (see below). |
| **Quit** | Closes the game. |

## Options

Every change is used straight away and saved for next time. The arena behind
the panel shows the pixel size and the turning camera as you change them.

| Option | What it does |
|---|---|
| **Display** | **Window** or **Full screen**. **F11** (or Alt+Enter) switches too, anywhere in the game. |
| **Resolution** | In a window: the window's size. In full screen: the size the game is drawn at, stretched to fill your monitor. **Monitor** uses your monitor's own size (the sharpest; in a window it maximises the window); a smaller size makes buttons and text bigger and runs faster on a slow PC. |
| **Pixels: Arena, menu, Armoury** | How big each game pixel is on screen in the menu, the duel arena, the Armoury and blade mode: 1 is sharp, 6 is very chunky (3 at first). |
| **Pixels: Battlefield** | The same for the quick battle and the campaign (2 at first, so far-away soldiers stay readable). |
| **Camera turns by itself** | In the menu, the duel arena and the Armoury the camera slowly circles the fighters when you leave the mouse alone for 3 seconds. Untick it to keep the camera still. |
| **Turn speed** | How fast it circles (0.25x to 3x). |
| **Defaults** | Puts every option back as it was at first. |

The **P** key and the **Pixels** buttons in the other screens change the pixel
size too, and the Options remember it.

## The campaign

The campaign opens on the list of battles. One **company** fights them all,
one after another: only its next battle can be fought, and the ones it has
won show their medal: **bronze** for a win, **silver** if more than 35% of
your soldiers were still standing at the end, **gold** for more than 60%.

How you get gold depends on the **difficulty**, picked at the top of the
battle list (you can change it at any time):

| Difficulty | Gold |
|---|---|
| **Easy** | Every battle pays its gold before you plan it. What you don't spend, and your survivors, are extra. |
| **Medium** (a new campaign starts here) | Gold only from loot: you start with the first battle's gold, then only a won battle brings gold (the list shows how much). A lost battle brings nothing. Stuck? Switch to Easy and the battle you are on pays its gold at once. |

The soldiers who survive a won
battle spend three weeks in camp, where their wounds heal the way they do on
the character sheet: most mend, a few die of them, some keep something for
good (a badly set bone, a stiff joint, a scar), lost hands stay lost, and
those not yet fit sit out the next battle ("20 of 20 (3 healing)" in the
shop). They go on with their gear as the battle left it; the gear of the
fallen goes to the stores. Between battles the **smithy** mends and sharpens it (see below
and `docs/CAMPAIGN_COMPANY.md`). Lose a battle and nothing is lost: you try
it again with the company as it was.

### Planning your army

You see the field from above: the enemy army stands on the far side (its
regiments are labelled in blue), and the yellow box near you is where your
army may stand.

1. On the left is the shop with your gold. Click a unit, for example
   **Spearmen (20)**. Each click buys a whole regiment (20 spearmen here).
2. Move the mouse over the yellow box: a green rectangle shows where the
   regiment would stand (red means it doesn't fit there or you can't afford it).
3. Click to place it. You keep holding the same unit, so you can click again
   to place another; right-click (or Esc) to stop.
4. Click a regiment that is already placed to pick it up and move it.
   Right-click it to send it away: a regiment you bought for this battle
   goes home and you get its gold back; one that has fought before waits in
   the reserve.
5. The shop's **Company** tab lists your regiments that have fought, with
   how many are left and how whole their gear is ("Spearmen: 16 of 20, gear
   82%"). Click one to place it; **+4: 18g** fills it up with new recruits.
   **Line up** puts all your regiments in rows across the yellow box.
6. When you're happy, press **Fight!** (or Enter).

| Unit | Regiment | Gold | Good to know |
|---|---|---|---|
| Levies | 30 | 75 | Cheap and many, but untrained. |
| Spearmen | 20 | 90 | Long reach: they strike first. |
| Swordsmen | 20 | 80 | Mail and shields; the all-rounders. |
| Axemen | 20 | 75 | Strong, light armour; axes cut limbs off. |
| Macemen | 20 | 80 | Maces and hammers get through armour. |
| Cutthroats | 20 | 70 | Quick and hard to hit, hardly any armour. |
| Berserkers | 15 | 60 | Huge and fearless, no armour. |
| Knights | 10 | 90 | Steel from head to toe, the best fighters, few. |

The prices were measured, not guessed: a test lets every unit type fight the
same mixed army and counts how many it takes to win (64 knights, 148
swordsmen or 238 levies), so a regiment's price matches how much it helps.
Some units still do better against some enemies (try macemen against the
knights of battle 7).

Your own designs from the Armoury are on the second tab of the shop, **Your
designs**: click one and place it like any other regiment. The **Armoury**
button in the bottom bar takes you to the Armoury, and its **Back to the
campaign** button brings you back to the same battle with your army still in
place. (Regiments you already bought keep their soldiers and gear when you
change their design; new regiments and new recruits get the new gear.)

### The smithy

**Smithy** (bottom bar, or the Company tab) opens the smithy between two
battles. You spend gold, metal (copper, bronze, iron, steel) and smith hours
(every smith works 60 hours before each battle):

- Pick a regiment at the top of the middle column: each row is one kind of
  item, how whole it is and how sharp; **Sharpen** and **Mend** do that row
  (hover to see what it takes). **Do all the work** does everything it can.
- **Smiths** (left): their skill decides how well they make things (skill 4
  usually makes "fine" Q2 work); they get better with work. Hire more there.
- **Stores** (right): spare gear. **Give** hands it to the picked regiment,
  **Mend** mends it, **Melt** turns it back into half its metal.
- **Make new gear** (bottom right): pick the item, the metal and the smith.
- **Buy 10 kg** (top): the market's metal.
- **Back to the campaign** (or Esc) goes back to planning.

### Watching

The battle is the same as the quick battle below (same camera keys). Your
army is Red. **Change army** takes you back to planning at any time, **Watch
again** replays the same battle. When it's over, a box tells you who won, the
medal, and your losses, with **Next battle**, **Change army**, **Watch again**
and **All battles**.

Each new try rolls new dice, so the same army can win one time and lose the
next if the fight is close. Where you look matters a little too: soldiers
close to the camera (drawn in full) get the detailed dice instead of the
quick tables.

## The Armoury (the character editor)

Click **Armoury** in the menu, or the **Armoury** button while you plan a
campaign battle. The fighter in the middle wears whatever you pick, straight
away. Right-drag to turn the camera around him, the mouse wheel zooms.

1. **Your designs** (top left) is the list of your own regiments. The first
   time, one is made for you ("My swordsmen"). **New** makes another one,
   **Copy** copies the one you are on, **Delete** removes it (click twice).
   Click a name in the list to open that design.
2. **Name**: type any name. It's what the campaign shop calls the regiment.
3. **Soldiers**: who wears the gear. This picks their training (weapon
   skill, dodging), their usual build, and how many there are in a regiment
   (30 levies, 20 swordsmen, 10 knights...). Gear doesn't teach anyone to fight:
   levies in full steel are much harder to hurt, but still fight like farmers.
   Picking another unit type also puts the build sliders back to its usual build.
4. **Build**: three sliders, from 0.70 to 1.50 (1.00 is an average person).
   They change the fight and the body you see:

   | Slider | In a fight | On the body |
   |---|---|---|
   | **Strength** | harder blows: more broken bones and deeper cuts, also through armour | broad shoulders, a deep chest, thick arms |
   | **Agility** | dodges more often and strikes sooner | leaner and longer-legged (taller) |
   | **Toughness** | stands more pain before giving up or fainting | a thick neck, a heavy middle, thick legs |

   The number turns green above the unit type's usual build and red below it;
   **Usual build** puts it back. The fighter shown has exactly these numbers;
   in battle each soldier of the regiment is rolled a little around them (as
   much as the unit type usually varies), so a regiment still doesn't look
   copy-pasted. Stronger soldiers cost more in the campaign: the price is
   measured again after every change. In the shop a design with an unusual
   build says so, e.g. "Swordsmen (very strong, quick) with ...".
5. **Gear** (right): one list per slot. First the weapon and its metal, then
   the shield, then the armour and clothes in five tabs by where they are
   worn: **Head**, **Body**, **Arms**, **Legs**, **Feet** (each tab says how
   many pieces are worn there). Clothes are layered as in Dwarf Fortress: a
   shirt under a tunic, a vest or coat over it, then padding, mail and plate;
   braies under trousers, socks under shoes or boots. A soldier with nothing
   on shows bare skin. Metal pieces have a second
   list: copper, bronze, iron or steel (steel protects best). The last list
   on each line is the **quality**, Q0 (ordinary) to Q5 (masterwork): better
   work lasts longer (up to 1.35 times), and adds a little where it counts (a
   weapon misses less, armour leaves fewer gaps, a shield blocks more; at most
   5 percentage points). The shield's second list is its rim: none, or a metal
   rim that takes half of the wear. **all:** at the top gives every piece one
   quality. Pick **none** to take a piece off. Hover over a piece in an open list to see what it stops.
   Weapons marked "2 hands" leave no hand free for a shield, so the shield
   list goes grey.
6. **Give them their usual gear** puts back what that unit type normally
   carries.

Everything is saved by itself as you click (a small green "saved" flashes).

Under the gear, the bars show how much cutting force the armour stops on each
part of the body (on average, counting the gaps), and the line below sums up
the whole body and how much the armour slows dodging down. The info line under
the lists tells the picked piece's quality, weight and how many points each
of its parts can take. The weapon line at the bottom says what kind of blows
the weapon deals, its reach, how fast it is and its weight (heavier copper
recovers a little slower).

**Wear**: in battle every blow wears the gear it meets. Each part has points
(more for better metal and better work); at 70 % and 30 % left it works a
little worse (85 %, then 60 %), and at 0 it is gone: a torn spot leaves that
part of the body bare, snapped straps make the piece fall off, a broken blade
or haft leaves the soldier with his fists, a split board ends the shield.
Edges also go dull, separately. The duel log says it in grey ("Bran's steel
breastplate is dented at the chest"), the battle report and the character
sheet list what is worn. Designs and shop regiments always start new.

**Campaign price** (bottom left): after every change, 300 of your soldiers
fight practice duels against soldiers of a mixed army, which takes about a
second. The standard soldiers of the same type fight the very same duels, and
the price goes up or down from the shop price by how much better or worse your
design did. So the usual gear costs about the shop price, levies in full steel
cost about two and a half times as much, and knights in rags almost nothing.

The pricing rule was checked against real field battles, the same way the shop
prices were measured (how many soldiers it takes to beat a mixed army of 150):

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
hatchets (priced dear). The practice duels see big changes of gear a little
less sharply than real battles do.

| Button | What it does |
|---|---|
| **Swing** (or **Space**) | Shows one of the weapon's attacks. Click again for its next attack. |
| **Block** | A shield block, or a parry if there is no shield. |
| **New face** | Another face for the fighter shown here. In battle every soldier gets his own face, colours and build anyway. |
| **LOD** (or **L**) | Shows the fighter at the next level of detail (LOD0 close up, LOD1, LOD2, LOD3 very far away) with his number of triangles. |
| **Try in a duel** | Opens the duel arena: one of your soldiers against a random soldier. The duel's **Armoury** button brings you back. |
| **Menu** / **Back to the campaign** (or **Esc**) | Leaves the Armoury. |

In **Watch a duel** your designs are in the Red and Blue lists too (they start
with "yours:"), so you can also put two of your designs against each other.

## The quick battle

The battle starts as soon as the scene opens: Red at the front, Blue across
the field. The regiments march towards each other, charge when they are about
11 metres apart, and then every soldier picks an opponent and fights. Up to
16 soldiers closest to the camera (about 7 m or nearer) are drawn in full
(LOD0), the next up to 64 a little simpler (LOD1), and everyone further away
simpler still (LOD2, LOD3). The fight log at the bottom left tells you what
the dice decided for the soldiers drawn in full.

| Control | What it does |
|---|---|
| **W A S D** or arrow keys | Move the camera over the field. |
| **Q / E** | Turn the camera. |
| Right mouse drag | Look around (turn and tilt). |
| Middle mouse drag | Move the camera. |
| Mouse wheel | Zoom in and out. Zoom in close for the full-detail fighters. |
| Left click on a soldier | Follow him. A card at the top left shows his name, gear and wounds. Click the ground or press **Esc** to stop. |
| **Auto camera** (or **C**) | The camera flies to where the fighting is thickest or where a limb just came off, and slowly circles it. |
| **Pause** (or **Space**) | Stops and restarts the battle. |
| **x½ x1 x2 x4** | Battle speed. |
| **Pixels** (or **P**) | How chunky the pixels are (1 to 6; remembered, also in **Options**). |
| **New battle...** | Pick the size and the units of each army and the seed, then press **Start battle**. |
| **Replay** (or **R**) | The same battle again from the start. |
| **N** | A new random battle with the same armies. |
| **Menu** (or **Esc**) | Back to the menu. |

Along the top: how many soldiers of each side are still fighting, the battle
clock, and below that how many are down (wounded on the ground) or dead, how
many limbs were cut off, and how many soldiers are drawn at each level of
detail right now (LOD0 / LOD1 / LOD2 / LOD3).
When one side has nobody left fighting, a banner shows the winner, the
losses, and the three soldiers with the most kills.

Army sizes go from 50 to 1500 a side. 300 a side should run on any PC; 1000
or more a side is a big battle and wants a recent processor. The "mixed army"
choices use the shares in `data/unit_types.gd` (levies and spearmen are most
common, knights and berserkers rare); the other choices fill a whole army with
one unit type.

**Profile 1500 v 1500** (at the bottom of **New battle...**) plays a 1500 v
1500 battle on a fixed script for about 2.5 minutes while it measures every
frame; don't touch anything (Esc stops it). The report then fills the screen
and is saved in `%APPDATA%\Game3D\profile\`. **Use the suggested limits on
this PC** saves the cutting limits it found for your PC; **Back to the spec's
limits** goes back to 2 solids and 2 ms. See `docs/PROFILING.md`.

## Watching a duel

The fight log at the bottom tells you what the dice decided; the arena shows
it. When a limb comes off, the game slows down for a moment so you can see the
cut.

| Control | What it does |
|---|---|
| **Red / Blue** lists | Pick the unit type for each side, or leave "random". Your Armoury designs are at the bottom of the lists ("yours: ..."). |
| **Seed** | The number behind all the dice. The same seed and units always give the same fight. |
| **New fight** (or **N**) | A new seed, a new fight. |
| **Replay** (or **R**) | Plays the same fight again from the start. |
| **Pause** (or **Space**) | Stops and restarts the action. |
| **x½ x1 x2 x4** | Playback speed. |
| **Pixels** | Changes how chunky the pixels are (the retro look; remembered, also in **Options**). |
| Right mouse drag | Turns the camera around the fighters. |
| Mouse wheel | Zooms in and out. |
| **Menu** (or **Esc**) | Back to the menu. |

When the fight ends, a banner shows who won and each soldier's wounds.
The two cards at the top show blood, pain and lost limbs as the fight goes.
**Health cards** on the banner opens both fighters' character sheets, with
every wound the fight gave them; Back brings you to the same fight again.

## The character sheet (body and health)

Open it from the menu (**Character sheet**, three random people) or after a
duel (**Health cards**, the two fighters). Everything here is for trying
things out: nothing you do on this screen changes a campaign or a saved game.

| Part of the screen | What it does |
|---|---|
| **Body / Skeleton / Organs / Nerves** | What the body map shows. Nerves shows how well the brain's signal reaches each part: cut the spinal cord and everything below it turns red. |
| The body map | The person facing you (their right side is on your left), with close-ups of the head, hands and feet. Green is healthy, yellow hurt, red badly hurt, a dashed outline lost. Click a part to pick it. |
| Middle panel | The picked part: its tissues from the outside in, each with a slider (100% healthy, 0% destroyed) and, while it heals, how it is doing ("swollen, mends to whole again in about 14 days"); **Cut off** and **Heal** (at once); what it takes part in; and what happened to it, with its course. At the bottom: pain, tiredness, fever and blood today. |
| **Time and care** (top right) | The day of their story. **+6 hours**, **+1 day**, **+1 week**, **+1 month** let time pass. Pick the care (**No care**, **Basic care**: bandage and splint, **A healer**) and what they do (**Bed rest** heals fastest, **Hard work or fighting** can tear a healing joint again). Pick an accident and press **Happen** (it happens on the side of the part you picked). Below: what time brought. |
| **Recovery forecast** | What they can do now, in a week, a month, three months and a year, if all goes well. |
| **Why** | Click any bar on the right and it says what lowers it, down to the tissue, for example "lost right index finger". The underlined words are links. |
| **Limited now** | Everything that doesn't work fully, worst first. |
| **What they can do** | Walking, running, fighting with one or two hands, holding a shield, heavy work, fine handwork and more, from 0 to 100%. "can't" means a minimum isn't met (a weapon needs a power grip of at least 55%). |
| **Body functions** | Power and precision grip, arm and leg movement, balance, sight, breathing and the rest, with R and L bars for the two sides. |
| **Overall health** | One number for the whole person, at the top. |
| **New person** / **Reset body** | Someone new (with their own past: old breaks, lost teeth, a weak eye...), or undo everything you tried. |
| Tabs | **Profile** (who they are, build, health in short), **History** (everything that happened to their body), **Skills** and **Equipment** (a fighter's skills and gear). Trades, belongings and **Relations** come with stage 3. |

Try this: pick the right index finger, press **Cut off**, then click the
"precision grip" R bar. It drops to 70% while the L bar stays at 100%, and the
Why box says why.

And this: click the right forearm, pick "Broke a forearm on the rocks" and
press **Happen**. Choose **Basic care**, then press **+1 day**: the swollen
forearm is worse than right after. Press **+1 month** a few times and watch
the skin close with a scar and the bone knit. Press **Reset body** and do the
same with **No care**: the wound may get infected, and the bone heals badly
set. Cut off a hand with **No care** and press **+6 hours** to see why care
matters after a fight.

## Blade mode

| Control | What it does |
|---|---|
| Left mouse drag | Draws a line; everything under the line is cut along it, at whatever angle you drew. |
| Right mouse drag | Turns the camera. |
| Mouse wheel | Zooms in and out. |
| **Space** | Slow motion on and off. |
| **R** | New targets. |
| **P** | Pixel size (remembered, also in **Options**). |
| **Esc** | Back to the menu. |

Pieces can be cut again after they fall, as many times as you like.

## How the dice drive the 3D

The duel is rolled first, tick by tick (1 tick = half a second), exactly like
the text simulator. Then the scene plays the events back:

- An attack starts its swing a moment before the tick when it lands.
- Armour that stops the blow throws sparks; a blow that cuts flesh sprays blood.
- The hit body part decides the flinch (head, body, arm, leg).
- A severed limb is cut along a plane through that limb, tilted by the rolled
  angle, at the rolled spot along the limb. The piece falls with physics and the
  stump keeps bleeding. (In a battle the cutting rules may take it off at the
  joint instead, see `docs/INJURIES_3D.md`.)
- Wounds that take nothing off leave marks on the body or the armour, and a
  hurt leg or arm changes how he stands.
- Falling, passing out, dying and dropping a weapon or shield are all acted out.

In the battle it works the same way, one quarter second at a time: the army
simulation runs a step ahead of what you see, and every blow it rolls is acted
out a moment later, by a full fighter close to the camera or by a crowd
figure further away (crowd figures swing, fall, sit, lose limbs and drop their
weapons too, just more simply).

`docs/COMBAT_RULES.md` has the details (section 8 is about the duel in 3D,
section 9 about armies).

## Changing things

| Want to change | Where |
|---|---|
| Unit prices, regiment sizes, the campaign battles, their gold and enemy armies | `data/campaign.gd` (then run `tests/campaign_check.gd` to see if every battle can still be won) |
| What each battle's win brings on Medium (its `loot`) | `data/campaign.gd` (then run `tests/campaign_run.gd -- 4 medium dice=0`, `dice=1`... to see if a simple player still wins) |
| The difficulties (their names and texts, which one a new campaign gets) | `DIFFICULTIES` and `DEFAULT_DIFFICULTY` in `data/smithy_data.gd` |
| Medal limits, what the campaign screens say | `scenes/campaign.gd` |
| The company and the smithy: metal prices, the market, loot, smith hours, job hours, making times, smiths' skill, who goes home after a battle | `data/smithy_data.gd` (see `docs/CAMPAIGN_COMPANY.md`; then run `tests/campaign_run.gd`) |
| The smithy screen | `scenes/smithy.gd` |
| Combat rules and numbers | the `data/` folder (see `docs/COMBAT_RULES.md`) |
| How injuries heal: speed per tissue, care, rest, infection, bleeding after a fight, the accidents on the character sheet | `data/healing_data.gd` (see `docs/BODY_MODEL.md`; then run `tests/body_tests.gd`) |
| Soldier looks: skin, hair, team colours, which armour shows | `fighter/fighter_look.gd` |
| How strength, agility and toughness change the body | `shape_of()` in `fighter/fighter_look.gd` |
| The build sliders' range | `STAT_MIN` and `STAT_MAX` at the top of `data/designs.gd` |
| The Options: their defaults, ranges and the resolution list | `ui/game_settings.gd` (the screen itself is `scenes/options.gd`) |
| The Armoury screen | `scenes/armoury.gd` |
| The Armoury's armour slots, its tabs and metals | `ARMOUR_SLOTS`, `REGIONS` and `METALS` at the top of `data/designs.gd` |
| Clothes every unit type wears (tunic and trousers) | `CLOTHES` in `data/unit_types.gd` |
| Which texture each armour piece or garment puts on each body part | `LOOKS` and `BARE` in `fighter/fighter_look.gd` |
| Quality levels: durability, bonus, work time, trade value; condition steps; sharpness | `data/gear_quality.gd` (see `docs/GEAR_QUALITY.md`) |
| What each weapon, shield and armour piece is made of (parts, points, weight) and how fast blows wear them | `data/gear_parts.gd` (`WEAR` at the bottom) |
| Metals: edge, armour, durability, weight, hardness | `data/material_data.gd` |
| How the Armoury prices a design (how many practice duels, how steep) | `combat/design_rater.gd` (then run `tests/price_designs.gd -- field` to check against real battles) |
| Body proportions and joints | the `JOINTS` and `PARTS` lists at the top of `fighter/fighter_model.gd` |
| Swing, block and fall poses | `fighter/poses.gd` (angles in degrees, one line per pose) |
| Weapon and shield shapes | `fighter/weapon_models.gd` |
| The arena | `arena/arena.gd` |
| Army sizes and unit choices in the battle menu | `SIZES` and `MIXES` at the top of `scenes/battle.gd` |
| The mixed armies | `ARMY_MIXES` at the bottom of `data/unit_types.gd` |
| How regiments line up, march and charge; walking speed; fighting distance | the numbers at the top of `combat/field_battle.gd` |
| When a soldier is drawn at which level of detail, and how many at most | `data/lod_rules.gd` (see `docs/MODEL_LOD.md`) |
| Wound marks, the cutting rules, limping, debris limits | see the table in `docs/INJURIES_3D.md` |
| The cutting limits (solids rebuilt per frame, the budget in microseconds) | `REBUILDS_PER_FRAME` and `BUDGET_USEC` at the top of `fighter/cut_queue.gd` (a PC with saved limits uses those instead) |
| The profile's script: how long each part lasts, the bursts and their limits | the numbers at the top of `profiling/profile_run.gd` (see `docs/PROFILING.md`) |
| The textures: field sizes, roughness and metal per material, how shiny metal looks | `tools/make_textures.py` (`PROPS`, then run it) and `metal_amount` in `fighter/atlas.gdshaderinc` (see `docs/TEXTURES.md`) |
| The shapes of the body parts (close up and middle distance) | `fighter/body_models.gd` |
| Armour plates, helmets, bracers, gauntlets, greaves, boots and high boots, and the hanging cloth's shapes | `fighter/armour_models.gd` (how cloth swings: `_update_cloth` in `fighter/fighter_model.gd`) |
| The field, trees, rocks, hills, sky and fog | `army/battlefield.gd` |
| Blood and sparks | `fx/effects.gd` |

The pixel textures are made by `tools/make_textures.py`, which cuts the face,
tunic, trousers, boots and hatchet straight out of `art/concept_levy.jpg` and
draws the rest in the same style. You don't need to run it: the finished
textures are already in `art/textures/`. If you ever want to, it needs Python 3
with numpy and Pillow (`python tools/make_textures.py`), and then open the
project in Godot once so it imports the new pictures.

## What's where

```
scenes/    the menu, the campaign, the Armoury, the battle, the duel, blade mode, the Options
           and the character sheet (start here)
  campaign.gd        planning, fighting and results (builds on battle.gd)
  smithy.gd          the smithy between campaign battles
  armoury.gd         the character editor
  options.gd         the Options screen
  character_sheet.gd the body and health card
body/      the full body of every person (see docs/BODY_MODEL.md)
  anatomy.gd         the body plan, ready to use
  body_profile.gd    one person's own body, wounds and history
  body_functions.gd  what a body can still do, and why
  healing.gd         how injuries go on over time: healing, infection, bleeding, accidents
  body_map.gd        the body picture of the character sheet
  meter_list.gd      its bars
army/      drawing whole armies
  crowd_renderer.gd  draws every soldier not drawn in full (LOD1-LOD3) in a few draw calls
  crowd_mesh.gd      the crowd's meshes at each level, made from the full fighters
  crowd.gdshader     moves and animates the crowd on the graphics card
  battlefield.gd     the field, trees, rocks, hills, banners, light and fog
  ground.gdshader    grass and trampled earth
  rts_camera.gd      the battle camera
slicing/   the free-angle mesh slicer
  convex_piece.gd    one solid piece; cutting it in two along any plane
  shape_kit.gd       builds boxes, limbs and prisms with textures
  slice_world.gd     cuts everything under a plane, sorts out what falls off
  slice_piece.gd     a piece in the scene
  slice_link.gd      what holds two pieces together
  chunk.gd           a loose piece that falls and tumbles (physics)
profiling/ measuring the 1500 v 1500 battle (see docs/PROFILING.md)
  frame_profiler.gd  times every frame, percentiles, the CSV, the saved cutting limits
  profile_run.gd     the fixed script, the bursts, the report and its suggestion
fighter/   the soldiers
  fighter_model.gd   body, joints, animation, severing, at each level of detail
  body_models.gd     the shapes of the body parts (LOD0, LOD1)
  armour_models.gd   armour solids built round the body
  fighter_look.gd    random looks from the soldier's gear
  poses.gd           every pose
  weapon_models.gd   weapons and shields (LOD0-LOD3)
  fighter.gdshader   colours each soldier from one shared texture
  atlas_textures.gd  loads that texture, its mask and the small atlas (docs/TEXTURES.md)
  atlas.gdshaderinc  how the shaders read them (groups, roughness, metal, smaller copies)
arena/     the arena, torches, camera and the retro pixel filter
fx/        blood, stump bleeding, sparks, blood pools
art/       the concept art and all textures
tools/     the texture generator (optional)
data/      all the combat numbers (from Step 1), the campaign (campaign.gd),
           your Armoury designs (designs.gd: slots, saving, loading),
           gear quality and parts (gear_quality.gd, gear_parts.gd)
           the human body (human_anatomy.gd: parts, tissues, functions),
           how injuries heal (healing_data.gd)
           and the levels of detail (lod_rules.gd)
combat/    the rules engine (from Step 1); field_battle.gd moves the armies;
           design_rater.gd prices Armoury designs with practice duels;
           gear.gd is everything about one item (points, wear, cover, sharpness);
           company.gd is the campaign's company (survivors, stores, smithy jobs)
ui/        the Step 1 text simulator screen, the F11 full-screen key, and the
           saved Options (game_settings.gd)
export_presets.cfg  the Windows .exe settings (and a Linux build used for tests)
icon.png, icon.ico  the game icon (made by tools/make_icon.py)
tests/     automatic checks (optional, see below)
docs/      the rules guide (COMBAT_RULES.md), the body model (BODY_MODEL.md),
           the 3D model with its levels of detail (MODEL_LOD.md), injuries in 3D
           and the cutting rules (INJURIES_3D.md), the textures (TEXTURES.md),
           the profiling (PROFILING.md, with the build machine's reports in
           PROFILE_RESULTS_CPU.txt and PROFILE_RESULTS_WINDOW.txt)
           and gear quality and wear
           (GEAR_QUALITY.md, with the comparison in GEAR_GRADES.txt),
           the company and the smithy (CAMPAIGN_COMPANY.md)
```

## Ideas for later

Gear: the "two prices" idea (making a recruit's gear in the smithy instead
of buying it with him), smiths' wages and selling the stores; and, since the
survivors carry over, the campaign's pay could be lowered to keep it hard
(see `docs/CAMPAIGN_COMPANY.md`).

The full character model goes on in stages: 2. how injuries heal, worsen and
scar over days; 3. life outside combat (work, needs, mood, relations: a
carpenter who hurts their main hand takes lighter work, gets help, and comes
back when it heals); 4. ideas for showing all that in 3D.

All four stages of the 3D model are done (models and LOD, injuries and
cutting, textures, profiling 1500 against 1500). The profile found what to do
next for speed: build the close-up models over several frames or ahead of
time (each takes 20 to 30 ms, the stutter when the camera swoops in), and
merge each close-up model's pieces into one mesh until something is cut off
(16 close-up soldiers make about 2,300 draw calls). See `docs/PROFILING.md`.

- Morale: today nobody runs away, so most of the losing side dies. Regiments
  that break and flee would make battles shorter and less bloody, and give
  generals something to plan for.
- Orders before the battle: hold, flank, wait for the others.
- Archers and horsemen.

## Automatic checks (optional)

From a terminal in this folder, with Godot on your PATH:

```
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/body_tests.gd
godot --headless --path . --script res://tests/lod_tests.gd
godot --headless --path . --script res://tests/injury_tests.gd
godot --headless --path . --script res://tests/texture_tests.gd
godot --headless --path . --script res://tests/profile_smoke.gd
godot --headless --path . --script res://tests/slicer_tests.gd
godot --headless --path . --script res://tests/scene_smoke.gd
godot --headless --path . --script res://tests/field_tests.gd
godot --headless --path . --script res://tests/battle_smoke.gd
godot --headless --path . --script res://tests/campaign_smoke.gd
godot --headless --path . --script res://tests/armoury_smoke.gd
godot --headless --path . --script res://tests/options_smoke.gd
godot --headless --path . --script res://tests/gear_tests.gd
godot --headless --path . --script res://tests/clothing_tests.gd
godot --headless --path . --script res://tests/cloth_tests.gd
godot --headless --path . --script res://tests/company_tests.gd
godot --headless --path . --script res://tests/smithy_smoke.gd
godot --headless --path . --script res://tests/campaign_run.gd
godot --headless --path . --script res://tests/gear_grades.gd
godot --headless --path . --script res://tests/price_designs.gd
godot --headless --path . --script res://tests/campaign_check.gd
godot --headless --path . --script res://tests/price_units.gd
```

They check the combat rules, the body model and the character sheet
(`body_tests`: one lost finger changes only that hand, nerves, organs,
teeth, saving, wounds from real fights, the sheet's buttons, and the course
of injuries: an open fracture over months, infections with and without care,
bleeding after a fight, wounds from a big battle under the camera), the 3D model's
triangles at every level of detail against Dominika's tables (`lod_tests`,
also that armour hides the body and fingers come off one by one), injuries in
3D and the cutting rules (`injury_tests`: the spec's four trials, every rule
and its ready-made variant, zooming out and back in, debris limits), the
textures (`texture_tests`: the spec's field sizes, margins, the mask's
smaller copies that keep skin as skin and metal as metal, memory), the
profiler (`profile_smoke`: a short 100 v 100 profile with every part of the
script, four bursts with their limits, the report and the saved limits;
`tests/profile_battle.gd` is the full 1500 v 1500 run, a few minutes, run
it without `--headless` to measure the graphics card too, `-- write` saves the
results in `docs/`), the slicer (that every cut keeps the volume and
leaves closed, solid pieces), that duels and blade mode run, that the army
simulation gives the same battle every time for the same seed (and how fast it
runs with 1000 a side), and that a whole battle plays to the end, including
that every limb the dice cut off a full-detail soldier is acted out in 3D,
that the campaign can be played through (placing by clicks, fighting,
results, refunds, the reserve, reinforcing, a lost battle changing nothing), that the Armoury redresses the fighter, that its build sliders change the
numbers, the body and the price, that it prices and saves
designs and that they can be bought, placed and fought with in the campaign
and the duel (`armoury_smoke`, it uses its own save file, never your designs),
that the Options are saved, cleaned up when broken, and reach every screen
(`options_smoke`, also with its own save file), the gear rules (`gear_tests`:
the spec's breastplate numbers, old saves loading as Q0, wear, straps,
broken blades and shields, sharpness, and that detailed and quick fights wear
gear by about the same amount), the clothes (`clothing_tests`: every piece
has numbers, wear parts, a slot, a look and its textures, the layers are in
order, ordinary soldiers look exactly as before, old designs get their
tunic and trousers, the Armoury's tabs), the hanging cloth (`cloth_tests`:
triangles, which skirts are left out, that a cloak stays behind the legs and
out of the ground, that a skirt follows the knees, the crowd's meshes), the company (`company_tests`:
soldier records, healing and who goes home, what a won battle does,
mending, sharpening, making, the stores, metal, smiths, saving), the smithy's
buttons (`smithy_smoke`), a whole campaign with one company (`campaign_run`,
about half a minute), the 72 gear versions side by side
(`gear_grades`, about two minutes; `-- write` saves `docs/GEAR_GRADES.txt`),
how the Armoury's prices compare with the shop (`price_designs`, add `-- field`
for the real-battle check, about ten minutes), that every campaign battle can be won with its gold
(`campaign_check`, a few minutes), and what each unit is worth (`price_units`,
about ten minutes).

An exported game can't run those scripts, so it has a built-in check instead:
start an exported build with `-- --selftest` and it plays a campaign battle
and a duel, opens the fighters' health cards, the Armoury and the Options and quits with exit code 0 if all went well (only builds that
include the `tests` folder have it; the Windows .exe doesn't).
