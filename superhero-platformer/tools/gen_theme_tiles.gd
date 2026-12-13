extends SceneTree
## Draws assets/greybox/tiles.png -- six theme rows of 16 x 16 tiles -- and
## writes the TileSet (assets/greybox/tileset.tres) to match. Run from the
## project folder:
##
##     godot --headless --path . --script tools/gen_theme_tiles.gd
##     godot --headless --path . --import
##
## Rows: 0 greybox, 1 city, 2 grassy plains, 3 fire, 4 ice, 5 water. One tile per
## column, the same columns on every row (docs/level-editor.md, contract 1):
##
##   0 SOLID   1 SOLID_TOP   2 LADDER   3 LADDER_TOP   4 ONEWAY
##   5 BG      6 BREAKABLE   7 SOLID_ALT   8 BG_ALT   9 DECOR
##
## The greybox row has the first seven only (the editor falls back for the rest).
##
## Tiles are painted in code rather than from pixel patterns: brick courses,
## rivets, tufts, cracks and shine, NES style, from each theme's palette.
## Foreground tiles are lit from the top left; back-wall tiles (BG, BG_ALT) use
## a dark, low-contrast trio (B, G, H) so the hero and the foreground always
## read in front of them. Everything is deterministic: running this twice gives
## the same png.
##
## WARNING: this OVERWRITES tiles.png and tileset.tres.

const TILE := Grid.T
const COLUMNS := 10
const ROWS := 6
const PNG := "res://assets/greybox/tiles.png"
const TRES := "res://assets/greybox/tileset.tres"
## The greybox row: 7 tiles.
const GREY_COLUMNS := 7

const SOLID_COLUMNS := [0, 1, 6, 7]
const ONEWAY_COLUMNS := [4]
const LADDER_COLUMNS := [2, 3]
const BREAKABLE_COLUMNS := [6]
## (column, row) -> surface value. 1 = ice.
const SURFACES := {Vector2i(7, 4): 1}
## How thick a one-way platform is, from the top of its tile. Its art fills
## the same band.
const PLATE := 4

const PALETTES := [
	# 0: greybox -- steel panels, yellow ladders, an orange plank
	{
		"k": "16141e", "w": "c4c8d4", "l": "9ea2b0", "m": "7c808e", "d": "585c6a", "s": "3e4150",
		"L": "f0d060", "M": "c8a038", "D": "7a5c1c",
		"o": "f0a050", "O": "c07030", "x": "6a3c18",
		"P": "c8ccd6", "Q": "a4a8b4", "U": "62667a", "X": "e08040",
		"B": "22232e", "G": "2c2e3a", "H": "363847",
	},
	# 1: city -- brick, concrete cornices, lit windows, steel
	{
		"k": "120e1a", "d": "4a2630", "n": "6c322e", "m": "8e4236", "l": "b45c40", "h": "cc7454",
		"w": "d6d2de", "g": "8c8a9c", "s": "56546c",
		"y": "f2cf5a", "Y": "fff2a8", "q": "2a3858", "o": "6a5a38", "O": "7e6c40",
		"L": "b8bcc8", "M": "7c8094", "D": "44465a",
		"P": "d6d2de", "Q": "a8a6b6", "U": "5a586e", "X": "1e1a28",
		"B": "1a1626", "G": "242036", "H": "2e2944",
	},
	# 2: grassy plains -- dirt, grass, stones, wood
	{
		"k": "1e140c", "h": "b8f070", "l": "64c040", "g": "2e8030",
		"e": "c88a50", "m": "9c623a", "d": "663a22",
		"R": "bcbec8", "r": "8a8c98", "S": "4e505c",
		"f": "f8e050", "F": "f06090",
		"L": "dca464", "M": "a06a38", "D": "5c3a1e",
		"P": "d8d0bc", "Q": "aca490", "U": "6a6454", "X": "2a241a",
		"B": "22160e", "G": "302014", "H": "3e2a1a",
		"J": "143018", "K": "1c4222", "N": "26552c",
	},
	# 3: fire -- basalt, magma cracks, hot iron
	{
		"k": "120606", "d": "2e1a1c", "m": "4a2a2a", "l": "6a3c34", "h": "92583e",
		"r": "a82410", "a": "f07818", "A": "ffd040",
		"L": "a08c88", "M": "6a5654", "D": "3a2c2c",
		"P": "8a5e4c", "Q": "684236", "U": "3a2020", "X": "f07818",
		"B": "1e0a0a", "G": "2a1010", "H": "361616", "v": "5a1c10",
	},
	# 4: ice -- packed snow, glassy ice
	{
		"k": "182040", "w": "f4fbff", "s": "c8dcf0", "n": "94b0d8", "d": "5c78a8",
		"i": "b0f0ff", "j": "5cc4f4", "c": "2c86cc", "W": "ffffff",
		"L": "e0f0ff", "M": "90b8e0", "D": "4a6a9c",
		"P": "e4f8ff", "Q": "a4dcf4", "U": "5890c0", "X": "24508a",
		"B": "142038", "G": "1c2c4a", "H": "26395a",
	},
	# 5: water -- sand, rock, coral, seaweed
	{
		"k": "0a1a2a", "Y": "f4e0a0", "y": "d8b870", "u": "a8884c",
		"R": "8296ae", "r": "5a6e86", "S": "3a4a62",
		"o": "ff9aa8", "p": "e85468", "q": "a02c48",
		"l": "70d080", "g": "3aa860", "e": "1e7040",
		"L": "e0c088", "M": "a88850", "D": "6a5430",
		"P": "f0d898", "Q": "c8a868", "U": "8a6e40", "X": "4a3820",
		"B": "0a2440", "G": "0f3050", "H": "163c60",
	},
]

