extends RefCounted
## Static game data. Array positions are network ids: append only, never reorder.

enum El { FROST, ARCANE, FIRE, SHADOW, NATURE, LIGHTNING }
enum Shape { BOLT, ORB, ZONE, WALL, PRISM, BEAM, METEOR, WISP }
enum Rune { SPLIT, BOUNCE, CHAIN, EXPLODE, LINGER, ECHO }
enum Card { SKILL, LEVEL, RUNE, PASSIVE }
enum Phase { LOBBY, PICK, FIGHT, WON, LOST }
enum Foe { RUSHER, SHOOTER, SHIELD, BOMBER, SPLITTER, WARDEN, BELL_KING, LANCER, HEXER, FURNACE }
enum Ev { CAST, BLEND, EXPLODE, FOE_DIE, FOE_BLOCK, HURT, DOWN, REVIVE, WAVE, CLEAR, BOSS, PICKED, WON, LOST }

enum Mode { ARENA, DUNGEON }
enum Room { START, FIGHT, ELITE, TREASURE, SHRINE, BOSS }
enum Thing { NONE, CHEST, FONT, STAIRS }  # what stands in the middle of a room

## Names for the array positions that rules refer to.
enum Cls { SORCERESS, WARLOCK, DRUID, ARCHER, ALCHEMIST, CHRONOMANCER }
enum Skill { FROST_FAN, GLACIAL_ORB, BLIZZARD, ARCANE_VOLLEY, PRISM, ARCANE_RAY, EMBER_FLASK, FIRE_WALL, METEOR, SOUL_BOLTS, VOID_ORB, CURSE_GROUND, SPORES, BRAMBLE_WALL, WISPS, SPARK_BURST, STORM_BEAM, BALL_LIGHTNING }
enum Passive { POWER, HASTE, VITALITY, SWIFT, CATALYST, OVERFLOW, DEEP_CHAOS, LEECH, WARD, MEDIC, WIDE, LUCKY }

const SLOTS := 4
const MAX_LEVEL := 5
const MAX_RUNES := 2
const LAST_WAVE := 12
const BOSS_WAVES := {6: Foe.WARDEN, 12: Foe.BELL_KING}

const EL_NAMES := ["Frost", "Arcane", "Fire", "Shadow", "Nature", "Lightning"]
const COLORS: Array[Color] = [
	Color(0.45, 0.85, 1.0), Color(1.0, 0.45, 0.95), Color(1.0, 0.6, 0.15),
	Color(0.5, 0.3, 1.0), Color(0.45, 1.0, 0.35), Color(1.0, 1.0, 0.55),
]
## Reserved for enemies and their attacks. No spell may use it.
const DANGER := Color(1.0, 0.08, 0.12)

## "favours" makes those elements more likely in upgrade offers. "skill" is the starter.
const CLASSES := [
	{"id": "sorceress", "name": "Sorceress", "color": Color(0.35, 0.55, 0.95), "skill": 0, "favours": [El.FROST, El.ARCANE], "hp": 100, "perk": "Spells recharge 10% faster"},
	{"id": "warlock", "name": "Warlock", "color": Color(0.45, 0.2, 0.6), "skill": 9, "favours": [El.SHADOW, El.FIRE], "hp": 110, "perk": "Kills heal 1 health"},
	{"id": "druid", "name": "Druid", "color": Color(0.3, 0.6, 0.25), "skill": 12, "favours": [El.NATURE, El.LIGHTNING], "hp": 120, "perk": "Slowly regrows health"},
	{"id": "archer", "name": "Arcane Archer", "color": Color(0.85, 0.7, 0.4), "skill": 3, "favours": [El.ARCANE, El.LIGHTNING], "hp": 90, "perk": "Projectiles fly 25% faster"},
	{"id": "alchemist", "name": "Alchemist", "color": Color(0.8, 0.45, 0.2), "skill": 6, "favours": [El.FIRE, El.NATURE], "hp": 110, "perk": "Zones are 20% larger"},
	{"id": "chronomancer", "name": "Chronomancer", "color": Color(0.35, 0.7, 0.7), "skill": 1, "favours": [El.FROST, El.SHADOW], "hp": 90, "perk": "10% chance to cast twice"},
]

