@tool
class_name Hazard
extends Area2D
## Spikes, fire jets and the like: stage hazards that hurt anything living --
## the hero, and the civilians too. That makes them the third way people die in
## docs/three-paths.md §2: "I left them in that room."
##
## With `damage` at 0 it kills the hero outright, Mega Man spikes -- except
## while they're still flashing from a hit, which is the classic way across.
## Left at -1 it uses its look's own default (see DEFAULT_DAMAGE): lava, ice
## spikes and urchins kill like spikes, thorns only hurt.
## Give it `on_time` and `off_time` and it cycles, flickering a warning before
## it switches on, so a fire jet can be timed and a civilian next to one is on a
## clock of its own. A FIRE hazard that cycles is the flame jet.
##
## Place it with its origin at the top-left; `size` is in pixels -- one tile
## (Grid.T) tall for a strip of cells. Pointed looks (spikes, ice spikes,
## thorns, urchins) hurt from a little below their tips, so a hero who only
## grazes a tip isn't punished: see POINT_INSET.

## Appended only: levels and the level editor's files store these by number.
enum Look { SPIKES, FIRE, ELECTRIC, LAVA, ICE_SPIKES, THORNS, URCHIN }

## Damage per touch for each look when `damage` is left at -1. 0 kills.
const DEFAULT_DAMAGE := {
	Look.SPIKES: 0, Look.FIRE: 0, Look.ELECTRIC: 0,
	Look.LAVA: 0, Look.ICE_SPIKES: 0, Look.THORNS: 4, Look.URCHIN: 0,
}

const PLAYER_LAYER := 2
const CIVILIAN_LAYER := 256    # physics layer 9
## How long the warning flicker runs before a cycling hazard switches on.
const WARN_TIME := 0.5
## How far below the top of its rect a pointed hazard starts to hurt, as a
## share of its height, and how far in from each end.
const POINT_INSET := 0.25
const SIDE_INSET := 1.0

@export var size := Vector2(2 * Grid.T, Grid.T):
	set(value):
		size = Vector2(maxf(value.x, 4.0), maxf(value.y, 4.0))
		_update_shape()
		queue_redraw()
@export var look := Look.SPIKES:
	set(value):
		look = value
		_update_shape()
		queue_redraw()
## Damage to the hero per touch. 0 = instant death, -1 = the look's default.
@export var damage := -1
## Civilians caught in it die. Off for a hazard that only threatens the hero.
@export var hurts_civilians := true

@export_group("Cycle")
## Seconds on, then seconds off. Both 0 = always on.
@export var on_time := 0.0
@export var off_time := 0.0
## Shifts where in its cycle it starts, so a row of jets can ripple.
@export_range(0.0, 1.0, 0.05) var phase := 0.0

var active := true
var _clock := 0.0
var _shape: CollisionShape2D
## Where a hit is said to come from, so a hurt hero is knocked away from the
## middle of the strip rather than always away from its left end.
var _centre: Node2D
## Lava with more lava right on top of it doesn't draw a surface.
var _lava_above := false


func _ready() -> void:
	add_to_group(&"hazards")
	collision_layer = 0
	collision_mask = PLAYER_LAYER | CIVILIAN_LAYER
	monitorable = false
	_update_shape()
	_clock = phase * cycle_length()
	active = _on_at(_clock)
	if not Engine.is_editor_hint() and look == Look.LAVA:
		_check_lava_above.call_deferred()


## What a touch does to the hero: 0 kills, anything else is damage.
func effective_damage() -> int:
	return damage if damage >= 0 else DEFAULT_DAMAGE.get(look, 0)


func cycle_length() -> float:
	return on_time + off_time


func _on_at(t: float) -> bool:
	if cycle_length() <= 0.0:
		return true
	return fposmod(t, cycle_length()) < on_time


## True in the moment just before a cycling hazard switches on.
func warning() -> bool:
	if cycle_length() <= 0.0 or active:
		return false
	var into := fposmod(_clock, cycle_length())
	return into >= cycle_length() - WARN_TIME


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_clock += delta
	var now := _on_at(_clock)
	if now != active:
		active = now
	queue_redraw()
	if not active:
		return
	var hurt := effective_damage()
	for body in get_overlapping_bodies():
		if body.is_in_group(&"player"):
			if hurt <= 0:
				body.call(&"kill")
			else:
				body.call(&"take_damage", hurt, _hit_source())
	if hurts_civilians:
		for area in get_overlapping_areas():
			if area.has_method(&"take_damage"):
				area.call(&"take_damage", 999, self)


func _hit_source() -> Node2D:
	if _centre == null:
		_centre = Node2D.new()
		_centre.name = "Centre"
		add_child(_centre)
	_centre.position = size * 0.5
	return _centre


