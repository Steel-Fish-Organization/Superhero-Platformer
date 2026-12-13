@tool
class_name FireBar
extends Node2D
## A Super Mario fire bar: a chain of fireballs turning round a pivot. Touching
## any fireball hurts the hero (and kills civilians, like any hazard). It turns
## for ever; it starts again from `start_angle` when the hero respawns.
##
## Anchor: centre. `position` is the centre of the pivot's cell,
## (cx*16 + 8, cy*16 + 8). It isn't solid -- put a block behind it if you want one.
##
## Properties: `length` (fireballs, counting the one on the pivot), `speed`
## (degrees a second; negative turns the other way), `damage` (0 kills),
## `start_angle` (degrees, 0 = pointing right, 90 = down).

const PLAYER_LAYER := 2
const CIVILIAN_LAYER := 256
## Distance between fireballs.
const SPACING := 8.0
const RADIUS := 3.5

@export_range(1, 16) var length := 5:
	set(value):
		length = maxi(value, 1)
		_build_shapes()
		queue_redraw()
@export var speed := 90.0
@export var damage := 4
@export var start_angle := 0.0:
	set(value):
		start_angle = value
		angle = value
		queue_redraw()
@export var hurts_civilians := true

## Current angle in degrees.
var angle := 0.0
var _clock := 0.0
var _hitbox: Area2D
var _player: Node


func _ready() -> void:
	add_to_group(&"hazards")
	add_to_group(&"fire_bars")
	angle = start_angle
	if Engine.is_editor_hint():
		return
	_hitbox = Area2D.new()
	_hitbox.name = "Hitbox"
	_hitbox.collision_layer = 0
	_hitbox.collision_mask = PLAYER_LAYER | CIVILIAN_LAYER
	_hitbox.monitorable = false
	add_child(_hitbox)
	_build_shapes()


func _build_shapes() -> void:
	if _hitbox == null:
		return
	for child in _hitbox.get_children():
		child.queue_free()
	for i in length:
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = RADIUS
		shape.shape = circle
		shape.position = Vector2(i * SPACING, 0.0)
		_hitbox.add_child(shape)


## Back to its starting angle.
func reset() -> void:
	angle = start_angle


## The global position of fireball `i` (0 is on the pivot).
func fireball_position(i: int) -> Vector2:
	return global_position + Vector2.from_angle(deg_to_rad(angle)) * (i * SPACING)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player")
		if _player and _player.has_signal(&"respawned") and not _player.is_connected(&"respawned", reset):
			_player.connect(&"respawned", reset)
	_clock += delta
	angle = fposmod(angle + speed * delta, 360.0)
	_hitbox.rotation = deg_to_rad(angle)
	queue_redraw()
	for body in _hitbox.get_overlapping_bodies():
		if body.is_in_group(&"player"):
			if damage <= 0:
				body.call(&"kill")
			else:
				body.call(&"take_damage", damage, self)
	if hurts_civilians:
		for area in _hitbox.get_overlapping_areas():
			if area.has_method(&"take_damage"):
				area.call(&"take_damage", 999, self)


func _draw() -> void:
	# the pivot: a riveted iron block
	draw_rect(Rect2(-4, -4, 8, 8), Color(0.18, 0.16, 0.2), true)
	draw_rect(Rect2(-3, -3, 6, 6), Color(0.45, 0.4, 0.42), true)
	draw_rect(Rect2(-3, -3, 6, 1), Color(0.65, 0.6, 0.6), true)
	draw_rect(Rect2(-1, -1, 2, 2), Color(0.18, 0.16, 0.2), true)
	var dir := Vector2.from_angle(deg_to_rad(angle))
	var flick := int(_clock * 15.0) % 2
	for i in length:
		var c := dir * (i * SPACING)
		var outer := RADIUS + (0.5 if (i + flick) % 2 == 0 else 0.0)
		draw_circle(c, outer, Color(0.95, 0.35, 0.08))
		draw_circle(c, outer - 1.2, Color(1.0, 0.7, 0.2))
		draw_circle(c + Vector2(-0.5, -0.5), 1.0, Color(1.0, 0.95, 0.7))
