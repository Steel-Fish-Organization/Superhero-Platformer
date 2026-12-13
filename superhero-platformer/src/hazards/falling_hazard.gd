@tool
class_name FallingHazard
extends Node2D
## An icicle (or a chunk of loose rubble) hanging from the ceiling. When the
## hero passes underneath it shakes, then drops; it shatters on the ground or
## on whoever it hits, and grows back after `respawn_time`. Hurts civilians it
## lands on, like any hazard. Everything is back in place when the hero
## respawns after a death.
##
## Anchor: ceiling. `position` is the top-centre of its cell, (cx*16 + 8, cy*16),
## so it hangs from the ceiling tile above.
##
## Properties: `look` (ICICLE or RUBBLE), `damage` (0 kills), `respawn_time`
## (seconds; 0 = never grows back).

enum Look { ICICLE, RUBBLE }
enum State { HANGING, SHAKING, FALLING, GONE, GROWING }

const PLAYER_LAYER := 2
const CIVILIAN_LAYER := 256
const WORLD_LAYER := 1
const GRAVITY := 900.0
const MAX_FALL := 420.0
const LENGTH := 14.0
const GROW_TIME := 0.6
## Gives up on a fall this long (nothing underneath).
const MAX_DROP := 800.0

@export var look := Look.ICICLE:
	set(value):
		look = value
		queue_redraw()
## Damage to the hero. 0 = instant death.
@export var damage := 4
## Seconds after shattering before it grows back. 0 = it's gone for good (until
## the hero respawns).
@export var respawn_time := 3.0

@export_group("Trigger")
## The hero sets it off within this many pixels either side.
@export var trigger_width := 12.0
## ...and no further below it than this.
@export var trigger_depth := 240.0
## Seconds it shakes before it falls.
@export var shake_time := 0.35

var state := State.HANGING
## How far it has fallen.
var drop := 0.0
var _speed := 0.0
var _timer := 0.0
var _hitbox: Area2D
var _player: Node2D


func _ready() -> void:
	add_to_group(&"hazards")
	add_to_group(&"falling_hazards")
	if Engine.is_editor_hint():
		return
	_hitbox = Area2D.new()
	_hitbox.name = "Hitbox"
	_hitbox.collision_layer = 0
	_hitbox.collision_mask = PLAYER_LAYER | CIVILIAN_LAYER
	_hitbox.monitorable = false
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(8.0, LENGTH)
	shape.shape = rect
	shape.position = Vector2(0.0, LENGTH * 0.5)
	_hitbox.add_child(shape)
	add_child(_hitbox)
	reset()


## Back on the ceiling, still.
func reset() -> void:
	state = State.HANGING
	drop = 0.0
	_speed = 0.0
	_timer = 0.0
	visible = true
	if _hitbox:
		_hitbox.position = Vector2.ZERO
	queue_redraw()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _player == null or not is_instance_valid(_player):
		_find_player()
	match state:
		State.HANGING:
			if _hero_below():
				state = State.SHAKING
				_timer = shake_time
		State.SHAKING:
			_timer -= delta
			if _timer <= 0.0:
				state = State.FALLING
				_speed = 0.0
		State.FALLING:
			_fall(delta)
		State.GONE:
			if respawn_time > 0.0:
				_timer -= delta
				if _timer <= 0.0:
					state = State.GROWING
					_timer = GROW_TIME
					drop = 0.0
					_hitbox.position = Vector2.ZERO
					visible = true
		State.GROWING:
			_timer -= delta
			if _timer <= 0.0:
				reset()
	queue_redraw()


func _find_player() -> void:
	_player = get_tree().get_first_node_in_group(&"player") as Node2D
	if _player and _player.has_signal(&"respawned") and not _player.is_connected(&"respawned", reset):
		_player.connect(&"respawned", reset)


