class_name Backdrop
extends CanvasLayer
## The far background of a themed stage, drawn in code behind everything: the
## level's tiles (back wall included), the hero, and the HUD all draw over it.
## Its layers scroll slower than the camera, so it reads as far away.
##
## `theme` matches the tile rows of assets/greybox/tileset.tres:
##   GREYBOX  nothing (the project's plain clear colour shows)
##   CITY     a night sky, stars and a moon, two rows of skyline
##   GRASS    a blue sky, drifting clouds, two rows of hills
##   FIRE     a dark red sky, a glowing horizon, rock spires, rising embers
##   ICE      a pale sky, snowy mountains, falling snow
##   WATER    a deep blue gradient, swaying light shafts, rising bubbles
##
## Not placed on a cell: add one to the level (any position). Give it an `area`
## and it only shows while the camera is looking inside that world rectangle,
## so one level can change scenery from room to room.

enum Scenery { GREYBOX, CITY, GRASS, FIRE, ICE, WATER }

const SCREEN := Vector2(432, 240)

@export var theme := Scenery.CITY:
	set(value):
		theme = value
		if _painter:
			_painter.queue_redraw()
## World rectangle the camera's centre has to be in for this backdrop to show.
## Empty (the default) shows it everywhere.
@export var area := Rect2()

var _painter: Node2D
var _clock := 0.0
## Camera position, scrolled by each layer's own share.
var _cam := Vector2.ZERO


func _ready() -> void:
	layer = -20
	_painter = Node2D.new()
	_painter.name = "Painter"
	add_child(_painter)
	_painter.draw.connect(_paint)


func _process(delta: float) -> void:
	_clock += delta
	var view := get_viewport()
	if view == null:
		return
	var canvas := view.get_canvas_transform()
	_cam = -canvas.origin / canvas.get_scale()
	var size := view.get_visible_rect().size
	var centre := _cam + size / canvas.get_scale() * 0.5
	var showing := theme != Scenery.GREYBOX and (area.has_area() == false or area.has_point(centre))
	_painter.visible = showing
	if showing:
		_painter.queue_redraw()


func _paint() -> void:
	match theme:
		Scenery.CITY:
			_paint_city()
		Scenery.GRASS:
			_paint_grass()
		Scenery.FIRE:
			_paint_fire()
		Scenery.ICE:
			_paint_ice()
		Scenery.WATER:
			_paint_water()


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
## Horizontal bands from `top` to `bottom` colour, NES style: no smooth ramp.
func _bands(top: Color, bottom: Color, count: int, from_y := 0.0, to_y := SCREEN.y) -> void:
	var h := (to_y - from_y) / count
	for i in count:
		var c := top.lerp(bottom, float(i) / float(maxi(count - 1, 1)))
		_painter.draw_rect(Rect2(0.0, from_y + i * h, SCREEN.x, ceilf(h)), c, true)


## How far a layer that scrolls at `factor` of the camera has moved, wrapped to
## `period` pixels.
func _scroll(factor: float, period: float) -> float:
	return fposmod(_cam.x * factor, period)


## A cheap repeatable "random" number in 0..1 for index `i`.
func _rand(i: int, salt := 0) -> float:
	return float(hash(i * 7919 + salt * 104729) % 10000) / 10000.0


## A silhouette along the bottom: `heights` is called for each x step.
func _ridge(factor: float, period: float, base_y: float, colour: Color, height: Callable, step := 4.0) -> void:
	var shift := _scroll(factor, period)
	var points := PackedVector2Array()
	points.append(Vector2(0.0, SCREEN.y))
	var x := 0.0
	while x <= SCREEN.x + step:
		points.append(Vector2(x, base_y - height.call(x + shift)))
		x += step
	points.append(Vector2(SCREEN.x + step, SCREEN.y))
	_painter.draw_colored_polygon(points, colour)


## Where something at `world_x` in a layer scrolling at `factor` lands on
## screen. The layer repeats every `period` pixels; `margin` is how wide the
## thing is, so it slides off the edge instead of popping.
func _wrap_x(world_x: float, factor: float, period: float, margin := 64.0) -> float:
	return fposmod(world_x - _cam.x * factor + margin, period) - margin


## Rows of blocky buildings, repeating every `period` pixels.
func _skyline(factor: float, period: float, base_y: float, max_h: float, body: Color, window: Color, salt: int, lit_share: float) -> void:
	var bx := 0.0
	var i := 0
	while bx < period - 20.0:
		var w := 18.0 + floorf(_rand(i, salt) * 4.0) * 6.0
		var h := 30.0 + floorf(_rand(i, salt + 1) * max_h / 8.0) * 8.0
		var left := _wrap_x(bx, factor, period)
		if left < SCREEN.x:
			_painter.draw_rect(Rect2(left, base_y - h, w - 2.0, SCREEN.y - base_y + h), body, true)
			if _rand(i, salt + 2) > 0.6:
				_painter.draw_rect(Rect2(left + 4.0, base_y - h - 6.0, 2.0, 6.0), body, true)
			# windows on a grid, some lit
			var row := 0
			var wy := base_y - h + 4.0
			while wy < SCREEN.y - 4.0:
				var col := 0
				var wx := left + 3.0
				while wx < left + w - 5.0:
					if _rand(i * 97 + row * 13 + col, salt + 3) < lit_share:
						_painter.draw_rect(Rect2(wx, wy, 2.0, 2.0), window, true)
					wx += 4.0
					col += 1
				wy += 5.0
				row += 1
		bx += w
		i += 1