var _img: Image
var _o := Vector2i.ZERO
var _pal := {}
var _row := 0


func _initialize() -> void:
	var ok := _build_png()
	if ok:
		ok = _write_tileset() == OK
	print("gen_theme_tiles: ", "done" if ok else "FAILED")
	quit(0 if ok else 1)


func _build_png() -> bool:
	_img = Image.create_empty(COLUMNS * TILE, ROWS * TILE, false, Image.FORMAT_RGBA8)
	_img.fill(Color(0, 0, 0, 0))
	for row in ROWS:
		_row = row
		_pal = {}
		for key in PALETTES[row]:
			_pal[key] = Color.html(PALETTES[row][key])
		for col in COLUMNS:
			if row == 0 and col >= GREY_COLUMNS:
				continue
			_o = Vector2i(col * TILE, row * TILE)
			_paint_tile(row, col)
	var err := _img.save_png(ProjectSettings.globalize_path(PNG))
	if err != OK:
		push_error("Saving %s: %s" % [PNG, error_string(err)])
		return false
	return true


# ---------------------------------------------------------------------------
# drawing kit: everything is in tile-local pixels, colours are palette keys
# ---------------------------------------------------------------------------
func P(x: int, y: int, key: String) -> void:
	if x < 0 or y < 0 or x >= TILE or y >= TILE:
		return
	if not _pal.has(key):
		push_error("row %d: no colour '%s'" % [_row, key])
		return
	_img.set_pixel(_o.x + x, _o.y + y, _pal[key])


func R(x: int, y: int, w: int, h: int, key: String) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			P(xx, yy, key)


func HL(x0: int, x1: int, y: int, key: String) -> void:
	R(x0, y, x1 - x0 + 1, 1, key)


func VL(x: int, y0: int, y1: int, key: String) -> void:
	R(x, y0, 1, y1 - y0 + 1, key)


## A deterministic 0..1 value for a pixel, so speckle is the same every run.
func N(x: int, y: int, s := 0) -> float:
	var h := (x + 1) * 374761393 + (y + 1) * 668265263 + (s + _row * 7 + 3) * 982451653
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0


