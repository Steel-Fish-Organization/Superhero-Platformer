class_name EditorCatalog
extends RefCounted
## Everything the level editor can put in a level: the palette's entries, where
## each object's position comes from (its anchor), what properties the inspector
## shows for it, and the small lookups the compiler needs (pickup kinds, hazard
## looks, tile columns). See docs/level-editor.md for the contracts this follows.
##
## Pieces built by the content kit (new hazard looks, water, currents, springs,
## fire bars, falling hazards, the extra tile columns and theme rows) are looked
## up when asked for, so the editor runs before they exist and shows them as
## unavailable.

const T := 8
const SCREEN := Vector2i(54, 30)
const TILESET_PATH := "res://assets/greybox/tileset.tres"
const HAZARD_SCENE := "res://src/level/hazard.tscn"
const WATER_SCENE := "res://src/hazards/water_zone.tscn"
const CURRENT_SCENE := "res://src/hazards/current_zone.tscn"
const FALLING_SCENE := "res://src/hazards/falling_hazard.tscn"
const SPRING_SCENE := "res://src/hazards/spring.tscn"
const FIRE_BAR_SCENE := "res://src/hazards/fire_bar.tscn"
const BACKDROP_SCENE := "res://src/level/backdrop.tscn"
const UPGRADE_DIR := "res://src/rescue/upgrades"
const WEAPON_DIR := "res://src/weapons"

const THEMES: Array[String] = ["greybox", "city", "grass", "fire", "ice", "water"]
const THEME_NAMES: Array[String] = ["GREYBOX", "CITY", "GRASSY PLAINS", "FIRE", "ICE", "WATER"]

# Tile columns, the same on every theme row (Contract 1).
const SOLID := 0
const SOLID_TOP := 1
const LADDER := 2
const LADDER_TOP := 3
const ONEWAY := 4
const BG := 5
const BREAKABLE := 6
const SOLID_ALT := 7
const BG_ALT := 8
const DECOR := 9
## Columns you can stand on. One-way counts: it's a floor from above.
const FLOOR_COLUMNS: Array[int] = [SOLID, SOLID_TOP, ONEWAY, BREAKABLE, SOLID_ALT]
## Columns that block the hero from every side.
const SOLID_COLUMNS: Array[int] = [SOLID, SOLID_TOP, BREAKABLE, SOLID_ALT]

const CATEGORIES: Array[String] = ["Terrain", "Background", "Hazards", "Enemies", "Items", "Gizmos", "Bosses"]

const ALT_NAMES: Array[String] = ["Alt solid", "Windows", "Dirt", "Basalt", "Slippery ice", "Coral"]
const DECOR_NAMES: Array[String] = ["Decor", "Lamp post", "Grass tuft", "Ember", "Snow drift", "Seaweed"]

## Pickup.Kind by the name the level file uses.
const PICKUP_KINDS := {
	"health_small": 0, "health_large": 1, "energy_small": 2, "energy_large": 3,
	"extra_life": 4, "tank": 5,
}
const SPECIAL_KIND := 6
## Special weapon canisters, by the weapon's file name in src/weapons/.
const CANISTERS: Array[String] = ["bomb", "ricochet"]

## What an enemy can carry, as [value, label]. "" is nothing.
const CARRY_OPTIONS := [
	["", "Nothing"], ["health_small", "Small health"], ["health_large", "Large health"],
	["energy_small", "Small energy"], ["energy_large", "Large energy"], ["extra_life", "Extra life"],
	["tank", "Energy tank"], ["bomb", "Bomb canister"], ["ricochet", "Ricochet canister"],
]

## Which arriving paths an object exists on (docs/three-paths.md §6). Objects
## with anything but "" go into a Pop_* population group.
const PATH_OPTIONS := [
	["", "Always"], ["H", "Hero arrivals"], ["N", "Neutral arrivals"], ["D", "Dark arrivals"],
	["HN", "Hero or neutral"], ["ND", "Neutral or dark"], ["HD", "Hero or dark"],
]