## Snowy peaks, repeating every `period` pixels.
func _peaks(factor: float, period: float, base_y: float, count: int, max_h: float, rock: Color, snow: Color, salt: int) -> void:
	for i in count:
		var h := max_h * (0.55 + _rand(i, salt) * 0.45)
		var cx := _wrap_x((i + 0.5) * period / count + (_rand(i, salt + 1) - 0.5) * 30.0, factor, period, h * 1.3)
		if cx - h * 1.3 > SCREEN.x:
			continue
		var top := Vector2(cx, base_y - h)
		_painter.draw_colored_polygon(PackedVector2Array([
			Vector2(cx - h * 1.25, base_y + 1.0), top, Vector2(cx + h * 1.25, base_y + 1.0)]), rock)
		var cap := h * 0.3
		_painter.draw_colored_polygon(PackedVector2Array([
			Vector2(cx - cap * 1.25, base_y - h + cap), top, Vector2(cx + cap * 1.25, base_y - h + cap),
			Vector2(cx + cap * 0.4, base_y - h + cap * 0.8), Vector2(cx, base_y - h + cap * 1.15),
			Vector2(cx - cap * 0.5, base_y - h + cap * 0.75)]), snow)


# ---------------------------------------------------------------------------
# themes
# ---------------------------------------------------------------------------
func _paint_city() -> void:
	_bands(Color(0.04, 0.04, 0.11), Color(0.2, 0.12, 0.26), 7)
	# stars
	for i in 40:
		var sx := fposmod(_rand(i, 11) * 600.0 - _cam.x * 0.02, 600.0)
		if sx > SCREEN.x:
			continue
		var sy := _rand(i, 12) * 140.0
		var twinkle := sin(_clock * (1.0 + _rand(i, 13) * 2.0) + i) > -0.6
		if twinkle:
			_painter.draw_rect(Rect2(sx, sy, 1.0, 1.0), Color(0.85, 0.85, 1.0, 0.8), true)
	# the moon
	var moon := Vector2(330.0, 42.0)
	_painter.draw_circle(moon, 13.0, Color(0.96, 0.93, 0.78))
	_painter.draw_circle(moon + Vector2(5.0, -3.0), 11.0, Color(0.05, 0.05, 0.12).lerp(Color(0.2, 0.12, 0.26), 0.15))
	_skyline(0.1, 640.0, 175.0, 70.0, Color(0.13, 0.11, 0.22), Color(0.55, 0.48, 0.3), 1, 0.18)
	_skyline(0.25, 720.0, 205.0, 90.0, Color(0.07, 0.06, 0.13), Color(0.92, 0.78, 0.38), 2, 0.25)


func _paint_grass() -> void:
	_bands(Color(0.36, 0.6, 0.98), Color(0.72, 0.88, 1.0), 6, 0.0, 170.0)
	_painter.draw_rect(Rect2(0.0, 170.0, SCREEN.x, 70.0), Color(0.72, 0.88, 1.0), true)
	# clouds, drifting
	for i in 6:
		var cx := fposmod(_rand(i, 21) * 700.0 - _cam.x * 0.05 + _clock * 4.0, 700.0) - 60.0
		var cy := 24.0 + _rand(i, 22) * 70.0
		var w := 24.0 + _rand(i, 23) * 24.0
		var white := Color(1, 1, 1)
		var shade := Color(0.82, 0.9, 1.0)
		_painter.draw_rect(Rect2(cx, cy + 4.0, w, 6.0), shade, true)
		_painter.draw_rect(Rect2(cx + 2.0, cy, w - 4.0, 8.0), white, true)
		_painter.draw_rect(Rect2(cx + w * 0.3, cy - 4.0, w * 0.35, 6.0), white, true)
	_ridge(0.12, 1257.0, 172.0, Color(0.5, 0.76, 0.6),
		func(x: float) -> float: return 26.0 + sin(x * 0.01) * 16.0 + sin(x * 0.027) * 8.0)
	_ridge(0.3, 1047.0, 200.0, Color(0.24, 0.55, 0.32),
		func(x: float) -> float: return 18.0 + sin(x * 0.018 + 1.0) * 14.0 + sin(x * 0.05) * 4.0)
	_ridge(0.3, 1047.0, 205.0, Color(0.18, 0.44, 0.26),
		func(x: float) -> float: return 10.0 + sin(x * 0.018 + 1.0) * 14.0 + sin(x * 0.05) * 4.0 - 6.0)