## Speckles `key` over a rectangle with chance `p`.
func speckle(x: int, y: int, w: int, h: int, key: String, p: float, s := 0) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			if N(xx, yy, s) < p:
				P(xx, yy, key)


## A bevelled box: lit top and left, shadowed bottom and right.
func bevel(x: int, y: int, w: int, h: int, lit: String, face: String, dark: String) -> void:
	R(x, y, w, h, face)
	HL(x, x + w - 1, y, lit)
	VL(x, y, y + h - 1, lit)
	HL(x, x + w - 1, y + h - 1, dark)
	VL(x + w - 1, y, y + h - 1, dark)


## Running-bond bricks: courses `course` px tall, bricks `width` px wide.
func bricks(top: int, lit: String, face: String, under: String, mortar: String, course := 4, width := 8, seed := 0) -> void:
	for y in range(top, TILE):
		var row_in := (y - top) % course
		var course_i := (y - top) / course
		var offset := (course_i % 2) * (width / 2)
		for x in TILE:
			var bx := (x + offset) % width
			var key := face
			if row_in == course - 1 or bx == width - 1:
				key = mortar
			elif row_in == 0 or bx == 0:
				key = lit
			elif row_in == course - 2:
				key = under
			P(x, y, key)
	if seed > 0:
		speckle(0, top, TILE, TILE - top, under, 0.06, seed)


## Rounded cobbles on a mortar ground.
func cobbles(lit: String, face: String, dark: String, mortar: String, seed := 0) -> void:
	R(0, 0, TILE, TILE, mortar)
	var stones := [Rect2i(0, 0, 7, 5), Rect2i(8, 0, 8, 6), Rect2i(0, 6, 5, 5), Rect2i(6, 7, 6, 5),
		Rect2i(13, 7, 3, 5), Rect2i(0, 12, 8, 4), Rect2i(9, 13, 7, 3)]
	for r: Rect2i in stones:
		bevel(r.position.x, r.position.y, r.size.x - 1, r.size.y - 1, lit, face, dark)
		P(r.position.x, r.position.y, face)
	if seed > 0:
		speckle(0, 0, TILE, TILE, dark, 0.05, seed)


func ladder(rail_lit: String, rail: String, shadow: String, from := 0) -> void:
	for y in range(from, TILE):
		P(2, y, rail_lit)
		P(3, y, rail)
		P(12, y, rail_lit)
		P(13, y, rail)
	for y in [from + 1, from + 5, from + 9, from + 13]:
		if y >= TILE:
			continue
		HL(2, 13, y, rail_lit)
		if y + 1 < TILE:
			HL(4, 13, y + 1, shadow)
			P(3, y + 1, rail)


func ladder_top(rail_lit: String, rail: String, shadow: String) -> void:
	HL(0, 15, 0, rail_lit)
	HL(0, 15, 1, rail)
	HL(0, 15, 2, shadow)
	P(15, 0, rail)
	ladder(rail_lit, rail, shadow, 3)


## Cracked block: P lit edge, Q face, U shadow, X crack.
func breakable() -> void:
	bevel(0, 0, TILE, TILE, "P", "Q", "U")
	bevel(1, 1, 7, 7, "P", "Q", "U")
	bevel(8, 8, 7, 7, "P", "Q", "U")
	# the crack, zigzagging from the top edge to the bottom
	var crack := [Vector2i(9, 0), Vector2i(9, 1), Vector2i(8, 2), Vector2i(8, 3), Vector2i(7, 4), Vector2i(7, 5),
		Vector2i(8, 6), Vector2i(6, 6), Vector2i(5, 7), Vector2i(9, 7), Vector2i(10, 8), Vector2i(4, 8),
		Vector2i(10, 9), Vector2i(3, 9), Vector2i(11, 10), Vector2i(11, 11), Vector2i(10, 12), Vector2i(12, 12),
		Vector2i(13, 13), Vector2i(9, 13), Vector2i(9, 14), Vector2i(14, 14), Vector2i(8, 15)]
	for c: Vector2i in crack:
		P(c.x, c.y, "X")
	P(2, 12, "U")
	P(13, 3, "U")
	P(12, 4, "P")


