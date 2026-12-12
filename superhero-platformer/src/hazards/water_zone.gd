@tool
class_name WaterZone
extends Area2D
## Water. Inside it the hero swims, Mega Man style: lower gravity, a slower fall
## and a much higher jump; walking speed and shots are unchanged (the numbers
## are the water_* exports on the Player). Enemies and civilians ignore it.
##
## Anchor: rect. `position` is the top-left corner, `size` is in pixels -- so a
## water area over cells x0..x1, y0..y1 is at (x0*8, y0*8) with size
## ((x1-x0+1)*8, (y1-y0+1)*8). Zones can sit side by side or stacked: only a
## top edge with no water right above it draws a surface and splashes.
##
## Drawn as translucent water over everything inside, with a rippling surface
## line, a splash when the hero goes in or out through the top, and a trail of
## bubbles while they're under.

const PLAYER_LAYER := 2
const FILL := Color(0.22, 0.5, 0.95, 0.32)
const SURFACE := Color(0.72, 0.9, 1.0, 0.85)
const SURFACE_DARK := Color(0.35, 0.65, 1.0, 0.55)

@export var size := Vector2(64, 32):
	set(value):
		size = Vector2(maxf(value.x, 8.0), maxf(value.y, 8.0))
		_update_shape()
		queue_redraw()

var _clock := 0.0
## False when more water sits right on top of this zone.
var _has_surface := true
var _shape: CollisionShape2D
var _hero: Node2D
var _bubbles: Array[Vector2] = []
var _bubble_clock := 0.0
var _had_bubbles := false


func _ready() -> void:
	add_to_group(&"water_zones")
	collision_layer = 0
	collision_mask = PLAYER_LAYER
	monitorable = false
	# In front of the hero, the tiles and everything else, so what's inside reads
	# as underwater. It's translucent, and the HUD is on its own layer above.
	z_index = 2
	_update_shape()
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_check_surface.call_deferred()


## True if the global point is in the water.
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


func _check_surface() -> void:
	var probe := global_position + Vector2(size.x * 0.5, -2.0)
	for other in get_tree().get_nodes_in_group(&"water_zones"):
		if other != self and other.call(&"contains_point", probe):
			_has_surface = false
			queue_redraw()
			return


func _on_body_entered(body: Node) -> void:
	if not body.has_method(&"add_environment_zone"):
		return
	body.call(&"add_environment_zone", self)
	_hero = body as Node2D
	# In through the top: a splash.
	if _has_surface and _hero and _hero.global_position.y - global_position.y < 10.0:
		_splash(_hero.global_position.x)


func _on_body_exited(body: Node) -> void:
	if not body.has_method(&"remove_environment_zone"):
		return
	body.call(&"remove_environment_zone", self)
	var hero := body as Node2D
	# Out through the top: a splash.
	if _has_surface and hero and hero.global_position.y <= global_position.y + 1.0 \
			and hero.global_position.x >= global_position.x and hero.global_position.x <= global_position.x + size.x:
		_splash(hero.global_position.x)
	if hero == _hero:
		_hero = null


func _splash(x: float) -> void:
	var host := get_parent()
	if host == null:
		return
	DebrisBurst.spawn(host, Vector2(x, global_position.y), [SURFACE, Color(1, 1, 1, 0.9), SURFACE_DARK], 10, 90.0, true)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_clock += delta
	# Bubbles from the hero's mouth while they're under.
	_bubble_clock -= delta
	if _hero and is_instance_valid(_hero) and _bubble_clock <= 0.0:
		var head := _hero.global_position + Vector2(0.0, -20.0)
		if contains_point(head):
			_bubbles.append(head - global_position)
		_bubble_clock = 0.7
	for i in range(_bubbles.size() - 1, -1, -1):
		_bubbles[i].y -= 30.0 * delta
		_bubbles[i].x += sin(_clock * 6.0 + i) * 0.3
		if _bubbles[i].y < 2.0:
			_bubbles.remove_at(i)
	# The fill never changes; only a surface or bubbles need redrawing.
	if _has_surface or not _bubbles.is_empty() or _had_bubbles:
		queue_redraw()
	_had_bubbles = not _bubbles.is_empty()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), FILL, true)
	for b in _bubbles:
		draw_rect(Rect2(b.round() - Vector2(1, 1), Vector2(2, 2)), Color(0.85, 0.95, 1.0, 0.8), false, 1.0)
	if not _has_surface:
		return
	# The surface: a bright line with ripples running along it.
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 1.0)), SURFACE, true)
	draw_rect(Rect2(Vector2(0.0, 1.0), Vector2(size.x, 1.0)), SURFACE_DARK, true)
	var x := fposmod(_clock * 12.0, 16.0) - 16.0
	while x < size.x:
		var x0 := maxf(x, 0.0)
		var x1 := minf(x + 5.0, size.x)
		if x1 > x0:
			draw_rect(Rect2(Vector2(x0, -1.0), Vector2(x1 - x0, 1.0)), SURFACE, true)
		x += 16.0