func _paint_fire() -> void:
	_bands(Color(0.07, 0.02, 0.03), Color(0.36, 0.08, 0.03), 7, 0.0, 200.0)
	_painter.draw_rect(Rect2(0.0, 200.0, SCREEN.x, 40.0), Color(0.36, 0.08, 0.03), true)
	# a glowing horizon of lava far off
	var glow := 0.85 + 0.15 * sin(_clock * 2.0)
	_painter.draw_rect(Rect2(0.0, 196.0, SCREEN.x, 44.0), Color(0.62, 0.16, 0.03) * Color(glow, glow, glow), true)
	_painter.draw_rect(Rect2(0.0, 196.0, SCREEN.x, 2.0), Color(1.0, 0.55, 0.12), true)
	# rock spires
	_ridge(0.1, 1131.0, 200.0, Color(0.12, 0.04, 0.05),
		func(x: float) -> float: return maxf(0.0, 30.0 + sin(x * 0.02) * 20.0 + absf(sin(x * 0.11)) * 26.0 - 10.0))
	_ridge(0.25, 997.0, 225.0, Color(0.06, 0.02, 0.03),
		func(x: float) -> float: return maxf(0.0, 20.0 + sin(x * 0.03 + 2.0) * 16.0 + absf(sin(x * 0.17)) * 18.0))
	# embers, rising and swaying
	for i in 36:
		var speed := 14.0 + _rand(i, 31) * 22.0
		var ey := SCREEN.y - fposmod(_rand(i, 32) * 260.0 + _clock * speed, 260.0)
		var ex := fposmod(_rand(i, 33) * 500.0 - _cam.x * 0.35 + sin(_clock * 1.5 + i) * 6.0, 500.0)
		if ex > SCREEN.x:
			continue
		var hot := Color(1.0, 0.85, 0.35) if i % 3 == 0 else Color(1.0, 0.45, 0.1)
		_painter.draw_rect(Rect2(ex, ey, 1.0 + float(i % 2), 1.0 + float(i % 2)), hot, true)


func _paint_ice() -> void:
	_bands(Color(0.56, 0.72, 0.9), Color(0.86, 0.93, 1.0), 6, 0.0, 180.0)
	_painter.draw_rect(Rect2(0.0, 180.0, SCREEN.x, 60.0), Color(0.86, 0.93, 1.0), true)
	# far mountains with snowy peaks, then nearer, darker ones
	_peaks(0.08, 900.0, 182.0, 6, 70.0, Color(0.66, 0.76, 0.9), Color(0.95, 0.98, 1.0), 71)
	_peaks(0.2, 1000.0, 214.0, 5, 56.0, Color(0.44, 0.56, 0.76), Color(0.88, 0.94, 1.0), 72)
	_painter.draw_rect(Rect2(0.0, 214.0, SCREEN.x, 26.0), Color(0.44, 0.56, 0.76), true)
	# snow
	for i in 60:
		var speed := 10.0 + _rand(i, 41) * 16.0
		var sy := fposmod(_rand(i, 42) * 260.0 + _clock * speed, 260.0) - 10.0
		var sx := fposmod(_rand(i, 43) * 500.0 - _cam.x * 0.4 + sin(_clock * 1.3 + i) * 5.0, 500.0)
		if sx > SCREEN.x:
			continue
		var s := 1.0 + float(i % 3 == 0)
		_painter.draw_rect(Rect2(sx, sy, s, s), Color(1, 1, 1, 0.9), true)


func _paint_water() -> void:
	_bands(Color(0.1, 0.32, 0.56), Color(0.02, 0.07, 0.18), 8)
	# light shafts from the surface, swaying
	for i in 5:
		var top_x := fposmod(_rand(i, 51) * 640.0 - _cam.x * 0.1, 640.0) - 80.0
		var sway := sin(_clock * 0.6 + i * 1.3) * 10.0
		var w := 14.0 + _rand(i, 52) * 18.0
		_painter.draw_colored_polygon(PackedVector2Array([
			Vector2(top_x, 0.0), Vector2(top_x + w, 0.0),
			Vector2(top_x + w + 60.0 + sway, 200.0), Vector2(top_x + 60.0 + sway, 200.0)]),
			Color(0.6, 0.85, 1.0, 0.07))
	# rocks on the far sea floor
	_ridge(0.15, 1100.0, 232.0, Color(0.03, 0.1, 0.2),
		func(x: float) -> float: return maxf(0.0, 12.0 + sin(x * 0.03) * 10.0 + absf(sin(x * 0.09)) * 12.0))
	# bubbles
	for i in 24:
		var speed := 16.0 + _rand(i, 61) * 20.0
		var by := SCREEN.y - fposmod(_rand(i, 62) * 270.0 + _clock * speed, 270.0)
		var bx := fposmod(_rand(i, 63) * 520.0 - _cam.x * 0.3 + sin(_clock * 2.0 + i) * 3.0, 520.0)
		if bx > SCREEN.x:
			continue
		var r := 1.0 + float(i % 3)
		_painter.draw_rect(Rect2(bx, by, r, r), Color(0.7, 0.9, 1.0, 0.45), false, 1.0)