## A one-way plate in the top PLATE px, with supports hanging under it.
func plate(lit: String, face: String, dark: String, bolt: String, struts := true) -> void:
	HL(0, 15, 0, lit)
	HL(0, 15, 1, face)
	HL(0, 15, 2, face)
	HL(0, 15, PLATE - 1, dark)
	for x in [1, 5, 9, 13]:
		P(x, 1, bolt)
	if struts:
		for x in [2, 13]:
			P(x, PLATE, dark)
			P(x + 1, PLATE, dark)
			P(x if x < 8 else x + 1, PLATE + 1, dark)


# ---------------------------------------------------------------------------
# the tiles
# ---------------------------------------------------------------------------
func _paint_tile(row: int, col: int) -> void:
	match col:
		2:
			ladder("L", "M", "D")
			return
		3:
			ladder_top("L", "M", "D")
			return
		6:
			breakable()
			return
	match row:
		0: _greybox(col)
		1: _city(col)
		2: _grass(col)
		3: _fire(col)
		4: _ice(col)
		5: _water(col)


func _greybox(col: int) -> void:
	match col:
		0:  # SOLID: a riveted steel panel
			bevel(0, 0, TILE, TILE, "l", "m", "d")
			bevel(2, 2, 12, 12, "m", "m", "d")
			HL(3, 12, 2, "d")
			VL(2, 3, 12, "d")
			HL(3, 13, 13, "l")
			VL(13, 3, 13, "l")
			for c in [Vector2i(1, 1), Vector2i(14, 1), Vector2i(1, 14), Vector2i(14, 14)]:
				P(c.x, c.y, "w")
		1:  # SOLID_TOP: the same panel under a lit ledge
			bevel(0, 0, TILE, TILE, "l", "m", "d")
			HL(0, 15, 0, "w")
			HL(0, 15, 1, "w")
			HL(0, 15, 2, "l")
			HL(0, 15, 3, "s")
			bevel(2, 5, 12, 9, "m", "m", "d")
			HL(3, 13, 13, "l")
			for c in [Vector2i(1, 6), Vector2i(14, 6), Vector2i(1, 14), Vector2i(14, 14)]:
				P(c.x, c.y, "w")
		4:  # ONEWAY: an orange plank
			plate("o", "O", "x", "x")
		5:  # BG: a dark wall panel with seams
			R(0, 0, TILE, TILE, "G")
			HL(0, 15, 0, "H")
			VL(0, 0, 15, "H")
			HL(0, 15, 15, "B")
			VL(15, 0, 15, "B")
			HL(1, 14, 8, "B")
			HL(1, 14, 9, "H")


