@tool
class_name Spring
extends Area2D
## A springboard. Land on it, or walk onto it, and it throws the hero `power`
## tiles straight up -- a bit higher (Player.spring_hold_bonus) with jump held.
## Top only: it never bounces anyone sideways. Works underwater too: the height
## is worked out from the hero's gravity at the time.
##
## Anchor: floor. `position` is the bottom-centre of its cell, (cx*16 + 8,
## (cy+1)*16), so it stands on the floor below. One cell wide, one tall; it
## isn't solid.

const PLAYER_LAYER := 2
const TILE := float(Grid.T)
const BOING := preload("res://assets/8Bit-Sounds/SFX - Player/Jump.mp3")
## Seconds the coil stays squashed after a throw.
const SQUASH_TIME := 0.18

## How high it throws the hero, in tiles, from where their feet are.
@export_range(0.5, 15.0, 0.5) var power := 6.0

var _squash := 0.0
var _sound: AudioStreamPlayer2D


func _ready() -> void:
	add_to_group(&"springs")
	collision_layer = 0
	collision_mask = PLAYER_LAYER
	monitorable = false
	if get_node_or_null(^"Shape") == null:
		var shape := CollisionShape2D.new()
		shape.name = "Shape"
		var rect := RectangleShape2D.new()
		# Narrower than the art, so a toe on the edge doesn't count.
		rect.size = Vector2(12.0, 13.0)
		shape.shape = rect
		shape.position = Vector2(0.0, -6.5)
		add_child(shape)
	if Engine.is_editor_hint():
		return
	_sound = AudioStreamPlayer2D.new()
	_sound.stream = BOING
	_sound.pitch_scale = 1.6
	add_child(_sound)


## Height of a throw in pixels.
func height() -> float:
	return power * TILE


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _squash > 0.0:
		_squash -= delta
		queue_redraw()
	for body in get_overlapping_bodies():
		if not body.has_method(&"bounce"):
			continue
		var hero := body as CharacterBody2D
		# Rising through it (just thrown) doesn't count.
		if hero == null or hero.velocity.y < 0.0:
			continue
		if hero.call(&"bounce", height()):
			_squash = SQUASH_TIME
			_sound.play()
			queue_redraw()


func _draw() -> void:
	var squashed := _squash > 0.0
	var top := -8.0 if squashed else -15.0
	var base := Color(0.22, 0.22, 0.3)
	var coil := Color(0.82, 0.84, 0.9)
	var coil_dark := Color(0.5, 0.52, 0.6)
	var plate := Color(0.92, 0.3, 0.26)
	var plate_lit := Color(1.0, 0.62, 0.5)
	# base
	draw_rect(Rect2(-7, -3, 14, 3), base, true)
	draw_rect(Rect2(-7, -3, 14, 1), coil_dark, true)
	# coil: a zigzag between the base and the plate
	var steps := 3
	var span := (-3.0) - (top + 3.0)
	var prev := Vector2(-5.0, -3.0)
	for i in range(1, steps * 2 + 1):
		var y := -3.0 - span * float(i) / float(steps * 2)
		var x := 5.0 if i % 2 == 1 else -5.0
		var next := Vector2(x, y)
		draw_line(prev, next, coil if i % 2 == 1 else coil_dark, 2.0)
		prev = next
	# plate
	draw_rect(Rect2(-7, top, 14, 3), plate, true)
	draw_rect(Rect2(-7, top, 14, 1), plate_lit, true)
