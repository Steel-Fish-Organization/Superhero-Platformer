@tool
class_name CurrentZone
extends Area2D
## A current: a stream of water or wind that carries the hero along while
## they're inside, in or out of water. It adds to their own movement rather
## than taking over: they can still walk, jump and shoot, and walking against
## even a strong current still gets them somewhere, slowly (see
## Player.current_walk_cap). An upward current too weak to lift the hero off
## the ground leaves them standing, but carries them once they jump.
##
## Anchor: rect. `position` is the top-left corner, `size` is in pixels.
## `push` is the current's velocity in px/s: (60, 0) carries the hero right at
## 60 px/s, (0, -200) is an updraft. Several zones side by side act as one.
##
## Drawn as faint streaks running the way it flows (arrows in the editor).

const PLAYER_LAYER := 2
const TINT := Color(0.7, 0.9, 1.0, 0.07)
const STREAK := Color(0.85, 0.95, 1.0, 0.4)
## One streak per cell of this size.
const CELL := 16.0

@export var size := Vector2(64, 32):
	set(value):
		size = Vector2(maxf(value.x, 8.0), maxf(value.y, 8.0))
		_update_shape()
		queue_redraw()
## Pixels per second the hero is carried, and which way.
@export var push := Vector2(60, 0):
	set(value):
		push = value
		queue_redraw()

var _clock := 0.0
var _shape: CollisionShape2D


func _ready() -> void:
	add_to_group(&"current_zones")
	collision_layer = 0
	collision_mask = PLAYER_LAYER
	monitorable = false
	z_index = 2
	_update_shape()
	if Engine.is_editor_hint():
		return
	body_entered.connect(func(body: Node) -> void:
		if body.has_method(&"add_environment_zone"):
			body.call(&"add_environment_zone", self))
	body_exited.connect(func(body: Node) -> void:
		if body.has_method(&"remove_environment_zone"):
			body.call(&"remove_environment_zone", self))


## True if the global point is in the current.
func contains_point(point: Vector2) -> bool:
	return Rect2(global_position, size).has_point(point)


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


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_clock += delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), TINT, true)
	if push == Vector2.ZERO:
		return
	var dir := push.normalized()
	var side := dir.orthogonal()
	var cols := maxi(int(size.x / CELL), 1)
	var rows := maxi(int(size.y / CELL), 1)
	var cell := Vector2(size.x / cols, size.y / rows)
	for cx in cols:
		for cy in rows:
			var centre := Vector2((cx + 0.5) * cell.x, (cy + 0.5) * cell.y)
			if Engine.is_editor_hint():
				# a chevron pointing downstream
				var tip := centre + dir * 3.0
				draw_line(tip, tip - dir * 3.0 + side * 3.0, STREAK, 1.0)
				draw_line(tip, tip - dir * 3.0 - side * 3.0, STREAK, 1.0)
				continue
			# a streak sliding downstream across its cell, offset so they don't
			# all move in step
			var reach := (absf(dir.x) * cell.x + absf(dir.y) * cell.y) * 0.5
			var offset := fposmod(_clock * push.length() + (cx * 7 + cy * 13) % 16, reach * 2.0) - reach
			var head := centre + dir * offset + side * float((cx + cy) % 3 - 1) * 3.0
			draw_line(head - dir * 4.0, head, STREAK, 1.0)