func _city(col: int) -> void:
	match col:
		0:  # SOLID: brick
			bricks(0, "l", "m", "n", "d", 4, 8, 11)
			P(3, 1, "h")
			P(11, 9, "h")
		1:  # SOLID_TOP: a concrete cornice over brick
			bricks(6, "l", "m", "n", "d", 4, 8, 12)
			HL(0, 15, 0, "w")
			HL(0, 15, 1, "w")
			R(0, 2, TILE, 2, "g")
			HL(0, 15, 4, "s")
			HL(0, 15, 5, "k")
			for x in [2, 7, 12]:
				P(x, 2, "w")
				P(x + 1, 3, "s")
		4:  # ONEWAY: a riveted steel girder
			plate("L", "M", "D", "D")
			for x in range(0, TILE, 4):
				P(x + 2, 2, "L")
		5:  # BG: dark brick
			bricks(0, "H", "G", "G", "B", 4, 8)
		7:  # SOLID_ALT: a lit window in a concrete wall
			bevel(0, 0, TILE, TILE, "w", "g", "s")
			R(2, 2, 12, 11, "k")
			R(3, 3, 4, 4, "y")
			R(9, 3, 4, 4, "y")
			P(3, 3, "Y")
			P(4, 3, "Y")
			P(9, 3, "Y")
			R(3, 8, 4, 4, "q")
			R(9, 8, 4, 4, "y")
			P(9, 8, "Y")
			HL(1, 14, 13, "w")
			HL(1, 14, 14, "s")
		8:  # BG_ALT: a dark wall with a dim window
			R(0, 0, TILE, TILE, "G")
			R(3, 2, 10, 11, "k")
			R(4, 3, 3, 4, "o")
			R(9, 3, 3, 4, "O")
			R(4, 8, 3, 4, "B")
			R(9, 8, 3, 4, "o")
			HL(2, 13, 13, "H")
			VL(15, 0, 15, "B")
		9:  # DECOR: a street lamp
			R(5, 0, 6, 1, "k")
			R(4, 1, 8, 3, "k")
			R(5, 1, 6, 2, "Y")
			HL(5, 10, 3, "y")
			R(6, 4, 4, 1, "s")
			VL(7, 5, 14, "g")
			VL(8, 5, 14, "s")
			R(5, 14, 6, 2, "s")
			HL(5, 10, 14, "g")


func _grass(col: int) -> void:
	match col:
		0:  # SOLID: dirt
			R(0, 0, TILE, TILE, "m")
			speckle(0, 0, TILE, TILE, "d", 0.12, 1)
			speckle(0, 0, TILE, TILE, "e", 0.08, 2)
			for c in [Vector2i(4, 5), Vector2i(11, 11)]:
				R(c.x, c.y, 2, 2, "r")
				P(c.x, c.y, "R")
				P(c.x + 1, c.y + 1, "S")
		1:  # SOLID_TOP: grass on dirt
			R(0, 0, TILE, TILE, "m")
			speckle(0, 6, TILE, 10, "d", 0.12, 3)
			speckle(0, 6, TILE, 10, "e", 0.08, 4)
			R(0, 0, TILE, 4, "l")
			HL(0, 15, 0, "h")
			for x in TILE:
				# a ragged edge of grass hanging over the dirt
				var drop := 4 + int(N(x, 0, 5) * 3.0)
				VL(x, 4, drop, "g")
				if N(x, 1, 6) < 0.4:
					P(x, 1, "h")
			for x in [2, 7, 12]:
				P(x, 2, "g")
		4:  # ONEWAY: a wooden plank
			plate("L", "M", "D", "k")
			for x in [3, 8, 11]:
				P(x, 2, "D")
		5:  # BG: dark earth
			R(0, 0, TILE, TILE, "G")
			speckle(0, 0, TILE, TILE, "B", 0.1, 7)
			speckle(0, 0, TILE, TILE, "H", 0.08, 8)
		7:  # SOLID_ALT: dirt with stones
			R(0, 0, TILE, TILE, "m")
			speckle(0, 0, TILE, TILE, "d", 0.1, 9)
			for r in [Rect2i(1, 1, 6, 4), Rect2i(9, 3, 5, 4), Rect2i(3, 8, 5, 4), Rect2i(10, 10, 5, 5)]:
				bevel(r.position.x, r.position.y, r.size.x, r.size.y, "R", "r", "S")
				P(r.position.x, r.position.y, "m")
		8:  # BG_ALT: a dark hedge
			R(0, 0, TILE, TILE, "K")
			speckle(0, 0, TILE, TILE, "J", 0.22, 10)
			speckle(0, 0, TILE, TILE, "N", 0.14, 11)
		9:  # DECOR: grass tufts and a flower
			for x in [1, 3, 4, 9, 10, 12, 14]:
				var h := 2 + int(N(x, 0, 12) * 4.0)
				VL(x, TILE - h, TILE - 1, "l")
				P(x, TILE - h, "h")
				P(x, TILE - 1, "g")
			VL(7, 7, 15, "g")
			P(6, 5, "F")
			P(8, 5, "F")
			P(7, 4, "F")
			P(7, 6, "F")
			P(7, 5, "f")
			HL(0, 15, 15, "g")


