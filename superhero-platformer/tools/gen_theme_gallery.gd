extends SceneTree
## Builds levels/theme_gallery.tscn: a walk through the content kit, one screen
## per tile theme, left to right -- city, grassy plains, fire, ice, water. Each
## screen uses its theme's tiles (solid, lit top, ladder, one-way, back wall,
## breakable, the alternate solid and back wall, decoration), its backdrop, and
## the hazards and objects that suit it:
##
##   city   a walker carrying a large health capsule, a fire escape, an
##          electric strip, a breakable block
##   grass  thorns, a spring up to a high ledge, a wooden ladder and bridge
##   fire   a lava pit, a flame jet (a cycling FIRE hazard), a fire bar
##   ice    a slippery ice floor, ice spikes, icicles under an overhang
##   water  a pool to swim in, a current, urchins, coral
##
## It's not on any stage graph. Open it and press F6, or run the game on it.
##
##     godot --headless --path . --script tools/gen_theme_gallery.gd
##
## WARNING: this OVERWRITES levels/theme_gallery.tscn. tools/tests/test_kit.gd
## runs on it and finds things by the node names given here.

const PATH := "res://levels/theme_gallery.tscn"
const F := 12              # the floor row (y 192)
const BOTTOM := 14
const T := Grid.T
## Tiles a screen across: each theme's screen starts this much further right.
const W := 27

# tile rows and columns, as in docs/level-editor.md (contract 1)
const CITY := 1
const GRASS := 2
const FIRE := 3
const ICE := 4
const WATER := 5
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

var b: LevelBuilder


func _initialize() -> void:
	b = LevelBuilder.new("ThemeGallery", &"theme_gallery")
	b.room("A", Vector2i(0, 0), Vector2i(5, 1))
	b.player_spawn(2, F)
	_city(0)
	_grass(W)
	_fire(W * 2)
	_ice(W * 3)
	_water(W * 4)
	var err := b.save(PATH)
	quit(0 if err == OK else 1)


# ---------------------------------------------------------------------------
# tile helpers
# ---------------------------------------------------------------------------
func _put(x: int, y: int, row: int, col: int) -> void:
	b.tiles.set_cell(Vector2i(x, y), 0, Vector2i(col, row))


func _fill(x0: int, x1: int, y0: int, y1: int, row: int, col: int) -> void:
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			_put(x, y, row, col)


## Solid ground with a lit top edge.
func _ground(x0: int, x1: int, top: int, bottom: int, row: int) -> void:
	_fill(x0, x1, top, top, row, SOLID_TOP)
	if bottom > top:
		_fill(x0, x1, top + 1, bottom, row, SOLID)


func _back(x0: int, x1: int, y0: int, y1: int, row: int, col := BG) -> void:
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			b.bg.set_cell(Vector2i(x, y), 0, Vector2i(col, row))


func _ladder(x: int, top: int, bottom: int, row: int) -> void:
	_put(x, top, row, LADDER_TOP)
	_fill(x, x, top + 1, bottom, row, LADDER)


func _breakable(x0: int, x1: int, y0: int, y1: int, row: int) -> void:
	b._has_breakables = true
	_fill(x0, x1, y0, y1, row, BREAKABLE)


# ---------------------------------------------------------------------------
# thing helpers
# ---------------------------------------------------------------------------
## A rect-anchored scene over cells x0..x1, y0..y1.
func _rect(path: String, node_name: String, x0: int, x1: int, y0: int, y1: int, props := {}) -> Node2D:
	var node := b.spawn(path, node_name, x0, y0, props)
	node.name = node_name
	node.position = Vector2(x0 * T, y0 * T)
	node.set(&"size", Vector2((x1 - x0 + 1) * T, (y1 - y0 + 1) * T))
	return node


func _hazard(node_name: String, x0: int, x1: int, y0: int, y1: int, props := {}) -> Node2D:
	return _rect("res://src/level/hazard.tscn", node_name, x0, x1, y0, y1, props)


## Floor anchor: standing in cell (cx, cy), feet on the floor below it.
func _on_floor(path: String, node_name: String, cx: int, cy: int, props := {}) -> Node2D:
	var node := b.spawn(path, node_name, cx, cy + 1, props)
	node.name = node_name
	return node


## Ceiling anchor: hanging from the top of cell (cx, cy).
func _on_ceiling(path: String, node_name: String, cx: int, cy: int, props := {}) -> Node2D:
	var node := b.spawn(path, node_name, cx, cy, props)
	node.name = node_name
	node.position = Vector2(cx * T + T * 0.5, cy * T)
	return node