const CURRENT_DIRS := {"right": Vector2.RIGHT, "left": Vector2.LEFT, "up": Vector2.UP, "down": Vector2.DOWN}

## Hazard looks by the name the level file uses -> Hazard.Look key. The last four
## are appended to the enum by the content kit.
const HAZARD_LOOKS := {
	"spikes": "SPIKES", "flame_jet": "FIRE", "electric": "ELECTRIC", "lava": "LAVA",
	"ice_spikes": "ICE_SPIKES", "thorns": "THORNS", "urchin": "URCHIN",
}
## A hazard cell's settings when it's first painted.
const HAZARD_DEFAULTS := {
	"flame_jet": {"on": 1.2, "off": 1.6},
}

static var _entries: Array[Dictionary] = []
static var _by_id := {}
static var _scene_defaults := {}
static var _tileset: TileSet


# ---------------------------------------------------------------------------
# entries
# ---------------------------------------------------------------------------
## Every palette entry, in palette order. Each is a Dictionary:
##   id, name, cat, kind ("tile", "bg", "bg_fill", "hazard", "water", "current",
##   "object"), tip, and per kind: col / auto (tiles), look (hazards), dir
##   (currents), scene / anchor / group / unique (objects).
static func entries() -> Array[Dictionary]:
	if _entries.is_empty():
		_build()
	return _entries


static func entry(id: String) -> Dictionary:
	if _entries.is_empty():
		_build()
	return _by_id.get(id, {})


