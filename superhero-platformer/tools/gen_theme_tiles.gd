extends SceneTree
## Draws the five theme rows of assets/greybox/tiles.png and writes the TileSet
## (assets/greybox/tileset.tres) to match. Run from the project folder:
##
##     godot --headless --path . --script tools/gen_theme_tiles.gd
##     godot --headless --path . --import
##
## Row 0 is the original greybox row: it's copied across from the current png
## pixel for pixel, and its tile data is written exactly as before, so every
## existing level looks and plays the same. Rows 1..5 are city, grassy plains,
## fire, ice and water, one 8x8 tile per column (docs/level-editor.md, contract 1):
##
##   0 SOLID   1 SOLID_TOP   2 LADDER   3 LADDER_TOP   4 ONEWAY
##   5 BG      6 BREAKABLE   7 SOLID_ALT   8 BG_ALT   9 DECOR
##
## Each tile is drawn from an 8-line pattern; each letter is a colour from the
## theme's palette and "." is clear. Foreground tiles are lit from the top left;
## back-wall tiles (BG, BG_ALT) use a dark, low-contrast trio (B, G, H) so the
## hero and the foreground always read in front of them.
##
## WARNING: this OVERWRITES tiles.png and tileset.tres.

const TILE := 8
const COLUMNS := 10
const ROWS := 6
const PNG := "res://assets/greybox/tiles.png"
const TRES := "res://assets/greybox/tileset.tres"
## The original greybox row: 7 tiles.
const GREY_COLUMNS := 7

const SOLID_COLUMNS := [0, 1, 6, 7]
const ONEWAY_COLUMNS := [4]
const LADDER_COLUMNS := [2, 3]
const BREAKABLE_COLUMNS := [6]
## (column, row) -> surface value. 1 = ice.
const SURFACES := {Vector2i(7, 4): 1}

# ---------------------------------------------------------------------------
# shared patterns (palette letters L/M/D for ladders, P/Q/U/X for breakables)
# ---------------------------------------------------------------------------
const LADDER := [
	".LM..LM.",
	".LM..LM.",
	".LLLLLM.",
	".LMDDLM.",
	".LM..LM.",
	".LM..LM.",
	".LLLLLM.",
	".LMDDLM.",
]
const LADDER_TOP := [
	"LLLLLLLM",
	"MDDDDDDD",
	".LM..LM.",
	".LM..LM.",
	".LM..LM.",
	".LM..LM.",
	".LLLLLM.",
	".LMDDLM.",
]
## A bevelled block with a crack through it: P lit edge, Q face, U shadow, X crack.
const BREAKABLE := [
	"PPPPXPPU",
	"PQQQXQQU",
	"PQQXQQQU",
	"PQQXQQQU",
	"PQXQXQQU",
	"PXQQQXQU",
	"PQQQQQXU",
	"UUUUUUUU",
]
const GRATE := [
	"LLLLLLLL",
	"MDMDMDMD",
	"MMMMMMMM",
	"DDDDDDDD",
	".D....D.",
	"........",
	"........",
	"........",
]
const PLANK := [
	"LLLLLLLD",
	"MkMMMkMD",
	"MMMMMMMD",
	"DDDDDDDD",
	"........",
	"........",
	"........",
	"........",
]