## Centre anchor.
func _centred(path: String, node_name: String, cx: int, cy: int, props := {}) -> Node2D:
	var node := b.spawn(path, node_name, cx, cy, props)
	node.name = node_name
	node.position = Vector2(cx * T + T * 0.5, cy * T + T * 0.5)
	return node


## This screen's far background, shown while the camera is on it.
func _backdrop(sx: int, scenery: int) -> void:
	var node: CanvasLayer = (load("res://src/level/backdrop.tscn") as PackedScene).instantiate()
	node.name = "Backdrop%d" % scenery
	node.set(&"theme", scenery)
	node.set(&"area", Rect2(sx * T, 0, W * T, Grid.SCREEN.y * T))
	b.root.add_child(node)


# ---------------------------------------------------------------------------
# the screens
# ---------------------------------------------------------------------------
func _city(sx: int) -> void:
	var r := CITY
	_backdrop(sx, 1)
	b.sign("CITY", sx + 6, 1.5, 0.6)
	# three buildings behind, windows in a grid
	for spec in [[1, 6, 5], [9, 14, 3], [19, 25, 6]]:
		_back(sx + spec[0], sx + spec[1], spec[2], F - 1, r)
		for x in range(sx + spec[0] + 1, sx + spec[1], 2):
			for y in range(spec[2] + 1, F - 1, 2):
				b.bg.set_cell(Vector2i(x, y), 0, Vector2i(BG_ALT, r))
	_ground(sx, sx + 26, F, BOTTOM, r)
	_fill(sx, sx, 0, F - 1, r, SOLID)
	# a fire escape, and a building with a ladder up its side
	_fill(sx + 5, sx + 7, F - 3, F - 3, r, ONEWAY)
	_fill(sx + 16, sx + 18, 8, F - 1, r, SOLID_ALT)
	_fill(sx + 16, sx + 18, 7, 7, r, SOLID_TOP)
	_ladder(sx + 15, 7, F - 1, r)
	_breakable(sx + 22, sx + 22, F - 1, F - 1, r)
	for x in [sx + 3, sx + 13, sx + 20]:
		_put(x, F - 1, r, DECOR)
	_hazard("Electric", sx + 24, sx + 25, F - 1, F - 1, {&"look": Hazard.Look.ELECTRIC, &"on_time": 1.0, &"off_time": 1.5})
	# a walker carrying a large health capsule: it always drops it, once
	b.enemy("walker", sx + 11, F, {&"carries": Pickup.Kind.HEALTH_LARGE}).name = "Carrier"


func _grass(sx: int) -> void:
	var r := GRASS
	_backdrop(sx, 2)
	b.sign("GRASSY PLAINS", sx + 6, 1.5, 0.6)
	_back(sx + 3, sx + 10, 7, F - 1, r)
	_back(sx + 13, sx + 20, 9, F - 1, r, BG_ALT)
	_ground(sx, sx + 26, F, BOTTOM, r)
	# a hill with stones in it
	_ground(sx + 4, sx + 8, 10, F - 1, r)
	_fill(sx + 5, sx + 7, 11, F - 1, r, SOLID_ALT)
	_put(sx + 5, 9, r, DECOR)
	_hazard("Thorns", sx + 9, sx + 11, F - 1, F - 1, {&"look": Hazard.Look.THORNS})
	# a wooden ladder to a bridge
	_ladder(sx + 13, 7, F - 1, r)
	_fill(sx + 14, sx + 16, 7, 7, r, ONEWAY)
	_breakable(sx + 18, sx + 18, F - 1, F - 1, r)
	# a spring up to a high ledge with a prize on it
	_on_floor("res://src/hazards/spring.tscn", "Spring", sx + 20, F - 1, {&"power": 6.0})
	_ground(sx + 21, sx + 25, 6, 6, r)
	b.pickup(sx + 23, 6, Pickup.Kind.ENERGY_LARGE).name = "LedgePrize"
	for x in [sx + 1, sx + 2, sx + 19, sx + 26]:
		_put(x, F - 1, r, DECOR)