static func in_category(cat: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in entries():
		if e["cat"] == cat:
			out.append(e)
	return out


static func _add(e: Dictionary) -> void:
	_entries.append(e)
	_by_id[e["id"]] = e


static func _build() -> void:
	_entries.clear()
	_by_id.clear()
	# Terrain. The column is fixed; the row comes from the level's theme.
	_add({"id": "ground", "name": "Ground", "cat": "Terrain", "kind": "tile", "col": SOLID, "auto": "ground",
		"tip": "Solid ground. The top of each column gets the lit edge by itself."})
	_add({"id": "solid", "name": "Solid", "cat": "Terrain", "kind": "tile", "col": SOLID,
		"tip": "A plain solid block, no lit edge."})
	_add({"id": "solid_top", "name": "Solid top", "cat": "Terrain", "kind": "tile", "col": SOLID_TOP,
		"tip": "A solid block with the lit top edge."})
	_add({"id": "oneway", "name": "One-way", "cat": "Terrain", "kind": "tile", "col": ONEWAY,
		"tip": "Stand on it, jump up through it, hang from its underside."})
	_add({"id": "ladder", "name": "Ladder", "cat": "Terrain", "kind": "tile", "col": LADDER, "auto": "ladder",
		"tip": "Climb with up/down. The top rung (which you can stand on) is set by itself."})
	_add({"id": "breakable", "name": "Cracked block", "cat": "Terrain", "kind": "tile", "col": BREAKABLE,
		"tip": "Solid until shot: a charged shot or a bomb breaks it."})
	_add({"id": "solid_alt", "name": "Alt solid", "cat": "Terrain", "kind": "tile", "col": SOLID_ALT,
		"tip": "A second solid look. On the ice theme it's slippery ice."})
	_add({"id": "decor", "name": "Decor", "cat": "Terrain", "kind": "tile", "col": DECOR,
		"tip": "A decoration in front of the back wall. Not solid."})
	# Background
	_add({"id": "bg", "name": "Back wall", "cat": "Background", "kind": "bg", "col": BG,
		"tip": "The wall behind everything. Not solid."})
	_add({"id": "bg_alt", "name": "Back wall 2", "cat": "Background", "kind": "bg", "col": BG_ALT,
		"tip": "A second back-wall look."})
	_add({"id": "bg_fill", "name": "Fill screen", "cat": "Background", "kind": "bg_fill", "col": BG,
		"tip": "Click a screen to fill its whole background with back wall. Erase with it to clear the screen's background."})
	# Hazards: cells, merged into strips when compiled
	_add({"id": "spikes", "name": "Spikes", "cat": "Hazards", "kind": "hazard", "look": "spikes",
		"tip": "Kill on touch, Mega Man style."})
	_add({"id": "flame_jet", "name": "Flame jet", "cat": "Hazards", "kind": "hazard", "look": "flame_jet",
		"tip": "Fire that switches on and off. Select it to set the timing."})
	_add({"id": "electric", "name": "Electric", "cat": "Hazards", "kind": "hazard", "look": "electric",
		"tip": "A live rail. Select it to make it cycle."})
	_add({"id": "lava", "name": "Lava", "cat": "Hazards", "kind": "hazard", "look": "lava", "tip": "Kills on touch."})
	_add({"id": "ice_spikes", "name": "Ice spikes", "cat": "Hazards", "kind": "hazard", "look": "ice_spikes", "tip": "Spikes, frozen."})
	_add({"id": "thorns", "name": "Thorns", "cat": "Hazards", "kind": "hazard", "look": "thorns", "tip": "Hurt rather than kill."})
	_add({"id": "urchin", "name": "Urchin", "cat": "Hazards", "kind": "hazard", "look": "urchin", "tip": "A spiny sea urchin."})
	_add({"id": "water", "name": "Water", "cat": "Hazards", "kind": "water",
		"tip": "Swim in it: floatier, higher jumps, slower falls."})
	for dir in ["right", "left", "up", "down"]:
		_add({"id": "current_" + dir, "name": "Current " + dir, "cat": "Hazards", "kind": "current", "dir": dir,
			"tip": "Pushes the hero %s while inside, in or out of water." % dir})
	_add({"id": "icicle", "name": "Icicle", "cat": "Hazards", "kind": "object", "group": "hazard",
		"scene": FALLING_SCENE, "anchor": "ceiling", "tip": "Hangs from the ceiling, falls when you pass under, grows back."})
	_add({"id": "rubble", "name": "Rubble", "cat": "Hazards", "kind": "object", "group": "hazard",
		"scene": FALLING_SCENE, "anchor": "ceiling", "tip": "Loose rubble that drops when you pass under."})
	_add({"id": "fire_bar", "name": "Fire bar", "cat": "Hazards", "kind": "object", "group": "hazard",
		"scene": FIRE_BAR_SCENE, "anchor": "centre", "tip": "A spinning bar of fireballs round this cell."})
	# Enemies
	for kind in ["walker", "hopper", "turret", "drone", "flyer"]:
		_add({"id": kind, "name": kind.capitalize(), "cat": "Enemies", "kind": "object", "group": "enemy",
			"scene": "res://src/enemies/%s.tscn" % kind, "anchor": "floor",
			"tip": {"walker": "Walks at you.", "hopper": "Hops at you.", "turret": "Sits still and shoots.",
				"drone": "Flies and shoots.", "flyer": "Swoops at you."}[kind]
				+ " Click it with an item selected to put the item inside."})
	# Items
	var item_names := {"health_small": "Small health", "health_large": "Large health",
		"energy_small": "Small energy", "energy_large": "Large energy", "extra_life": "Extra life", "tank": "Energy tank"}
	for kind in PICKUP_KINDS:
		_add({"id": kind, "name": item_names[kind], "cat": "Items", "kind": "object", "group": "item",
			"scene": "res://src/items/pickup.tscn", "anchor": "floor",
			"tip": "Click an enemy with this to make it carry one."})
	for weapon in CANISTERS:
		_add({"id": weapon, "name": weapon.capitalize() + " canister", "cat": "Items", "kind": "object", "group": "item",
			"scene": "res://src/items/pickup.tscn", "anchor": "floor",
			"tip": "The %s special weapon. Click an enemy with this to make it carry one." % weapon.capitalize()})
	_add({"id": "upgrade_cache", "name": "Upgrade cache", "cat": "Items", "kind": "object", "group": "cache",
		"scene": "res://src/items/upgrade_cache.tscn", "anchor": "floor", "tip": "Holds an upgrade. Pick which in the inspector."})
	_add({"id": "letter_cache", "name": "Letter cache", "cat": "Items", "kind": "object", "group": "cache",
		"scene": "res://src/items/upgrade_cache.tscn", "anchor": "floor", "tip": "Holds a letter of the word."})
	# Gizmos
	_add({"id": "start", "name": "Start", "cat": "Gizmos", "kind": "object", "group": "gizmo", "unique": true,
		"anchor": "floor", "tip": "Where the hero starts. There's only one: placing it moves it."})
	_add({"id": "goal", "name": "Goal", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"scene": "res://src/level/stage_goal.tscn", "anchor": "floor",
		"tip": "The way out. In a boss room it stays hidden until the boss is beaten."})
	_add({"id": "checkpoint", "name": "Checkpoint", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"scene": "res://src/checkpoint.tscn", "anchor": "floor", "tip": "Lose a life past this and you come back here."})
	_add({"id": "civilian", "name": "Civilian", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"scene": "res://src/rescue/civilian.tscn", "anchor": "floor",
		"tip": "Someone to rescue. Give them a name and a danger clock in the inspector."})
	_add({"id": "hook", "name": "Hook", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"scene": "res://src/hook.tscn", "anchor": "ceiling", "tip": "Jump into it to hang. Space them 10 tiles apart."})
	_add({"id": "platform", "name": "Moving platform", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"scene": "res://src/machines/moving_platform.tscn", "anchor": "platform",
		"tip": "A 4-tile platform. Click its left end. Set where it travels in the inspector."})
	_add({"id": "switch", "name": "Hook switch", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"scene": "res://src/machines/hook_switch.tscn", "anchor": "ceiling",
		"tip": "Hang on it to power its channel: gates, platforms and wheels on the same channel."})
	_add({"id": "gate", "name": "Powered gate", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"scene": "res://src/machines/powered_door.tscn", "anchor": "floor",
		"tip": "A gate standing on this cell that slides up while its channel is powered. Needs a wall above it."})
	_add({"id": "shutter", "name": "Shutter", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"scene": "res://src/level/shutter_door.tscn", "anchor": "floor",
		"tip": "A one-way boss shutter, two tiles wide, standing on this cell. Boss rooms get one by themselves."})
	_add({"id": "spring", "name": "Spring", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"scene": SPRING_SCENE, "anchor": "floor", "tip": "Throws you up. Set how high in the inspector."})
	_add({"id": "ferris", "name": "Ferris wheel", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"scene": "res://src/machines/ferris_wheel.tscn", "anchor": "centre", "tip": "A ring of platforms round this cell."})
	_add({"id": "sign", "name": "Sign", "cat": "Gizmos", "kind": "object", "group": "gizmo",
		"anchor": "cell", "tip": "A hint painted faintly on the back wall."})
	# Bosses
	var boss_tips := {
		"hive_guard": "Flies: place it high in the room.",
		"weathervane": "Perches: place it near the top middle, with ledges 16 tiles either side.",
		"railrunner": "Runs wall to wall along the floor.",
		"broodmother": "Crawls along the floor.",
		"bulwark": "Leaps and slams on the floor.",
	}
	for boss in boss_tips:
		_add({"id": boss, "name": boss.capitalize(), "cat": "Bosses", "kind": "object", "group": "boss",
			"scene": "res://src/bosses/%s.tscn" % boss, "anchor": "floor",
			"tip": "Makes this screen a boss room: its own room, a shutter at its left doorway, and the goal in it becomes the hidden exit. " + boss_tips[boss]})


# ---------------------------------------------------------------------------
# availability
# ---------------------------------------------------------------------------
static func tileset() -> TileSet:
	if _tileset == null:
		_tileset = load(TILESET_PATH)
	return _tileset


static func atlas() -> TileSetAtlasSource:
	var ts := tileset()
	if ts == null or not ts.has_source(0):
		return null
	return ts.get_source(0) as TileSetAtlasSource


static func has_tile(col: int, row: int) -> bool:
	var source := atlas()
	return source != null and source.has_tile(Vector2i(col, row))


static func theme_index(theme_name: String) -> int:
	return maxi(THEMES.find(theme_name), 0)


static func theme_available(theme_name: String) -> bool:
	return has_tile(SOLID, theme_index(theme_name))


## The tile a [col, row] really draws with: a theme row the tileset doesn't have
## yet falls back to the greybox row, and a column it doesn't have to the
## nearest thing. Vector2i(-1, -1) for nothing.
static func resolve_tile(tile: Vector2i) -> Vector2i:
	if has_tile(tile.x, tile.y):
		return tile
	if has_tile(tile.x, 0):
		return Vector2i(tile.x, 0)
	match tile.x:
		SOLID_ALT:
			return Vector2i(SOLID, 0)
		BG_ALT:
			return Vector2i(BG, 0)
	return Vector2i(-1, -1)


static func hazard_look_index(look: String) -> int:
	var key: String = HAZARD_LOOKS.get(look, "")
	var script: Script = load("res://src/level/hazard.gd")
	if script == null:
		return -1
	var looks: Dictionary = script.get_script_constant_map().get("Look", {})
	return looks.get(key, -1)


## Whether a palette entry can be used with what's in the project right now,
## and if not, why not.
static func unavailable_reason(e: Dictionary, theme_name := "greybox") -> String:
	match e.get("kind", ""):
		"tile", "bg", "bg_fill":
			var row := theme_index(theme_name)
			if not has_tile(e["col"], row) and not has_tile(e["col"], 0):
				return "Not in the tileset yet (the content kit adds it)."
		"hazard":
			if hazard_look_index(e["look"]) < 0:
				return "This hazard look isn't in hazard.gd yet (the content kit adds it)."
		"water":
			if not ResourceLoader.exists(WATER_SCENE):
				return "Water isn't built yet (src/hazards/water_zone.tscn)."
		"current":
			if not ResourceLoader.exists(CURRENT_SCENE):
				return "Currents aren't built yet (src/hazards/current_zone.tscn)."
		"object":
			if e.has("scene") and not ResourceLoader.exists(e["scene"]):
				return "Not built yet (%s)." % e["scene"]
	return ""


# ---------------------------------------------------------------------------
# anchors
# ---------------------------------------------------------------------------
## An object's position in the level, in pixels, from its cell (Contract 2).
static func anchor_position(anchor: String, cell: Vector2i) -> Vector2:
	match anchor:
		"floor":
			return Vector2(cell.x * T + T * 0.5, (cell.y + 1) * T)
		"ceiling":
			return Vector2(cell.x * T + T * 0.5, cell.y * T)
		"centre":
			return Vector2(cell.x * T + T * 0.5, cell.y * T + T * 0.5)
		"platform":
			# The platform's left end on this cell, its top on the cell's top edge.
			return Vector2(cell.x * T + 16, cell.y * T + 3)
		"cell":
			return Vector2(cell * T)
	return Vector2(cell * T)


## Where an object is, in pixels: its cell's anchor, plus its "offset" (an
## imported stage's object that wasn't on an anchor keeps where it was).
static func object_position(obj: Dictionary) -> Vector2:
	var pos := anchor_position(entry(obj["type"]).get("anchor", "floor"), obj["cell"])
	var off: Variant = (obj.get("props", {}) as Dictionary).get("offset", null)
	if off is Array and (off as Array).size() >= 2:
		pos += Vector2(float(off[0]), float(off[1]))
	return pos


# ---------------------------------------------------------------------------
# properties
# ---------------------------------------------------------------------------
## The inspector's fields for an object type, in order. Each is a Dictionary:
## key, label, type ("text", "int", "float", "bool", "enum"), default, and
## min / max / step or options.
static func props_for(type: String) -> Array[Dictionary]:
	var e := entry(type)
	var group: String = e.get("group", "")
	var out: Array[Dictionary] = []
	match group:
		"enemy":
			out.append({"key": "carries", "label": "Carries", "type": "enum", "default": "", "options": CARRY_OPTIONS})
	match type:
		"bomb", "ricochet":
			out.append({"key": "ammo", "label": "Ammo", "type": "int", "default": 28, "min": 1, "max": 28, "step": 1})
		"upgrade_cache":
			var ups := upgrade_options()
			out.append({"key": "upgrade", "label": "Upgrade", "type": "enum",
				"default": ups[0][0] if not ups.is_empty() else "", "options": ups})
		"letter_cache":
			out.append({"key": "letter", "label": "Letter", "type": "enum", "default": letter_options()[0][0], "options": letter_options()})
		"civilian":
			out.append({"key": "display_name", "label": "Name", "type": "text", "default": ""})
			out.append({"key": "danger_time", "label": "Danger (s)", "type": "float", "default": 0.0, "min": 0.0, "max": 120.0, "step": 1.0,
				"hint": "0 = in no danger"})
		"platform":
			out.append({"key": "travel_x", "label": "Travel X (tiles)", "type": "int", "default": 8, "min": -60, "max": 60, "step": 1})
			out.append({"key": "travel_y", "label": "Travel Y (tiles)", "type": "int", "default": 0, "min": -60, "max": 60, "step": 1})
			out.append({"key": "seconds", "label": "Seconds", "type": "float", "default": 3.0, "min": 0.5, "max": 30.0, "step": 0.5})
			out.append({"key": "phase", "label": "Phase", "type": "float", "default": 0.0, "min": 0.0, "max": 1.0, "step": 0.05})
			out.append({"key": "channel", "label": "Channel", "type": "text", "default": "", "hint": "empty = always moving"})
			out.append({"key": "look", "label": "Look", "type": "enum", "default": "", "options": [["", "Plain"], ["cart", "Work cart (wheels and a lamp)"]]})
		"switch":
			out.append({"key": "channel", "label": "Channel", "type": "text", "default": "A"})
			out.append({"key": "momentary", "label": "Only while held", "type": "bool", "default": false})
			out.append({"key": "starts_on", "label": "Starts on", "type": "bool", "default": false})
		"gate":
			out.append({"key": "height", "label": "Height (tiles)", "type": "int", "default": 4, "min": 1, "max": 16, "step": 1})
			out.append({"key": "channel", "label": "Channel", "type": "text", "default": "A"})
			out.append({"key": "inverted", "label": "Shuts when powered", "type": "bool", "default": false})
			out.append({"key": "starts_open", "label": "Starts open", "type": "bool", "default": false})
		"shutter":
			out.append({"key": "height", "label": "Height (tiles)", "type": "int", "default": 6, "min": 2, "max": 16, "step": 1})
			out.append({"key": "opens_from", "label": "Opens from", "type": "enum", "default": 1,
				"options": [[1, "The left"], [-1, "The right"], [0, "Either side"]]})
		"ferris":
			out.append({"key": "cars", "label": "Cars", "type": "int", "default": 4, "min": 1, "max": 8, "step": 1})
			out.append({"key": "radius", "label": "Radius (px)", "type": "int", "default": 40, "min": 16, "max": 120, "step": 4})
			out.append({"key": "seconds", "label": "Seconds a turn", "type": "float", "default": 8.0, "min": -30.0, "max": 30.0, "step": 0.5})
			out.append({"key": "channel", "label": "Channel", "type": "text", "default": "", "hint": "empty = always turning"})
		"spring":
			out.append({"key": "power", "label": "Power (tiles)", "type": "float", "default": scene_default(SPRING_SCENE, "power", 12.0),
				"min": 2.0, "max": 40.0, "step": 1.0})
		"fire_bar":
			out.append({"key": "length", "label": "Fireballs", "type": "int", "default": int(scene_default(FIRE_BAR_SCENE, "length", 5)),
				"min": 1, "max": 16, "step": 1})
			out.append({"key": "speed", "label": "Speed (deg/s)", "type": "float", "default": float(scene_default(FIRE_BAR_SCENE, "speed", 90.0)),
				"min": -360.0, "max": 360.0, "step": 10.0, "hint": "negative turns the other way"})
		"icicle", "rubble":
			out.append({"key": "damage", "label": "Damage", "type": "int", "default": int(scene_default(FALLING_SCENE, "damage", 4)),
				"min": 0, "max": 28, "step": 1, "hint": "0 = kills"})
			out.append({"key": "respawn_time", "label": "Grows back (s)", "type": "float",
				"default": float(scene_default(FALLING_SCENE, "respawn_time", 3.0)), "min": 0.5, "max": 30.0, "step": 0.5})
		"sign":
			out.append({"key": "text", "label": "Text", "type": "text", "default": "HELLO"})
			out.append({"key": "alpha", "label": "Faintness", "type": "float", "default": 0.32, "min": 0.1, "max": 1.0, "step": 0.01,
				"hint": "how strongly it shows on the wall"})
	if group != "boss" and not type in ["start", "goal"]:
		out.append({"key": "paths", "label": "Exists for", "type": "enum", "default": "", "options": PATH_OPTIONS})
	return out


## An object's props with every field filled in: what's set, else the default.
static func full_props(obj: Dictionary) -> Dictionary:
	var out := {}
	var props: Dictionary = obj.get("props", {})
	for field in props_for(obj["type"]):
		out[field["key"]] = props.get(field["key"], field["default"])
	return out


static func prop(obj: Dictionary, key: String) -> Variant:
	var props: Dictionary = obj.get("props", {})
	if props.has(key):
		return props[key]
	for field in props_for(obj["type"]):
		if field["key"] == key:
			return field["default"]
	return null


## A property's value on a fresh instance of a scene, for kit-built scenes whose
## defaults the kit decides. `fallback` when the scene isn't there.
static func scene_default(path: String, key: String, fallback: Variant) -> Variant:
	var cache_key := path + ":" + key
	if _scene_defaults.has(cache_key):
		return _scene_defaults[cache_key]
	var value: Variant = fallback
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed:
			var node := packed.instantiate()
			if key in node:
				value = node.get(key)
			node.free()
	_scene_defaults[cache_key] = value
	return value


static func upgrade_options() -> Array:
	var out := []
	for name in _list_resources(UPGRADE_DIR):
		if name == "word_reward":
			continue
		var upgrade: Resource = load("%s/%s.tres" % [UPGRADE_DIR, name])
		var label := name.capitalize()
		if upgrade and "display_name" in upgrade and String(upgrade.get("display_name")) != "":
			label = String(upgrade.get("display_name"))
		out.append([name, label])
	return out


static func letter_options() -> Array:
	var out := []
	var word := "GUARDIAN"
	for i in word.length():
		var letter := word[i]
		if not out.any(func(o: Array) -> bool: return o[0] == letter):
			out.append([letter, letter])
	return out


## The .tres file names (without extension) in a folder, in an exported build
## too, where they're listed as .remap.
static func _list_resources(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for file in dir.get_files():
		var name := file.trim_suffix(".remap")
		if name.ends_with(".tres"):
			out.append(name.get_basename())
	out.sort()
	return out


## Music the level can play: every track in the project's music folders.
static func music_options() -> Array:
	var out := [["", "Silence"]]
	for dir_path in ["res://assets/audio/music", "res://assets/8Bit-Sounds/Songs"]:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		var names: Array[String] = []
		for file in dir.get_files():
			var name := file.trim_suffix(".import").trim_suffix(".remap")
			if name.get_extension() in ["wav", "mp3", "ogg"] and not names.has(name):
				names.append(name)
		names.sort()
		for name in names:
			out.append(["%s/%s" % [dir_path, name], name.get_basename().capitalize()])
	return out


# ---------------------------------------------------------------------------
# what goes in an enemy
# ---------------------------------------------------------------------------
## Whether an item palette entry can be put inside an enemy.
static func carriable(type: String) -> bool:
	return PICKUP_KINDS.has(type) or CANISTERS.has(type)


static func is_enemy(type: String) -> bool:
	return entry(type).get("group", "") == "enemy"


static func is_boss(type: String) -> bool:
	return entry(type).get("group", "") == "boss"


static func boss_types() -> Array[String]:
	var out: Array[String] = []
	for e in entries():
		if e.get("group", "") == "boss":
			out.append(e["id"])
	return out