func _fire(col: int) -> void:
	match col:
		0:  # SOLID: basalt with a glowing crack
			R(0, 0, TILE, TILE, "m")
			speckle(0, 0, TILE, TILE, "l", 0.08, 1)
			speckle(0, 0, TILE, TILE, "d", 0.1, 2)
			for c in [Vector2i(3, 9), Vector2i(4, 10), Vector2i(5, 10), Vector2i(6, 11), Vector2i(7, 11),
					Vector2i(8, 12), Vector2i(9, 12), Vector2i(10, 11), Vector2i(11, 11)]:
				P(c.x, c.y, "r")
				P(c.x, c.y - 1, "a")
			P(6, 10, "A")
			P(9, 11, "A")
			HL(0, 15, 15, "d")
		1:  # SOLID_TOP: a lit rock edge
			R(0, 0, TILE, TILE, "m")
			speckle(0, 5, TILE, 11, "d", 0.1, 3)
			HL(0, 15, 0, "h")
			HL(0, 15, 1, "h")
			R(0, 2, TILE, 2, "l")
			for x in TILE:
				if N(x, 4, 4) < 0.5:
					P(x, 4, "l")
			for c in [Vector2i(3, 11), Vector2i(4, 12), Vector2i(5, 12), Vector2i(12, 9), Vector2i(13, 10)]:
				P(c.x, c.y, "r")
			P(4, 11, "a")
			P(12, 8, "a")
		4:  # ONEWAY: a hot iron grate
			plate("L", "M", "D", "a")
			P(3, 2, "r")
			P(11, 2, "r")
		5:  # BG: dark rock
			R(0, 0, TILE, TILE, "G")
			speckle(0, 0, TILE, TILE, "H", 0.1, 5)
			speckle(0, 0, TILE, TILE, "B", 0.1, 6)
		7:  # SOLID_ALT: basalt columns
			for x in TILE:
				var c := x % 5
				var key := "m"
				if c == 0:
					key = "h"
				elif c == 1:
					key = "l"
				elif c == 4:
					key = "d"
				VL(x, 0, 15, key)
			for x in [0, 5, 10, 15]:
				var y := int(N(x, 0, 7) * 12.0)
				HL(x, mini(x + 4, 15), y, "d")
				HL(x, mini(x + 4, 15), y + 1, "h")
		8:  # BG_ALT: dark rock with a dim vein
			R(0, 0, TILE, TILE, "G")
			speckle(0, 0, TILE, TILE, "H", 0.08, 8)
			for i in TILE:
				P(15 - i, i, "v")
				if i % 3 == 0:
					P(15 - i, i + 1, "v")
		9:  # DECOR: a lick of flame
			var rows := ["........a.......", ".......aA.......", ".......aAa......", "......aAAa......",
				"......aAAAa.....", ".....aAAAAa..a..", ".a...aAAAAAa.aa.", ".aa.aAAAAAAa.aA.",
				"raAaaAAAAAAAaaAa", "raAAAAAAAAAAAAar", "rraAAAAAAAAAAarr", "rraaAAAAAAAAaarr",
				".rraaaAAAAaaarr.", "..rrraaaaaaarr..", "...rrrrrrrrrr...", "....rrrrrrrr...."]
			_rows(rows)