func _fire(sx: int) -> void:
	var r := FIRE
	_backdrop(sx, 3)
	b.sign("FIRE", sx + 6, 1.5, 0.6)
	_back(sx + 1, sx + 26, 7, F - 1, r)
	_back(sx + 7, sx + 11, 8, 10, r, BG_ALT)
	_back(sx + 1, sx + 4, 7, 10, r, BG_ALT)
	_ground(sx, sx + 4, F, BOTTOM, r)
	_ground(sx + 8, sx + 26, F, BOTTOM, r)
	# a lava pit, three tiles across
	_fill(sx + 5, sx + 7, BOTTOM, BOTTOM, r, SOLID)
	_hazard("Lava", sx + 5, sx + 7, F + 1, BOTTOM - 1, {&"look": Hazard.Look.LAVA})
	# a flame jet out of a basalt nozzle
	_fill(sx + 12, sx + 12, F - 1, F - 1, r, SOLID_ALT)
	_hazard("FlameJet", sx + 12, sx + 12, F - 4, F - 2, {&"look": Hazard.Look.FIRE, &"on_time": 1.2, &"off_time": 1.6})
	# a fire bar on a basalt block
	_put(sx + 18, 8, r, SOLID_ALT)
	_centred("res://src/hazards/fire_bar.tscn", "FireBar", sx + 18, 8, {&"length": 5, &"speed": 100.0})
	_fill(sx + 21, sx + 23, 9, 9, r, ONEWAY)
	_ladder(sx + 20, 9, F - 1, r)
	_breakable(sx + 25, sx + 25, F - 1, F - 1, r)
	for x in [sx + 2, sx + 10, sx + 15, sx + 24]:
		_put(x, F - 1, r, DECOR)


func _ice(sx: int) -> void:
	var r := ICE
	_backdrop(sx, 4)
	b.sign("ICE", sx + 6, 1.5, 0.6)
	_back(sx + 1, sx + 26, 6, F - 1, r)
	_back(sx + 10, sx + 13, 7, 10, r, BG_ALT)
	_ground(sx, sx + 3, F, BOTTOM, r)
	# a slippery ice floor
	_fill(sx + 4, sx + 11, F, F, r, SOLID_ALT)
	_fill(sx + 4, sx + 11, F + 1, BOTTOM, r, SOLID)
	_ground(sx + 12, sx + 26, F, BOTTOM, r)
	_hazard("IceSpikes", sx + 13, sx + 14, F - 1, F - 1, {&"look": Hazard.Look.ICE_SPIKES})
	_fill(sx + 6, sx + 8, 9, 9, r, ONEWAY)
	_breakable(sx + 2, sx + 2, F - 1, F - 1, r)
	# an overhang with icicles under it, and a ladder up to it
	_ground(sx + 17, sx + 24, 6, 7, r)
	_on_ceiling("res://src/hazards/falling_hazard.tscn", "Icicle1", sx + 18, 8)
	_on_ceiling("res://src/hazards/falling_hazard.tscn", "Icicle2", sx + 20, 8)
	_on_ceiling("res://src/hazards/falling_hazard.tscn", "Rubble", sx + 22, 8,
		{&"look": FallingHazard.Look.RUBBLE})
	_ladder(sx + 25, 6, F - 1, r)
	for x in [sx + 1, sx + 15, sx + 26]:
		_put(x, F - 1, r, DECOR)


func _water(sx: int) -> void:
	var r := WATER
	_backdrop(sx, 5)
	b.sign("WATER", sx + 6, 1.5, 0.6)
	# the pool's banks and floor
	_ground(sx, sx, 9, BOTTOM, r)
	_ground(sx + 24, sx + 26, 9, BOTTOM, r)
	_fill(sx + 26, sx + 26, 0, 8, r, SOLID)
	_ground(sx + 1, sx + 23, BOTTOM, BOTTOM, r)
	_back(sx + 1, sx + 23, 10, BOTTOM - 1, r)
	_back(sx + 11, sx + 11, 5, 9, r, BG_ALT)
	_back(sx + 18, sx + 18, 6, 9, r, BG_ALT)
	# inside: coral, a rock shelf, urchins, a current, a ladder out
	_fill(sx + 5, sx + 6, BOTTOM - 2, BOTTOM - 1, r, SOLID_ALT)
	_fill(sx + 5, sx + 6, BOTTOM - 3, BOTTOM - 3, r, SOLID_TOP)
	_fill(sx + 9, sx + 11, 11, 11, r, ONEWAY)
	_hazard("Urchins", sx + 13, sx + 14, BOTTOM - 1, BOTTOM - 1, {&"look": Hazard.Look.URCHIN})
	_breakable(sx + 16, sx + 16, BOTTOM - 1, BOTTOM - 1, r)
	_ladder(sx + 23, 9, BOTTOM - 1, r)
	for x in [sx + 2, sx + 8, sx + 18, sx + 21]:
		_put(x, BOTTOM - 1, r, DECOR)
	_rect("res://src/hazards/water_zone.tscn", "Water", sx + 1, sx + 23, 9, BOTTOM - 1)
	_rect("res://src/hazards/current_zone.tscn", "Current", sx + 17, sx + 22, 10, BOTTOM - 1, {&"push": Vector2(-60, 0)})