func _hero_below() -> bool:
	if _player == null or not is_instance_valid(_player) or _player.get(&"dying"):
		return false
	var feet := _player.global_position
	if absf(feet.x - global_position.x) > trigger_width:
		return false
	var below := feet.y - global_position.y
	if below <= 0.0 or below > trigger_depth:
		return false
	# Not through a floor.
	var query := PhysicsRayQueryParameters2D.create(global_position + Vector2(0.0, LENGTH + 1.0),
		Vector2(global_position.x, maxf(feet.y - 20.0, global_position.y + LENGTH + 2.0)))
	query.collision_mask = WORLD_LAYER
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _fall(delta: float) -> void:
	_speed = minf(_speed + GRAVITY * delta, MAX_FALL)
	var step := _speed * delta
	var tip := global_position + Vector2(0.0, drop + LENGTH)
	var query := PhysicsRayQueryParameters2D.create(tip, tip + Vector2(0.0, step + 1.0))
	query.collision_mask = WORLD_LAYER
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		drop = hit["position"].y - global_position.y - LENGTH
		_shatter()
		return
	drop += step
	_hitbox.position = Vector2(0.0, drop)
	if drop > MAX_DROP:
		_shatter()
		return
	for body in _hitbox.get_overlapping_bodies():
		if body.is_in_group(&"player"):
			var hurt := false
			if damage <= 0:
				hurt = body.call(&"kill")
			else:
				hurt = body.call(&"take_damage", damage, self)
			if hurt:
				_shatter()
				return
	for area in _hitbox.get_overlapping_areas():
		if area.has_method(&"take_damage") and area.call(&"take_damage", 999, self):
			_shatter()
			return


func _shatter() -> void:
	state = State.GONE
	_timer = respawn_time
	var host := get_parent()
	if host:
		var tints: Array[Color] = [Color(0.85, 0.96, 1.0), Color(0.5, 0.78, 1.0), Color.WHITE]
		if look == Look.RUBBLE:
			tints = [Color(0.62, 0.58, 0.55), Color(0.42, 0.38, 0.36), Color(0.8, 0.76, 0.7)]
		DebrisBurst.spawn(host, global_position + Vector2(0.0, drop + LENGTH - 1.0), tints, 8, 80.0)
	visible = false
	_hitbox.position = Vector2.ZERO


func _draw() -> void:
	if state == State.GONE and not Engine.is_editor_hint():
		return
	var grow := 1.0
	if state == State.GROWING:
		grow = 1.0 - clampf(_timer / GROW_TIME, 0.0, 1.0)
	var offset := Vector2(0.0, drop)
	if state == State.SHAKING:
		offset.x = 1.0 if int(_timer * 30.0) % 2 == 0 else -1.0
	match look:
		Look.ICICLE:
			var length := LENGTH * grow
			var half := 5.0 * maxf(grow, 0.35)
			draw_colored_polygon(PackedVector2Array([
				offset + Vector2(-half, 0.0), offset + Vector2(half, 0.0), offset + Vector2(0.0, length)]),
				Color(0.62, 0.86, 1.0))
			draw_colored_polygon(PackedVector2Array([
				offset + Vector2(0.0, 0.0), offset + Vector2(half, 0.0), offset + Vector2(0.0, length)]),
				Color(0.36, 0.62, 0.92))
			draw_line(offset + Vector2(-half + 1.0, 0.5), offset + Vector2(-0.5, length - 2.0), Color.WHITE, 1.0)
		Look.RUBBLE:
			var s := grow * 2.0
			var rock := Color(0.55, 0.5, 0.47)
			var lit := Color(0.75, 0.7, 0.64)
			var dark := Color(0.32, 0.29, 0.28)
			draw_rect(Rect2(offset + Vector2(-3.5, 0.0) * s, Vector2(7.0, 4.0) * s), rock, true)
			draw_rect(Rect2(offset + Vector2(-2.5, 4.0) * s, Vector2(5.0, 3.0) * s), rock, true)
			draw_rect(Rect2(offset + Vector2(-3.5, 0.0) * s, Vector2(7.0, 1.0) * s), lit, true)
			draw_rect(Rect2(offset + Vector2(-2.5, 6.0) * s, Vector2(5.0, 1.0) * s), dark, true)
			draw_rect(Rect2(offset + Vector2(1.0, 2.0) * s, Vector2(1.0, 3.0) * s), dark, true)