func _ice(col: int) -> void:
	match col:
		0:  # SOLID: frozen blocks
			for b in [Vector2i(0, 0), Vector2i(8, 0), Vector2i(0, 8), Vector2i(8, 8)]:
				bevel(b.x, b.y, 8, 8, "s", "n", "d")
			P(3, 3, "s")
			P(12, 11, "s")
			P(10, 2, "w")
		1:  # SOLID_TOP: a snow cap
			bevel(0, 8, 8, 8, "s", "n", "d")
			bevel(8, 8, 8, 8, "s", "n", "d")
			R(0, 0, TILE, 8, "n")
			for x in TILE:
				var depth := 5 + int(N(x, 0, 2) * 3.0)
				VL(x, 0, depth - 1, "w")
				P(x, depth, "s")
			HL(0, 15, 0, "W")
			P(4, 2, "s")
			P(11, 3, "s")
		4:  # ONEWAY: an ice ledge with icicles
			HL(0, 15, 0, "w")
			HL(0, 15, 1, "i")
			HL(0, 15, 2, "j")
			HL(0, 15, PLATE - 1, "c")
			for icicle in [Vector3i(2, 4, 0), Vector3i(6, 2, 0), Vector3i(10, 5, 0), Vector3i(13, 2, 0)]:
				VL(icicle.x, PLATE, PLATE + icicle.y - 1, "j")
				P(icicle.x, PLATE + icicle.y - 1, "c")
		5:  # BG: dark ice blocks
			for b in [Vector2i(0, 0), Vector2i(8, 0), Vector2i(0, 8), Vector2i(8, 8)]:
				bevel(b.x, b.y, 8, 8, "H", "G", "B")
		7:  # SOLID_ALT: slippery glassy ice
			bevel(0, 0, TILE, TILE, "i", "j", "c")
			for i in 6:
				P(2 + i, 6 - i, "W")
				P(3 + i, 6 - i, "i")
			for i in 4:
				P(8 + i, 13 - i, "i")
			P(12, 3, "W")
		8:  # BG_ALT: a frost flake
			R(0, 0, TILE, TILE, "G")
			for i in range(3, 13):
				P(i, 8, "H")
				P(8, i, "H")
			for i in range(-3, 4):
				P(8 + i, 8 + i, "H")
				P(8 + i, 8 - i, "H")
			P(8, 8, "G")
		9:  # DECOR: a snow drift
			var rows := ["................", "................", "................", "................",
				"................", "................", "................", "................",
				"................", "......ww........", "....wwwwww......", "...wwwwwwwww.ww.",
				"..wwwwswwwwwwww.", ".wwwssswwwwwwwww", "wwwssnsswwwsswww", "wssnnnnssssnnssw"]
			_rows(rows)


func _water(col: int) -> void:
	match col:
		0:  # SOLID: sea rock
			cobbles("R", "r", "S", "S", 1)
		1:  # SOLID_TOP: sand over rock
			cobbles("R", "r", "S", "S", 2)
			R(0, 0, TILE, 6, "y")
			HL(0, 15, 0, "Y")
			for x in TILE:
				var ripple := 6 + int(N(x, 0, 3) * 2.0)
				VL(x, 6, ripple, "u")
				if (x + 2) % 6 < 2:
					P(x, 2, "Y")
				if (x + 5) % 6 < 2:
					P(x, 4, "u")
		4:  # ONEWAY: a rock shelf
			plate("R", "r", "S", "S")
		5:  # BG: dark sea rock
			cobbles("H", "G", "B", "B")
		7:  # SOLID_ALT: coral
			R(0, 0, TILE, TILE, "p")
			for y in TILE:
				for x in TILE:
					var v := N(x, y, 4)
					if v < 0.14:
						P(x, y, "q")
					elif v > 0.9:
						P(x, y, "o")
			for c in [Vector2i(3, 3), Vector2i(10, 5), Vector2i(5, 11), Vector2i(12, 12)]:
				P(c.x, c.y, "q")
				P(c.x + 1, c.y, "q")
				P(c.x, c.y - 1, "o")
		8:  # BG_ALT: a sunken column
			R(0, 0, TILE, TILE, "B")
			R(2, 0, 12, TILE, "G")
			for x in [4, 8, 12]:
				VL(x, 0, 15, "H")
			HL(2, 13, 0, "H")
			HL(1, 14, 1, "H")
		9:  # DECOR: seaweed
			var rows := ["..........l.....", ".........lg.....", "....l....ge.....", "...lg...lg......",
				"...ge...ge...l..", "....gl..eg..lg..", "....eg...gl.ge..", "...lg...eg..eg..",
				"...ge...lg...gl.", "....gl..ge...eg.", "....eg...gl.lg..", "...lg....eg.ge..",
				"...ge...lg...gl.", "....gl..ge...eg.", "....eg..eg..eg..", "...gege.gge.gge."]
			_rows(rows)