# ---------------------------------------------------------------------------
# themes
# ---------------------------------------------------------------------------
var THEMES := [
	# ---- 1: city -- brick, concrete cornices, lit windows, steel ----------
	{
		"name": "city",
		"palette": {
			"k": "120e1a", "d": "4a2630", "n": "6c322e", "m": "8e4236", "l": "b45c40",
			"w": "d6d2de", "g": "8c8a9c", "s": "56546c",
			"y": "f2cf5a", "Y": "fff2a8", "q": "2a3858", "o": "6a5a38", "O": "7e6c40",
			"L": "b8bcc8", "M": "7c8094", "D": "44465a",
			"P": "d6d2de", "Q": "a8a6b6", "U": "5a586e", "X": "1e1a28",
			"B": "1a1626", "G": "242036", "H": "2e2944",
		},
		"tiles": [
			[   # SOLID: brick
				"dddddddd",
				"mmmdlmmm",
				"mmmdmmmm",
				"nnndnnnn",
				"dddddddd",
				"lmmmmmmd",
				"mmmmmmmd",
				"nnnnnnnd",
			],
			[   # SOLID_TOP: concrete cornice over brick
				"wwwwwwww",
				"gwgggggg",
				"gggggggg",
				"ssssssss",
				"dddddddd",
				"lmmmmmmd",
				"mmmmmmmd",
				"nnnnnnnd",
			],
			LADDER, LADDER_TOP, GRATE,
			[   # BG: dark brick
				"BBBBBBBB",
				"GGGBHGGG",
				"GGGBGGGG",
				"GGGBGGGG",
				"BBBBBBBB",
				"HGGGGGGB",
				"GGGGGGGB",
				"GGGGGGGB",
			],
			BREAKABLE,
			[   # SOLID_ALT: a lit window in a concrete wall
				"wggggggs",
				"gkkkkkks",
				"gkYyyyks",
				"gkyyyyks",
				"gkkkkkks",
				"gkqyqqks",
				"gkqqqqks",
				"ssssssss",
			],
			[   # BG_ALT: dark wall, dim window
				"GGGGGGGB",
				"GkkkkkGB",
				"GkoOokGB",
				"GkoookGB",
				"GkkkkkGB",
				"GkBBBkGB",
				"GkBBBkGB",
				"BBBBBBBB",
			],
			[   # DECOR: street lamp
				"..kkkk..",
				".kYYYYk.",
				".kyyyyk.",
				"..kssk..",
				"...gs...",
				"...gs...",
				"...gs...",
				"..sggs..",
			],
		],
	},
	# ---- 2: grassy plains -- dirt, grass, stones, wood ---------------------
	{
		"name": "grass",
		"palette": {
			"k": "1e140c", "h": "b8f070", "l": "64c040", "g": "2e8030",
			"e": "c88a50", "m": "9c623a", "d": "663a22",
			"R": "bcbec8", "r": "8a8c98", "S": "4e505c",
			"f": "f8e050", "F": "f06090",
			"L": "dca464", "M": "a06a38", "D": "5c3a1e",
			"P": "d8d0bc", "Q": "aca490", "U": "6a6454", "X": "2a241a",
			"B": "22160e", "G": "302014", "H": "3e2a1a",
			"J": "143018", "K": "1c4222", "N": "26552c",
		},
		"tiles": [
			[   # SOLID: dirt
				"mmmmmmmm",
				"mdmmmmem",
				"mddmmmmm",
				"mmmmmemm",
				"mmmmmmmm",
				"emmmdmmm",
				"mmmmddmm",
				"mmemmmmm",
			],
			[   # SOLID_TOP: grass on dirt
				"hhlhhhhl",
				"lllllhll",
				"glllllgl",
				"ggglgggg",
				"mgmmmgmm",
				"mmmmmdmm",
				"mdmmmmem",
				"mmmemmmm",
			],
			LADDER, LADDER_TOP, PLANK,
			[   # BG: dark earth
				"GGGGGGGG",
				"GBGGGGHG",
				"GGGGGGGG",
				"GGGHGGGG",
				"GGGGGGGG",
				"GGGGBGGG",
				"HGGGGGGG",
				"GGGGGGBG",
			],
			BREAKABLE,
			[   # SOLID_ALT: dirt with stones
				"mmRRrmmm",
				"mRrrrSmm",
				"mrrrrSmd",
				"mmSSSmmm",
				"mmmmmRrm",
				"dmmmRrrS",
				"mmmmmSSm",
				"mmdmmmmm",
			],
			[   # BG_ALT: dark hedge
				"KKJKNKKJ",
				"KNKKKKJK",
				"JKKJKNKK",
				"KKJKKKKJ",
				"KNKKJKNK",
				"JKKKKKKJ",
				"KKJNKJKK",
				"KKKKKKJK",
			],
			[   # DECOR: grass tuft and a flower
				"........",
				"........",
				".....F..",
				"....FfF.",
				".h...g..",
				".l.h.g.h",
				"hlglhgll",
				"lglgglgl",
			],
		],
	},
	# ---- 3: fire -- basalt, magma cracks, hot iron ------------------------
	{
		"name": "fire",
		"palette": {
			"k": "120606", "d": "2e1a1c", "m": "4a2a2a", "l": "6a3c34", "h": "92583e",
			"r": "a82410", "a": "f07818", "A": "ffd040",
			"L": "a08c88", "M": "6a5654", "D": "3a2c2c",
			"P": "8a5e4c", "Q": "684236", "U": "3a2020", "X": "f07818",
			"B": "1e0a0a", "G": "2a1010", "H": "361616", "v": "5a1c10",
		},
		"tiles": [
			[   # SOLID: basalt with a magma crack
				"mmmmmdmm",
				"mlmmmmmm",
				"mmmmmmlm",
				"mmmmmmmm",
				"mmmrmmmm",
				"mmrarmdm",
				"mmmmrmmm",
				"dmmmmmmd",
			],
			[   # SOLID_TOP: lit rock edge
				"hhhhhhhh",
				"lhllllhl",
				"llllllll",
				"dmmmdmmm",
				"mmmmmmlm",
				"mmrmmmmm",
				"mrammmmm",
				"mmmmmmdm",
			],
			LADDER, LADDER_TOP, GRATE,
			[   # BG: dark rock
				"GGGGGGGG",
				"GHGGGGBG",
				"GGGGGGGG",
				"GGBGGHGG",
				"GGGGGGGG",
				"HGGGGGGB",
				"GGGGBGGG",
				"GGGGGGGG",
			],
			BREAKABLE,
			[   # SOLID_ALT: basalt columns
				"lmmdlmmd",
				"lmmdlmmd",
				"ddddlmmd",
				"hlmdlmmd",
				"lmmdlmmd",
				"lmmddddd",
				"lmmdhlmd",
				"lmmdlmmd",
			],
			[   # BG_ALT: dark rock with a dim vein
				"GGGGGGGG",
				"GGGGGvGG",
				"GGGGvGGG",
				"GGGvvGGG",
				"GGvGGGGG",
				"GvGGGGHG",
				"vGGGGGGG",
				"GGGGGGGG",
			],
			[   # DECOR: a lick of flame
				"........",
				"....a...",
				"...aA...",
				"...aAa..",
				"..aAAa..",
				"..aAAAa.",
				".raAAAar",
				".rraaarr",
			],
		],
	},
	# ---- 4: ice -- packed snow, glassy ice --------------------------------
	{
		"name": "ice",
		"palette": {
			"k": "182040", "w": "f4fbff", "s": "c8dcf0", "n": "94b0d8", "d": "5c78a8",
			"i": "b0f0ff", "j": "5cc4f4", "c": "2c86cc", "W": "ffffff",
			"L": "e0f0ff", "M": "90b8e0", "D": "4a6a9c",
			"P": "e4f8ff", "Q": "a4dcf4", "U": "5890c0", "X": "24508a",
			"B": "142038", "G": "1c2c4a", "H": "26395a",
		},
		"tiles": [
			[   # SOLID: frozen block
				"sssssssd",
				"snnnnnnd",
				"snnsnnnd",
				"snnnnnnd",
				"snnnnsnd",
				"snsnnnnd",
				"snnnnnnd",
				"dddddddd",
			],
			[   # SOLID_TOP: snow cap
				"wwwwwwww",
				"wwwwswww",
				"swwsswws",
				"nssnnssn",
				"snnnnnnd",
				"snnsnnnd",
				"snnnnnnd",
				"dddddddd",
			],
			LADDER, LADDER_TOP,
			[   # ONEWAY: ice ledge with icicles
				"wwwwwwww",
				"iiiiiiii",
				"jjjjjjjj",
				"cccccccc",
				".jc...c.",
				"..c.....",
				"........",
				"........",
			],
			[   # BG: dark ice blocks
				"HHHHHHHG",
				"HGGGGGGB",
				"HGGGGGGB",
				"HGGGGGGB",
				"HGGGGGGB",
				"HGGGGGGB",
				"HGGGGGGB",
				"GBBBBBBB",
			],
			BREAKABLE,
			[   # SOLID_ALT: slippery glassy ice
				"iiiiiiii",
				"iWWjjjjc",
				"iWjjjjic",
				"ijjjjijc",
				"ijjjijjc",
				"ijjijjjc",
				"ijjjjjjc",
				"cccccccc",
			],
			[   # BG_ALT: a frost flake
				"GGGGGGGG",
				"GGGHGGGG",
				"GHGHGHGG",
				"GGHHHGGG",
				"HHHGHHHG",
				"GGHHHGGG",
				"GHGHGHGG",
				"GGGHGGGG",
			],
			[   # DECOR: snow drift
				"........",
				"........",
				"........",
				"........",
				"........",
				"..www...",
				".wwwwww.",
				"wwsswwww",
			],
		],
	},
	# ---- 5: water -- sand, rock, coral, seaweed ---------------------------
	{
		"name": "water",
		"palette": {
			"k": "0a1a2a", "Y": "f4e0a0", "y": "d8b870", "u": "a8884c",
			"R": "8296ae", "r": "5a6e86", "S": "3a4a62",
			"o": "ff9aa8", "p": "e85468", "q": "a02c48",
			"l": "70d080", "g": "3aa860", "e": "1e7040",
			"L": "e0c088", "M": "a88850", "D": "6a5430",
			"P": "f0d898", "Q": "c8a868", "U": "8a6e40", "X": "4a3820",
			"B": "0a2440", "G": "0f3050", "H": "163c60",
		},
		"tiles": [
			[   # SOLID: sea rock
				"RRRrSRRr",
				"RrrrSRrr",
				"rrrrSrrr",
				"SSSSSrrS",
				"RrrSSSSS",
				"RrrrSRRr",
				"rrrrSRrr",
				"SrrrSrrS",
			],
			[   # SOLID_TOP: sand over rock
				"YYYYYYYY",
				"yYyyyYyy",
				"yyyyyyyy",
				"uyyuyyyu",
				"SSuSSSuS",
				"RrrrSRRr",
				"rrrrSRrr",
				"SrrrSrrS",
			],
			LADDER, LADDER_TOP,
			[   # ONEWAY: a rock shelf
				"RRRRRRRR",
				"rrrrrrrr",
				"rSrrrSrr",
				"SSSSSSSS",
				".S...S..",
				"........",
				"........",
				"........",
			],
			[   # BG: dark sea rock
				"HHHGBHHG",
				"HGGGBHGG",
				"GGGGBGGG",
				"BBBBBGGB",
				"HGGBBBBB",
				"HGGGBHHG",
				"GGGGBHGG",
				"BGGGBGGB",
			],
			BREAKABLE,
			[   # SOLID_ALT: coral
				"opppoppp",
				"pqqppqqp",
				"pppqpppq",
				"qppppqpp",
				"opppoppp",
				"pqqppqqp",
				"pppqpppq",
				"qppppqpp",
			],
			[   # BG_ALT: a sunken column
				"BHHHHHGB",
				"BHGGHGGB",
				"BHGGHGGB",
				"BHGGHGGB",
				"BHGGHGGB",
				"BHGGHGGB",
				"BHGGHGGB",
				"BHGGHGGB",
			],
			[   # DECOR: seaweed
				"....l...",
				"...lg...",
				"...ge...",
				"..lg..l.",
				"..ge.lg.",
				"...gelg.",
				"...gege.",
				"..ggeg..",
			],
		],
	},
]


