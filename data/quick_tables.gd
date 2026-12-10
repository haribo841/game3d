class_name QuickTables
extends RefCounted
## Off-screen fights don't simulate armour layers and tissues. They use the
## same miss, block, parry and dodge rolls as fights on camera, but when a blow
## lands, the wound is one roll on the table below instead of the full body
## simulation. That is many times cheaper.
##
## How the wound roll works:
##   margin = force of an average blow with this attack (strength, weapon, skill)
##            minus the defender's average armour against that kind of attack
##            (for blunt blows: force x the share that gets through the armour)
## Find the last row whose first number is <= margin, then roll the outcome
## using that row's chances (out of 100).
##
## The results change the soldier's real body (a "maimed" soldier really loses a
## limb), so when the camera arrives they look exactly as the dice left them.
##
## You don't have to invent these numbers: press "Calibrate quick tables" in the
## game. It runs thousands of detailed fights, measures how often each outcome
## happens at each margin, and prints a new TABLE and WOUNDS to paste here.
##   nothing  the blow landed but did no real harm
##   light    a cut or bruise
##   serious  muscle cut through, a broken bone, an organ or an artery
##   maimed   a limb cut off
##   down     knocked out cold by a blow to the head
##   killed   dead on the spot (heart, brain, head off...)
## Fainting from pain and bleeding to death are not in the table: they happen
## by themselves as wounds add up, exactly as in detailed fights.

const OUTCOMES := ["nothing", "light", "serious", "maimed", "down", "killed"]

## How someone dies off-screen, depending on the attack type: [cause, chance]
const DEATHS := {
	"edge":   [["cut down", 6], ["throat cut", 2], ["decapitated", 1], ["skull split", 2]],
	"pierce": [["run through", 6], ["stabbed through the heart", 2], ["stabbed through the brain", 1]],
	"blunt":  [["skull crushed", 5], ["beaten to death", 3], ["broken neck", 1]],
}


static func row_for(attack_type: String, margin: float) -> Array:
	var table: Array = TABLES[attack_type]
	var chosen: Array = table[0]
	for row in table:
		if margin >= float(row[0]):
			chosen = row
	return chosen


# ============================================================================
# MEASURED NUMBERS. Press "Calibrate quick tables" in the game and paste its
# output over everything below this line.
#
# TABLES: one table per attack type. Each row:
#   [lowest margin for this row, then % chance of: nothing, light, serious, maimed, down, killed]
# WOUNDS: pain and bleeding of an average wound of each kind. "bleed" slowly
#   clots. "artery" is bleeding that never clots (arteries, stumps, organs);
#   artery_chance is how often a wound of that kind has it.
# ============================================================================

# Measured from 40435 blows that landed in 5000 detailed duels.
const TABLES := {
	"edge": [   # 12021 blows
		# min margin, nothing, light, serious, maimed, down, killed
		[-999.0, 47.1, 35.2, 16.0, 1.7, 0.0, 0.1],
		[5.5, 16.0, 56.0, 25.9, 2.0, 0.0, 0.1],
		[11.5, 6.2, 47.9, 40.0, 5.5, 0.0, 0.4],
		[18.0, 1.5, 24.6, 67.2, 6.2, 0.0, 0.5],
		[23.0, 0.2, 7.6, 81.1, 10.0, 0.0, 1.1],
		[29.0, 0.1, 3.0, 72.2, 18.9, 0.0, 5.8],
		[39.0, 0.0, 0.2, 45.4, 39.6, 0.0, 14.8],
	],
	"pierce": [   # 14976 blows
		# min margin, nothing, light, serious, maimed, down, killed
		[-999.0, 59.4, 30.7, 9.9, 0.0, 0.0, 0.0],
		[1.0, 22.3, 35.6, 41.8, 0.0, 0.0, 0.2],
		[10.5, 4.8, 20.3, 74.8, 0.0, 0.0, 0.1],
		[14.5, 0.9, 7.6, 91.5, 0.0, 0.0, 0.0],
		[18.0, 0.5, 3.6, 95.6, 0.0, 0.0, 0.3],
		[22.0, 0.0, 1.3, 96.3, 0.0, 0.0, 2.4],
		[27.5, 0.0, 0.1, 90.8, 0.0, 0.0, 9.2],
	],
	"blunt": [   # 13438 blows
		# min margin, nothing, light, serious, maimed, down, killed
		[-999.0, 56.3, 43.7, 0.0, 0.0, 0.0, 0.0],
		[5.5, 18.0, 82.0, 0.0, 0.0, 0.0, 0.0],
		[7.5, 1.0, 98.7, 0.3, 0.0, 0.0, 0.0],
		[11.0, 0.0, 95.6, 4.4, 0.0, 0.0, 0.0],
		[23.5, 0.0, 56.6, 41.8, 0.0, 0.9, 0.6],
		[32.0, 0.0, 34.3, 61.1, 0.0, 2.4, 2.1],
		[38.5, 0.0, 17.7, 75.2, 0.0, 3.2, 4.0],
	],
}

const WOUNDS := {
	"edge": {
		"light": {"pain": 6.7, "bleed": 0.13, "artery_chance": 0.00, "artery": 0.00},
		"serious": {"pain": 25.9, "bleed": 0.27, "artery_chance": 0.31, "artery": 1.10},
		"maimed": {"pain": 43.0, "bleed": 0.30, "artery_chance": 1.00, "artery": 2.17},
		"down": {"pain": 0.0, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
	},
	"pierce": {
		"light": {"pain": 6.0, "bleed": 0.12, "artery_chance": 0.00, "artery": 0.00},
		"serious": {"pain": 26.0, "bleed": 0.27, "artery_chance": 0.27, "artery": 1.21},
		"maimed": {"pain": 0.0, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
		"down": {"pain": 0.0, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
	},
	"blunt": {
		"light": {"pain": 3.9, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
		"serious": {"pain": 16.9, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
		"maimed": {"pain": 0.0, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
		"down": {"pain": 13.0, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
	},
}