## Paints a tile from 16 lines of palette letters ("." is clear).
func _rows(rows: Array) -> void:
	for y in rows.size():
		var line: String = rows[y]
		for x in line.length():
			if line[x] != ".":
				P(x, y, line[x])


# ---------------------------------------------------------------------------
# the tileset
# ---------------------------------------------------------------------------
## The TileSet, as text. The uids are the ones Godot gave these files when they
## were first imported: every scene that uses the tileset refers to it by uid.
func _write_tileset() -> Error:
	var h := TILE / 2
	var box := "PackedVector2Array(%d, %d, %d, %d, %d, %d, %d, %d)" % [-h, -h, h, -h, h, h, -h, h]
	var plate_poly := "PackedVector2Array(%d, %d, %d, %d, %d, %d, %d, %d)" % [-h, -h, h, -h, h, -h + PLATE, -h, -h + PLATE]
	var lines := PackedStringArray([
		'[gd_resource type="TileSet" load_steps=3 format=3 uid="uid://ddjr33bltofk8"]',
		"",
		'[ext_resource type="Texture2D" uid="uid://g3wacbiotyqe" path="res://assets/greybox/tiles.png" id="1_tiles"]',
		"",
		'[sub_resource type="TileSetAtlasSource" id="TileSetAtlasSource_grey"]',
		'texture = ExtResource("1_tiles")',
		"texture_region_size = Vector2i(%d, %d)" % [TILE, TILE],
	])
	for row in ROWS:
		for col in COLUMNS:
			if row == 0 and col >= GREY_COLUMNS:
				continue
			var id := "%d:%d/0" % [col, row]
			lines.append("%s = 0" % id)
			if col in SOLID_COLUMNS:
				lines.append("%s/physics_layer_0/polygon_0/points = %s" % [id, box])
			elif col in ONEWAY_COLUMNS:
				lines.append("%s/physics_layer_0/polygon_0/points = %s" % [id, plate_poly])
				lines.append("%s/physics_layer_0/polygon_0/one_way = true" % id)
			if col in LADDER_COLUMNS:
				lines.append("%s/custom_data_0 = true" % id)
			if col in BREAKABLE_COLUMNS:
				lines.append("%s/custom_data_1 = true" % id)
			if SURFACES.has(Vector2i(col, row)):
				lines.append("%s/custom_data_2 = %d" % [id, SURFACES[Vector2i(col, row)]])
	lines.append_array(PackedStringArray([
		"",
		"[resource]",
		"tile_size = Vector2i(%d, %d)" % [TILE, TILE],
		"physics_layer_0/collision_layer = 1",
		'custom_data_layer_0/name = "ladder"',
		"custom_data_layer_0/type = 1",
		'custom_data_layer_1/name = "breakable"',
		"custom_data_layer_1/type = 1",
		'custom_data_layer_2/name = "surface"',
		"custom_data_layer_2/type = 2",
		'sources/0 = SubResource("TileSetAtlasSource_grey")',
		"",
	]))
	var file := FileAccess.open(ProjectSettings.globalize_path(TRES), FileAccess.WRITE)
	if file == null:
		push_error("Can't write %s" % TRES)
		return FileAccess.get_open_error()
	file.store_string("\n".join(lines))
	file.close()
	return OK