## clip: animation used by the caster model. life: seconds that the spell or zone lasts.
const SKILLS := [
	{"id": "frost_fan", "name": "Frost Fan", "el": El.FROST, "shape": Shape.BOLT, "clip": "cast", "cd": 0.45, "dmg": 6.5, "count": 5, "spread": 0.7, "speed": 9.0, "radius": 0.3, "life": 2.0, "desc": "Fan of ice shards."},
	{"id": "glacial_orb", "name": "Glacial Orb", "el": El.FROST, "shape": Shape.ORB, "clip": "throw", "cd": 2.2, "dmg": 12, "count": 1, "spread": 0.0, "speed": 3.5, "radius": 0.6, "life": 3.0, "desc": "Slow piercing orb that sheds shards."},
	{"id": "blizzard", "name": "Blizzard", "el": El.FROST, "shape": Shape.ZONE, "clip": "channel", "cd": 6.0, "dmg": 8, "count": 1, "spread": 0.0, "speed": 0.0, "radius": 2.4, "life": 4.0, "desc": "Freezing area at the cursor. Slows enemies."},
	{"id": "arcane_volley", "name": "Arcane Volley", "el": El.ARCANE, "shape": Shape.BOLT, "clip": "cast", "cd": 0.3, "dmg": 9, "count": 2, "spread": 0.12, "speed": 14.0, "radius": 0.3, "life": 1.6, "desc": "Fast, precise twin shots."},
	{"id": "prism", "name": "Prism", "el": El.ARCANE, "shape": Shape.PRISM, "clip": "slam", "cd": 7.0, "dmg": 0, "count": 3, "spread": 1.0, "speed": 0.0, "radius": 0.8, "life": 7.0, "desc": "Crystal that splits every spell passing through."},
	{"id": "arcane_ray", "name": "Arcane Ray", "el": El.ARCANE, "shape": Shape.BEAM, "clip": "channel", "cd": 1.6, "dmg": 50, "count": 1, "spread": 0.0, "speed": 0.0, "radius": 0.35, "life": 0.25, "desc": "Piercing beam. Sets off every spell it touches."},
	{"id": "ember_flask", "name": "Ember Flask", "el": El.FIRE, "shape": Shape.BOLT, "clip": "throw", "cd": 0.6, "dmg": 13, "count": 2, "spread": 0.3, "speed": 7.0, "radius": 0.4, "life": 1.8, "desc": "Heavy burning flasks."},
	{"id": "fire_wall", "name": "Fire Wall", "el": El.FIRE, "shape": Shape.WALL, "clip": "slam", "cd": 6.0, "dmg": 9, "count": 1, "spread": 0.0, "speed": 0.0, "radius": 3.0, "life": 5.0, "desc": "Wall of flame. Changes spells that cross it."},
	{"id": "meteor", "name": "Meteor", "el": El.FIRE, "shape": Shape.METEOR, "clip": "slam", "cd": 5.0, "dmg": 60, "count": 1, "spread": 0.0, "speed": 0.0, "radius": 2.0, "life": 0.9, "desc": "Falls after a moment and scatters embers."},
	{"id": "soul_bolts", "name": "Soul Bolts", "el": El.SHADOW, "shape": Shape.BOLT, "clip": "cast", "cd": 0.55, "dmg": 8, "count": 3, "spread": 1.0, "speed": 6.5, "radius": 0.35, "life": 2.6, "desc": "Bolts that seek enemies."},
	{"id": "void_orb", "name": "Void Orb", "el": El.SHADOW, "shape": Shape.ORB, "clip": "throw", "cd": 3.5, "dmg": 11, "count": 1, "spread": 0.0, "speed": 2.2, "radius": 0.8, "life": 3.5, "desc": "Drags enemies and spells together."},
	{"id": "curse_ground", "name": "Cursed Ground", "el": El.SHADOW, "shape": Shape.ZONE, "clip": "slam", "cd": 6.0, "dmg": 6, "count": 1, "spread": 0.0, "speed": 0.0, "radius": 2.2, "life": 5.0, "desc": "Enemies inside take more damage."},
	{"id": "spores", "name": "Spores", "el": El.NATURE, "shape": Shape.BOLT, "clip": "cast", "cd": 0.5, "dmg": 6, "count": 4, "spread": 1.2, "speed": 5.0, "radius": 0.35, "life": 3.0, "desc": "Drifting spores that bounce once."},
	{"id": "bramble_wall", "name": "Bramble Wall", "el": El.NATURE, "shape": Shape.WALL, "clip": "slam", "cd": 7.0, "dmg": 7, "count": 1, "spread": 0.0, "speed": 0.0, "radius": 2.6, "life": 6.0, "desc": "Thorns that slow and block enemies."},
	{"id": "wisps", "name": "Wisps", "el": El.NATURE, "shape": Shape.WISP, "clip": "channel", "cd": 8.0, "dmg": 16, "count": 3, "spread": TAU, "speed": 3.0, "radius": 1.6, "life": 7.0, "desc": "Orbit you and blend with passing spells."},
	{"id": "spark_burst", "name": "Spark Burst", "el": El.LIGHTNING, "shape": Shape.BOLT, "clip": "cast", "cd": 0.7, "dmg": 6, "count": 7, "spread": 0.5, "speed": 13.0, "radius": 0.25, "life": 1.0, "desc": "Short, wild burst of sparks."},
	{"id": "storm_beam", "name": "Storm Beam", "el": El.LIGHTNING, "shape": Shape.BEAM, "clip": "channel", "cd": 1.8, "dmg": 34, "count": 1, "spread": 0.0, "speed": 0.0, "radius": 0.3, "life": 0.25, "desc": "Beam that arcs to nearby enemies."},
	{"id": "ball_lightning", "name": "Ball Lightning", "el": El.LIGHTNING, "shape": Shape.ORB, "clip": "throw", "cd": 3.0, "dmg": 16, "count": 1, "spread": 0.0, "speed": 4.5, "radius": 0.6, "life": 3.0, "desc": "Bouncing orb that zaps as it goes."},
]

