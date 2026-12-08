@tool
class_name ShutterDoor
extends StaticBody2D
## A Mega Man boss shutter. Walk into it from the open side and it rolls up;
## once you're through, it drops shut behind you and won't open from that side.
## So it's a one-way door: into a boss room, or out of a mid-boss room.
##
## `locked` keeps it shut whichever side you're on -- a mid-boss room's way out
## stays locked until the BossArena unlocks it.
##
## Place it with its origin at the top-left, filling a gap in a wall; `size`
## is in pixels. The usual spot is the first two tile columns of the room it
## leads into.

signal opened
signal closed

const PLAYER_LAYER := 2
const WORLD_LAYER := 1
const SOUND := preload("res://assets/audio/sfx/door.wav")

enum State { CLOSED, OPENING, OPEN, CLOSING }

@export var size := Vector2(16, 48):
	set(value):
		size = value
		_update_shape()
		queue_redraw()
## Which side it opens from: 1 from the left (walking right), -1 from the right,
## 0 from either side.
@export_range(-1, 1) var opens_from := 1
@export var locked := false:
	set(value):
		locked = value
		queue_redraw()
@export var seconds := 0.35
@export var colour := Color(0.62, 0.66, 0.78)

var state := State.CLOSED
## How far open, 0 shut to 1 fully up.
var amount := 0.0

var _shape: CollisionShape2D
var _sound: AudioStreamPlayer2D


func _ready() -> void:
	collision_layer = WORLD_LAYER
	collision_mask = 0
	_update_shape()
	if Engine.is_editor_hint():
		return
	_sound = AudioStreamPlayer2D.new()
	_sound.stream = SOUND
	_sound.volume_db = -4.0
	add_child(_sound)


func _update_shape() -> void:
	if not is_inside_tree():
		return
	if _shape == null:
		_shape = get_node_or_null(^"Shape") as CollisionShape2D
	if _shape == null:
		_shape = CollisionShape2D.new()
		_shape.name = "Shape"
		add_child(_shape)
		if Engine.is_editor_hint() and owner:
			_shape.owner = owner
	var rect := _shape.shape as RectangleShape2D
	if rect == null:
		rect = RectangleShape2D.new()
		_shape.shape = rect
	rect.size = size
	_shape.position = size * 0.5


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var hero := get_tree().get_first_node_in_group(&"player") as Node2D
	match state:
		State.CLOSED:
			if hero and not locked and _pushing(hero):
				_set_state(State.OPENING)
		State.OPENING:
			amount = move_toward(amount, 1.0, delta / seconds)
			if amount >= 1.0:
				_shape.set_deferred(&"disabled", true)
				_set_state(State.OPEN)
				opened.emit()
		State.OPEN:
			# Shut once the hero is clear on the far side -- or has backed off.
			if hero == null or _clear_through(hero) or _backed_off(hero):
				_shape.set_deferred(&"disabled", false)
				_set_state(State.CLOSING)
		State.CLOSING:
			amount = move_toward(amount, 0.0, delta / seconds)
			if amount <= 0.0:
				_set_state(State.CLOSED)
				closed.emit()
	queue_redraw()


func _set_state(next: State) -> void:
	state = next
	if (next == State.OPENING or next == State.CLOSING) and _sound:
		_sound.play()


## Back to shut, at once. For a reset.
func shut() -> void:
	amount = 0.0
	state = State.CLOSED
	if _shape:
		_shape.set_deferred(&"disabled", false)
	queue_redraw()


func is_shut() -> bool:
	return state == State.CLOSED


## The hero's body, from the feet-centred origin the player uses.
func _hero_rect(hero: Node2D) -> Rect2:
	return Rect2(hero.global_position + Vector2(-6.0, -24.0), Vector2(12.0, 24.0))


func _door_rect() -> Rect2:
	return Rect2(global_position, size)


## Standing against the open side, level with the doorway.
func _pushing(hero: Node2D) -> bool:
	var body := _hero_rect(hero)
	var door := _door_rect()
	if body.end.y <= door.position.y + 4.0 or body.position.y >= door.end.y:
		return false
	var touching_left := absf(body.end.x - door.position.x) <= 2.0
	var touching_right := absf(body.position.x - door.end.x) <= 2.0
	match opens_from:
		1:
			return touching_left
		-1:
			return touching_right
	return touching_left or touching_right


func _clear_through(hero: Node2D) -> bool:
	var body := _hero_rect(hero)
	var door := _door_rect()
	match opens_from:
		1:
			return body.position.x > door.end.x + 1.0
		-1:
			return body.end.x < door.position.x - 1.0
	return body.position.x > door.end.x + 1.0 or body.end.x < door.position.x - 1.0


func _backed_off(hero: Node2D) -> bool:
	var body := _hero_rect(hero)
	var door := _door_rect()
	match opens_from:
		1:
			return body.end.x < door.position.x - 24.0
		-1:
			return body.position.x > door.end.x + 24.0
	return false


func _draw() -> void:
	# The shutter rolls up into the top of its frame: what's left showing is
	# drawn as slats, with a dark gap where it has opened.
	var shown := size.y * (1.0 - amount)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.05, 0.08, 0.6), true)
	if shown > 0.0:
		draw_rect(Rect2(0, 0, size.x, shown), colour.darkened(0.35), true)
		var y := shown - 4.0
		while y > 0.0:
			draw_rect(Rect2(1, y, size.x - 2, 3), colour, true)
			y -= 6.0
		var lamp := Color(1.0, 0.35, 0.3) if locked else Color(0.4, 1.0, 0.55)
		draw_rect(Rect2(size.x * 0.5 - 2, minf(shown - 6.0, size.y * 0.5), 4, 3), lamp, true)
	draw_rect(Rect2(Vector2.ZERO, size), colour.lightened(0.2), false, 1.0)
