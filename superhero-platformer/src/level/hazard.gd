@tool
class_name Hazard
extends Area2D
## Spikes, fire jets and the like: stage hazards that hurt anything living --
## the hero, and the civilians too. That makes them the third way people die in
## docs/three-paths.md §2: "I left them in that room."
##
## With `damage` at 0 it kills the hero outright, Mega Man spikes -- except
## while they're still flashing from a hit, which is the classic way across.
## Give it `on_time` and `off_time` and it cycles, flickering a warning before
## it switches on, so a fire jet can be timed and a civilian next to one is on a
## clock of its own.
##
## Place it with its origin at the top-left; `size` is in pixels.

enum Look { SPIKES, FIRE, ELECTRIC }

const PLAYER_LAYER := 2
const CIVILIAN_LAYER := 256    # physics layer 9
## How long the warning flicker runs before a cycling hazard switches on.
const WARN_TIME := 0.5

@export var size := Vector2(32, 8):
	set(value):
		size = Vector2(maxf(value.x, 4.0), maxf(value.y, 4.0))
		_update_shape()
		queue_redraw()
@export var look := Look.SPIKES:
	set(value):
		look = value
		queue_redraw()
## Damage to the hero per touch. 0 = instant death.
@export var damage := 0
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


func _ready() -> void:
	add_to_group(&"hazards")
	collision_layer = 0
	collision_mask = PLAYER_LAYER | CIVILIAN_LAYER
	monitorable = false
	_update_shape()
	_clock = phase * cycle_length()
	active = _on_at(_clock)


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
	for body in get_overlapping_bodies():
		if body.is_in_group(&"player"):
			if damage <= 0:
				body.call(&"kill")
			else:
				body.call(&"take_damage", damage, self)
	if hurts_civilians:
		for area in get_overlapping_areas():
			if area.has_method(&"take_damage"):
				area.call(&"take_damage", 999, self)


func _update_shape() -> void:
	if not is_inside_tree():
		return
	if _shape == null:
		_shape = get_node_or_null(^"Shape") as CollisionShape2D
		if _shape == null:
			_shape = CollisionShape2D.new()
			_shape.name = "Shape"
			add_child(_shape)
	var rect := RectangleShape2D.new()
	rect.size = size
	_shape.shape = rect
	_shape.position = size * 0.5


func _draw() -> void:
	var lit := active or Engine.is_editor_hint()
	match look:
		Look.SPIKES:
			var count := maxi(int(size.x / 8.0), 1)
			var w := size.x / count
			var colour := Color(0.85, 0.88, 0.95) if lit else Color(0.35, 0.37, 0.45)
			for i in count:
				var x := i * w
				draw_colored_polygon(PackedVector2Array([
					Vector2(x, size.y), Vector2(x + w * 0.5, 0.0), Vector2(x + w, size.y)]), colour)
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