const RUNES := [
	{"id": "split", "name": "Split", "desc": "More projectiles, or a second copy."},
	{"id": "bounce", "name": "Bounce", "desc": "Bounces off walls two more times, or lasts longer."},
	{"id": "chain", "name": "Chain", "desc": "Hits jump to another enemy."},
	{"id": "explode", "name": "Explode", "desc": "Bursts in an area when it hits or ends."},
	{"id": "linger", "name": "Linger", "desc": "Leaves a small zone of its element."},
	{"id": "echo", "name": "Echo", "desc": "Casts again after half a second at half damage."},
]

## value: strength per stack, as the text says.
const PASSIVES := [
	{"id": "power", "name": "Raw Power", "max": 5, "value": 0.12, "desc": "+12% spell damage."},
	{"id": "haste", "name": "Quick Hands", "max": 5, "value": 0.08, "desc": "Spells recharge 8% faster."},
	{"id": "vitality", "name": "Thick Blood", "max": 5, "value": 20, "desc": "+20 max health and heal 20."},
	{"id": "swift", "name": "Light Feet", "max": 3, "value": 0.08, "desc": "+8% movement speed."},
	{"id": "catalyst", "name": "Catalyst", "max": 5, "value": 0.2, "desc": "+20% damage from blends you take part in."},
	{"id": "overflow", "name": "Overflow", "max": 3, "value": 1, "desc": "Your blends release one more projectile."},
	{"id": "deep_chaos", "name": "Deep Chaos", "max": 1, "value": 1, "desc": "Your blends can blend one extra time."},
	{"id": "leech", "name": "Blood Pact", "max": 3, "value": 0.1, "desc": "Blends have a 10% chance to heal 1 health."},
	{"id": "ward", "name": "Ward", "max": 3, "value": 0.08, "desc": "Take 8% less damage."},
	{"id": "medic", "name": "Field Medic", "max": 2, "value": 0.4, "desc": "Revive allies 40% faster."},
	{"id": "wide", "name": "Wide Magic", "max": 4, "value": 0.12, "desc": "+12% size of areas and bolts."},
	{"id": "lucky", "name": "Lucky Draw", "max": 2, "value": 1, "desc": "One extra reroll whenever you choose upgrades."},
]

## reach: distance at which the attack lands (blast radius for bomber and boss slams). windup: warning time in seconds.
const FOES := [
	{"id": "rusher", "name": "Rusher", "hp": 34, "speed": 2.6, "dmg": 9, "radius": 0.4, "reach": 1.1, "windup": 0.45},
	{"id": "shooter", "name": "Shooter", "hp": 27, "speed": 1.6, "dmg": 8, "radius": 0.4, "reach": 9.0, "windup": 0.6},
	{"id": "shield", "name": "Shieldbearer", "hp": 68, "speed": 1.4, "dmg": 12, "radius": 0.5, "reach": 1.5, "windup": 0.6},
	{"id": "bomber", "name": "Bomber", "hp": 25, "speed": 3.2, "dmg": 20, "radius": 0.45, "reach": 2.0, "windup": 0.75},
	{"id": "splitter", "name": "Splitter", "hp": 62, "speed": 1.8, "dmg": 10, "radius": 0.6, "reach": 1.4, "windup": 0.6},
	{"id": "warden", "name": "The Warden", "hp": 6000, "speed": 1.3, "dmg": 18, "radius": 1.2, "reach": 3.0, "windup": 0.95},
	{"id": "bell_king", "name": "The Bell King", "hp": 36000, "speed": 1.0, "dmg": 22, "radius": 1.5, "reach": 3.6, "windup": 1.1},
	{"id": "lancer", "name": "Lancer", "hp": 48, "speed": 2.0, "dmg": 14, "radius": 0.5, "reach": 6.5, "windup": 0.75},
	{"id": "hexer", "name": "Hexer", "hp": 40, "speed": 1.5, "dmg": 9, "radius": 0.45, "reach": 9.0, "windup": 0.8},
	{"id": "furnace", "name": "The Furnace", "hp": 14000, "speed": 1.2, "dmg": 18, "radius": 1.35, "reach": 3.3, "windup": 1.0},
]
const BOSSES: Array[int] = [Foe.WARDEN, Foe.BELL_KING, Foe.FURNACE]