func _update_shape() -> void:
	if not is_inside_tree():
		return
	if _shape == null:
		_shape = get_node_or_null(^"Shape") as CollisionShape2D
		if _shape == null:
			_shape = CollisionShape2D.new()
			_shape.name = "Shape"
			add_child(_shape)
	var hit := hurt_rect()
	var rect := RectangleShape2D.new()
	rect.size = hit.size
	_shape.shape = rect
	_shape.position = hit.get_center()


## The part of the rect that hurts, in local pixels: all of it, less the tips
## of a pointed look.
func hurt_rect() -> Rect2:
	if look in [Look.SPIKES, Look.ICE_SPIKES, Look.THORNS, Look.URCHIN]:
		var top := size.y * POINT_INSET
		var side := minf(SIDE_INSET, size.x * 0.25)
		return Rect2(Vector2(side, top), Vector2(size.x - side * 2.0, size.y - top))
	return Rect2(Vector2.ZERO, size)


func _check_lava_above() -> void:
	var probe := global_position + Vector2(size.x * 0.5, -2.0)
	for other in get_tree().get_nodes_in_group(&"hazards"):
		if other != self and other is Hazard and (other as Hazard).look == Look.LAVA:
			var o := other as Hazard
			if Rect2(o.global_position, o.size).has_point(probe):
				_lava_above = true
				return


func _draw() -> void:
	var lit := active or Engine.is_editor_hint()
	match look:
		Look.SPIKES:
			var count := maxi(int(size.x / 8.0), 1)
			var w := size.x / count
			var colour := Color(0.85, 0.88, 0.95) if lit else Color(0.35, 0.37, 0.45)
			var shade := Color(0.55, 0.58, 0.7) if lit else Color(0.25, 0.27, 0.34)
			for i in count:
				var x := i * w
				var tip := Vector2(x + w * 0.5, 0.0)
				draw_colored_polygon(PackedVector2Array([Vector2(x, size.y), tip, Vector2(x + w * 0.5, size.y)]), colour)
				draw_colored_polygon(PackedVector2Array([tip, Vector2(x + w, size.y), Vector2(x + w * 0.5, size.y)]), shade)
			draw_rect(Rect2(Vector2(0.0, size.y - 2.0), Vector2(size.x, 2.0)), shade.darkened(0.35), true)
		Look.FIRE, Look.ELECTRIC:
			var hot := Color(1.0, 0.55, 0.2) if look == Look.FIRE else Color(0.5, 0.85, 1.0)
			var core := Color(1.0, 0.9, 0.5) if look == Look.FIRE else Color(0.9, 0.95, 1.0)
			if lit:
				var flick := int(_clock * 20.0) % 2
				draw_rect(Rect2(Vector2.ZERO, size), Color(hot, 0.85), true)
				draw_rect(Rect2(Vector2(size.x * 0.25, flick * 2.0), Vector2(size.x * 0.5, size.y - flick * 2.0)), core, true)
			elif warning() and int(_clock * 16.0) % 2 == 0:
				draw_rect(Rect2(Vector2(0.0, size.y - 3.0), Vector2(size.x, 3.0)), Color(hot, 0.7), true)
			else:
				draw_rect(Rect2(Vector2(0.0, size.y - 2.0), Vector2(size.x, 2.0)), Color(0.3, 0.3, 0.38), true)
		Look.LAVA:
			_draw_lava(lit)
		Look.ICE_SPIKES:
			_draw_ice_spikes(lit)
		Look.THORNS:
			_draw_thorns(lit)
		Look.URCHIN:
			_draw_urchins(lit)


## A glowing pool: a bright, rolling surface, a darker body with slow streaks,
## and bubbles that swell and pop at the top.
func _draw_lava(lit: bool) -> void:
	var body := Color(0.78, 0.2, 0.04) if lit else Color(0.4, 0.12, 0.06)
	var deep := Color(0.55, 0.1, 0.04) if lit else Color(0.3, 0.08, 0.05)
	var top := Color(1.0, 0.62, 0.12) if lit else Color(0.5, 0.25, 0.1)
	var crest := Color(1.0, 0.92, 0.45) if lit else Color(0.6, 0.4, 0.2)
	draw_rect(Rect2(Vector2.ZERO, size), body, true)
	# slow darker streaks drifting through the body
	var rows := int(size.y / 4.0)
	for r in range(1, rows):
		var y := r * 4.0 + 1.0
		var drift := fposmod(_clock * (6.0 + r * 2.0) + r * 13.0, 16.0)
		var x := -16.0 + drift
		while x < size.x:
			draw_rect(Rect2(Vector2(maxf(x, 0.0), y), Vector2(minf(6.0, size.x - maxf(x, 0.0)), 1.0)), deep, true)
			x += 16.0
	if _lava_above:
		return
	# the surface: a 2px band whose crest rolls along
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 3.0)), top, true)
	var x2 := 0.0
	while x2 < size.x:
		var wave := sin((x2 * 0.7) + _clock * 4.0)
		if wave > 0.2:
			draw_rect(Rect2(Vector2(x2, 0.0), Vector2(minf(2.0, size.x - x2), 1.0)), crest, true)
		x2 += 2.0
	# heat shimmer just above it
	if lit:
		draw_rect(Rect2(Vector2(0.0, -2.0), Vector2(size.x, 2.0)), Color(1.0, 0.5, 0.1, 0.18), true)
		# bubbles: one per 12px, each on its own clock
		var count := maxi(int(size.x / 12.0), 1)
		for i in count:
			var period := 1.3 + fposmod(i * 0.37, 0.8)
			var t := fposmod(_clock + i * 0.53, period) / period
			var bx := fposmod(i * 12.0 + 5.0 + i * 3.0, size.x - 2.0) + 1.0
			if t < 0.75:
				var radius := 0.5 + t * 2.0
				draw_circle(Vector2(bx, 2.0), radius, crest)
			elif t < 0.85:
				# popped: two specks flying off
				draw_rect(Rect2(Vector2(bx - 2.0, -2.0), Vector2(1, 1)), crest, true)
				draw_rect(Rect2(Vector2(bx + 2.0, -3.0), Vector2(1, 1)), crest, true)


