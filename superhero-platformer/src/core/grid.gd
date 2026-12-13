class_name Grid
extends RefCounted
## The level grid: one source of truth for the tile size, shared by the game,
## the level editor, the generators and the tests.
##
## Tiles are 16 x 16 px, NES-metatile size. The screen is 432 x 240, so one
## screen is 27 x 15 tiles. The hero (12 x 24) is a tile and a half tall and
## jumps about four tiles.
##
## Before the switch to 16 px the grid was 8 px (54 x 30 a screen); editor
## level files from then are converted when they're opened (EditorLevel).

## Pixels a tile.
const T := 16
## Half a tile, for centres.
const HALF := 8
## Tiles a screen.
const SCREEN := Vector2i(27, 15)
## Pixels a screen (the viewport).
const SCREEN_PX := Vector2i(432, 240)


## Pixel position of a cell's top-left corner.
static func to_px(cell: Vector2i) -> Vector2:
	return Vector2(cell * T)


## Pixel position of a cell's centre.
static func centre(cell: Vector2i) -> Vector2:
	return Vector2(cell * T) + Vector2(HALF, HALF)


## The cell holding a pixel position.
static func cell_at(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / T), floori(point.y / T))