func _initialize() -> void:
	var ok := _build_png()
	if ok:
		ok = _write_tileset() == OK
	print("gen_theme_tiles: ", "done" if ok else "FAILED")
	quit(0 if ok else 1)


func _build_png() -> bool:
	var old := Image.load_from_file(ProjectSettings.globalize_path(PNG))
	if old == null or old.is_empty():
		push_error("Can't read %s" % PNG)
		return false
	old.convert(Image.FORMAT_RGBA8)
	var img := Image.create_empty(COLUMNS * TILE, ROWS * TILE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Row 0: the greybox tiles, untouched.
	img.blit_rect(old, Rect2i(0, 0, GREY_COLUMNS * TILE, TILE), Vector2i.ZERO)

	for t in THEMES.size():
		var theme: Dictionary = THEMES[t]
		var palette := {}
		for key in theme["palette"]:
			palette[key] = Color.html(theme["palette"][key])
		var tiles: Array = theme["tiles"]
		if tiles.size() != COLUMNS:
			push_error("%s has %d tiles, wants %d" % [theme["name"], tiles.size(), COLUMNS])
			return false
		for c in COLUMNS:
			var pattern: Array = tiles[c]
			if not _paint(img, pattern, palette, Vector2i(c * TILE, (t + 1) * TILE), "%s col %d" % [theme["name"], c]):
				return false
	var err := img.save_png(ProjectSettings.globalize_path(PNG))
	if err != OK:
		push_error("Saving %s: %s" % [PNG, error_string(err)])
		return false
	return true


func _paint(img: Image, pattern: Array, palette: Dictionary, origin: Vector2i, what: String) -> bool:
	if pattern.size() != TILE:
		push_error("%s: %d lines" % [what, pattern.size()])
		return false
	for y in TILE:
		var line: String = pattern[y]
		if line.length() != TILE:
			push_error("%s line %d is %d long: '%s'" % [what, y, line.length(), line])
			return false
		for x in TILE:
			var ch := line[x]
			if ch == ".":
				continue
			if not palette.has(ch):
				push_error("%s: no colour '%s'" % [what, ch])
				return false
			img.set_pixel(origin.x + x, origin.y + y, palette[ch])
	return true


## The TileSet, as text. Row 0's entries are written exactly as before. The uids
## are the ones Godot gave these files when they were first imported: every scene
## that uses the tileset refers to it by uid.
func _write_tileset() -> Error:
	var box := "PackedVector2Array(-4, -4, 4, -4, 4, 4, -4, 4)"
	var plate := "PackedVector2Array(-4, -4, 4, -4, 4, 0, -4, 0)"
	var lines := PackedStringArray([
		'[gd_resource type="TileSet" load_steps=3 format=3 uid="uid://ddjr33bltofk8"]',
		"",
		'[ext_resource type="Texture2D" uid="uid://g3wacbiotyqe" path="res://assets/greybox/tiles.png" id="1_tiles"]',
		"",
		'[sub_resource type="TileSetAtlasSource" id="TileSetAtlasSource_grey"]',
		'texture = ExtResource("1_tiles")',
		"texture_region_size = Vector2i(8, 8)",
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
				lines.append("%s/physics_layer_0/polygon_0/points = %s" % [id, plate])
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
		"tile_size = Vector2i(8, 8)",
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