## Dungeon. mix: weight of each foe. threat: strength of the foes at the floor's first room, on the scale of arena waves.
const FLOORS := [
	{"name": "The Crypt", "rooms": 11, "boss": Foe.WARDEN, "boss_hp": 5000.0, "threat": 1.0,
		"mix": {Foe.RUSHER: 5.0, Foe.SHOOTER: 2.5, Foe.SHIELD: 1.5}},
	{"name": "The Foundry", "rooms": 11, "boss": Foe.FURNACE, "boss_hp": 19000.0, "threat": 5.3,
		"mix": {Foe.RUSHER: 4.0, Foe.LANCER: 2.0, Foe.BOMBER: 2.0, Foe.SHOOTER: 1.5, Foe.SHIELD: 1.0}},
	{"name": "The Cathedral", "rooms": 12, "boss": Foe.BELL_KING, "boss_hp": 55000.0, "threat": 9.3,
		"mix": {Foe.RUSHER: 3.0, Foe.SPLITTER: 2.0, Foe.HEXER: 2.0, Foe.LANCER: 1.5, Foe.SHIELD: 1.2, Foe.BOMBER: 1.0}},
]
const THREAT_DEPTH := 0.6  # per room away from the start
const THREAT_COOP := 0.75  # added once with two or more players, because blends grow faster than the party
const SHIELD_THREAT := 2.0  # before this, one spell from the front is all a player has
const ROOM_COUNT_BASE := 9.0
const ROOM_COUNT_THREAT := 3.4
const ROOM_SPAWN_TIME := 20.0
const ROOM_HEAL := 0.15
const ELITE_HP := 7.0
const ELITE_DAMAGE := 1.3
const ELITE_SIZE := 1.3
const WELL_RADIUS := 1.4
const WELL_DAMAGE := 5.0

## Key is low element * 6 + high element. Value: name, result element, shots, speed.
const BLENDS := {
	1: ["Prism Shards", El.ARCANE, 5, 9.0],
	2: ["Steam Burst", El.FROST, 4, 5.0],
	3: ["Black Ice", El.SHADOW, 4, 7.0],
	4: ["Winterbloom", El.NATURE, 5, 5.0],
	5: ["Superconductor", El.LIGHTNING, 5, 13.0],
	8: ["Spellfire", El.FIRE, 5, 9.0],
	9: ["Void Echo", El.SHADOW, 5, 5.0],
	10: ["Wild Magic", El.ARCANE, 6, 7.0],
	11: ["Arc Nova", El.LIGHTNING, 6, 11.0],
	15: ["Hellflame", El.FIRE, 4, 6.0],
	16: ["Wildfire", El.FIRE, 6, 5.0],
	17: ["Plasma", El.LIGHTNING, 4, 12.0],
	22: ["Blight", El.NATURE, 5, 4.0],
	23: ["Dark Storm", El.SHADOW, 6, 9.0],
	29: ["Thornstorm", El.NATURE, 6, 9.0],
}

## Balance. Player scaling is per extra player.
const LEVEL_DAMAGE := 0.25
const LEVEL_AREA := 0.08
const BLEND_DAMAGE := 0.6
const FOE_HP_WAVE := 1.28  # factor per wave
const FOE_HP_PLAYER := 0.6
const FOE_DMG_WAVE := 0.16
const FOE_COUNT_BASE := 22.0
const FOE_COUNT_WAVE := 5.5
const FOE_COUNT_PLAYER := 0.6
const BOSS_HP_PLAYER := 1.1
const SPAWN_TIME := 36.0
## Chance of each normal foe per wave: first wave it appears in, weight.
const FOE_MIX := {Foe.RUSHER: [1, 5.0], Foe.SHOOTER: [2, 2.5], Foe.SHIELD: [3, 1.5], Foe.BOMBER: [4, 1.8], Foe.SPLITTER: [5, 1.4]}


## A prism deals no hits, so there is nothing to chain.
static func rune_fits(rune: int, shape: int) -> bool:
	return not (rune == Rune.CHAIN and shape == Shape.PRISM)


static func blend_key(a: int, b: int) -> int:
	return mini(a, b) * 6 + maxi(a, b)
