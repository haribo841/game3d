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

# Measured from 39829 blows that landed in 5000 detailed duels.
const TABLES := {
	"edge": [   # 12020 blows
		# min margin, nothing, light, serious, maimed, down, killed
		[-999.0, 48.6, 28.2, 21.0, 1.9, 0.0, 0.3],
		[5.0, 16.9, 47.4, 33.4, 1.6, 0.0, 0.6],
		[11.0, 6.5, 38.9, 49.7, 3.8, 0.0, 1.0],
		[18.0, 1.6, 18.9, 72.8, 5.6, 0.0, 1.0],
		[23.0, 0.2, 6.0, 82.5, 9.9, 0.0, 1.5],
		[29.0, 0.2, 1.6, 76.8, 17.2, 0.0, 4.2],
		[39.0, 0.0, 0.1, 51.2, 39.2, 0.0, 9.5],
	],
	"pierce": [   # 14568 blows
		# min margin, nothing, light, serious, maimed, down, killed
		[-999.0, 61.5, 25.0, 13.5, 0.0, 0.0, 0.0],
		[-0.5, 22.5, 37.3, 39.6, 0.0, 0.0, 0.5],
		[10.0, 5.4, 20.3, 73.2, 0.0, 0.0, 1.1],
		[14.5, 1.4, 7.4, 90.5, 0.0, 0.0, 0.6],
		[17.5, 0.6, 2.7, 95.8, 0.0, 0.0, 1.0],
		[21.5, 0.2, 0.8, 97.0, 0.0, 0.0, 2.0],
		[28.0, 0.0, 0.1, 93.9, 0.0, 0.0, 6.0],
	],
	"blunt": [   # 13241 blows
		# min margin, nothing, light, serious, maimed, down, killed
		[-999.0, 60.0, 38.5, 1.5, 0.0, 0.0, 0.0],
		[5.5, 17.5, 79.3, 3.2, 0.0, 0.0, 0.0],
		[7.5, 1.3, 94.4, 4.0, 0.0, 0.3, 0.0],
		[11.0, 0.0, 88.0, 11.6, 0.0, 0.3, 0.0],
		[22.0, 0.0, 45.0, 53.0, 0.0, 1.6, 0.4],
		[32.0, 0.0, 26.0, 70.4, 0.0, 2.2, 1.4],
		[38.5, 0.0, 15.0, 80.8, 0.0, 2.6, 1.6],
	],
}

const WOUNDS := {
	"edge": {
		"light": {"pain": 5.3, "bleed": 0.13, "artery_chance": 0.00, "artery": 0.00},
		"serious": {"pain": 26.7, "bleed": 0.43, "artery_chance": 0.30, "artery": 0.88},
		"maimed": {"pain": 40.3, "bleed": 0.40, "artery_chance": 1.00, "artery": 2.08},
		"down": {"pain": 0.0, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
	},
	"pierce": {
		"light": {"pain": 4.9, "bleed": 0.12, "artery_chance": 0.00, "artery": 0.00},
		"serious": {"pain": 26.9, "bleed": 0.43, "artery_chance": 0.22, "artery": 1.15},
		"maimed": {"pain": 0.0, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
		"down": {"pain": 0.0, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
	},
	"blunt": {
		"light": {"pain": 4.1, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
		"serious": {"pain": 18.7, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
		"maimed": {"pain": 0.0, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
		"down": {"pain": 15.8, "bleed": 0.00, "artery_chance": 0.00, "artery": 0.00},
	},
}