## Spikes carved from ice: a pale lit face, a shaded face and a bright edge.
func _draw_ice_spikes(lit: bool) -> void:
	var count := maxi(int(size.x / 8.0), 1)
	var w := size.x / count
	var face := Color(0.78, 0.94, 1.0) if lit else Color(0.36, 0.42, 0.52)
	var shade := Color(0.38, 0.68, 0.95) if lit else Color(0.24, 0.3, 0.42)
	var edge := Color(1, 1, 1) if lit else Color(0.5, 0.55, 0.62)
	for i in count:
		var x := i * w
		var tip := Vector2(x + w * 0.5, 0.0)
		draw_colored_polygon(PackedVector2Array([Vector2(x, size.y), tip, Vector2(x + w * 0.5, size.y)]), face)
		draw_colored_polygon(PackedVector2Array([tip, Vector2(x + w, size.y), Vector2(x + w * 0.5, size.y)]), shade)
		draw_line(Vector2(x + 1.0, size.y - 1.0), tip + Vector2(0.0, 1.0), edge, 1.0)
	draw_rect(Rect2(Vector2(0.0, size.y - 1.0), Vector2(size.x, 1.0)), shade.darkened(0.3), true)


## A tangle of bramble: two twisting brown vines with pale thorns along them,
## brown and cream so they never pass for grass.
func _draw_thorns(lit: bool) -> void:
	var vine := Color(0.5, 0.26, 0.16) if lit else Color(0.3, 0.24, 0.22)
	var dark := Color(0.3, 0.13, 0.1) if lit else Color(0.2, 0.16, 0.15)
	var thorn := Color(1.0, 0.94, 0.78) if lit else Color(0.45, 0.45, 0.4)
	var mid := size.y * 0.55
	var amp := minf(size.y * 0.3, 4.5)
	var a := PackedVector2Array()
	var b := PackedVector2Array()
	var x := 0.0
	while x <= size.x:
		a.append(Vector2(x, mid + sin(x * 0.55) * amp))
		b.append(Vector2(x, mid + sin(x * 0.55 + 2.4) * amp))
		x += 1.0
	draw_polyline(b, dark, 2.0)
	draw_polyline(a, vine, 2.0)
	var i := 0
	x = 2.0
	while x < size.x - 1.0:
		var on_a := i % 2 == 0
		var y := mid + sin(x * 0.55 + (0.0 if on_a else 2.4)) * amp
		var up := i % 4 < 2
		var tip := Vector2(x, y + (-4.0 if up else 4.0))
		draw_colored_polygon(PackedVector2Array([Vector2(x - 1.0, y), tip, Vector2(x + 1.0, y)]), thorn)
		x += 3.0
		i += 1


## A row of sea urchins on the bottom of the rect, spines twitching.
func _draw_urchins(lit: bool) -> void:
	var count := maxi(int(size.x / float(Grid.T)), 1)
	var w := size.x / count
	var body := Color(0.32, 0.12, 0.42) if lit else Color(0.22, 0.16, 0.28)
	var spine := Color(0.78, 0.55, 0.95) if lit else Color(0.4, 0.34, 0.46)
	var shine := Color(0.6, 0.35, 0.75) if lit else Color(0.3, 0.26, 0.34)
	var radius := minf(w * 0.3, size.y * 0.3)
	for i in count:
		var c := Vector2(i * w + w * 0.5, size.y - radius - 1.0)
		var twitch := 0.6 * sin(_clock * 6.0 + i * 1.7)
		for s in 8:
			var ang := TAU * s / 8.0 + 0.2
			var reach := radius + 3.0 + (twitch if s % 2 == 0 else -twitch)
			draw_line(c, c + Vector2.from_angle(ang) * reach, spine, 1.0)
		draw_circle(c, radius, body)
		draw_rect(Rect2(c + Vector2(-radius * 0.5, -radius * 0.6), Vector2(1, 1)), shine, true)
