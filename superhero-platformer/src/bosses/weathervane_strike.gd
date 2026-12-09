extends Node2D
## WEATHERVANE's lightning strike. It's placed on the ground under the hero:
## a marker flashes there for `tell` seconds (the warning), then lightning
## comes down the whole column, from the top of the room to the marker, for
## `strike_time`. Step out of the column before it lands.
##
## The boss adds it beside itself in the arena and frees it on a reset; on its
## own it frees itself once the strike has played out.

const ZAP_SOUND := preload("res://assets/audio/sfx/boss_slam.wav")
## The hero's standing box, feet at the origin (player.gd STAND_SIZE).
const HERO_BOX := Rect2(-6.0, -24.0, 12.0, 24.0)

@export var tell := 0.8
@export var strike_time := 0.25
## Width of the column, in pixels.
@export var width := 20.0
@export var damage := 4
@export var colour := Color(1.0, 0.95, 0.45)

## World y of the column's top: the arena sets this to the top of the room.
var top := 0.0
var striking := false
## Seconds since it was placed.
var age := 0.0

var _hit := false
var _sound: AudioStreamPlayer2D


func _ready() -> void:
	add_to_group(&"weathervane_strikes")
	z_index = 5
	_sound = AudioStreamPlayer2D.new()
	_sound.stream = ZAP_SOUND
	_sound.volume_db = -3.0
	add_child(_sound)


func _physics_process(delta: float) -> void:
	age += delta
	if not striking and age >= tell:
		striking = true
		_sound.play()
		var cam := get_viewport().get_camera_2d()
		if cam and cam.has_method(&"shake"):
			cam.call(&"shake", 2.0)
	if striking:
		_hurt_hero()
		if age >= tell + strike_time:
			queue_free()
	queue_redraw()


## The column, in world space.
func column() -> Rect2:
	return Rect2(global_position.x - width * 0.5, top, width, global_position.y - top)


func _hurt_hero() -> void:
	if _hit:
		return
	var hero := get_tree().get_first_node_in_group(&"player") as Node2D
	if hero == null:
		return
	var box := HERO_BOX
	box.position += hero.global_position
	if column().intersects(box) and hero.has_method(&"take_damage"):
		_hit = hero.call(&"take_damage", damage, self)


func _draw() -> void:
	var height := global_position.y - top
	if not striking:
		# The warning: a faint guide up the column, and a marker on the ground
		# that flashes faster as the strike gets close.
		var left := clampf(1.0 - age / maxf(tell, 0.01), 0.0, 1.0)
		var on := int(age * lerpf(18.0, 6.0, left)) % 2 == 0
		draw_rect(Rect2(-width * 0.5, -height, width, height), Color(colour, 0.08), true)
		var c := colour if on else Color(1.0, 0.45, 0.2)
		draw_rect(Rect2(-width * 0.5, -3.0, width, 3.0), c, true)
		# Chevrons pointing down at the marker.
		for i in 2:
			var y := -10.0 - i * 7.0
			draw_polyline(PackedVector2Array([Vector2(-5, y - 4), Vector2(0, y), Vector2(5, y - 4)]), c, 1.5)
		return
	# The strike: a white-hot jagged bolt in a glow.
	draw_rect(Rect2(-width * 0.5, -height, width, height), Color(colour, 0.35), true)
	var points := PackedVector2Array()
	var steps := maxi(int(height / 12.0), 2)
	var seed_from := int(age * 30.0)
	for i in steps + 1:
		var y := -height + height * float(i) / float(steps)
		var jitter := 0.0 if i == 0 or i == steps else float((seed_from + i * 7) % 9 - 4) * 1.6
		points.append(Vector2(jitter, y))
	draw_polyline(points, colour, 3.0)
	draw_polyline(points, Color.WHITE, 1.0)
	draw_circle(Vector2.ZERO, width * 0.6, Color(colour, 0.6))
