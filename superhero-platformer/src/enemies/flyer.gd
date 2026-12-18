class_name Flyer
extends Enemy
## Airborne enemy with three selectable patterns, covering most of the flying
## foes in MM5/MM6 and the bat/wasp types in MMX. Doesn't shoot -- it's the body
## that hurts.
##
## It flies with some sense: drifting ones turn back before a wall or the edge
## of their room, and a swooper only dives at a hero it can see, gives up the
## dive when it touches anything, and flies home the way it came.

enum Pattern {
	SINE,      ## drifts one direction, weaving up and down
	TRACK_Y,   ## holds its x-drift but matches the player's height
	SWOOP,     ## hovers, then dives at the player and returns
}

@export var pattern := Pattern.SINE
@export var speed := 45.0
@export var amplitude := 14.0
@export var frequency := 1.6
@export var swoop_range := 110.0
@export var swoop_speed := 150.0
@export var track_strength := 40.0
## Switches from the idle to the aggro animation when the player is this close.
@export var aggro_range := 110.0

## Longest a dive lasts, in seconds, whatever happens.
const SWOOP_TIME := 1.6
## How often the dive's path is noted, for the flight home.
const TRAIL_STEP := 0.08
## Stuck this long on the way home (something in the way) and it skips ahead.
const STUCK_TIME := 0.4

var _origin := Vector2.ZERO
var _phase := 0.0
var _swooping := false
var _returning := false
## Points along the dive, oldest first; the flight home follows them back.
var _trail: Array[Vector2] = []
var _swoop_clock := 0.0
var _trail_clock := 0.0
var _stuck := 0.0


func _on_spawn() -> void:
	use_gravity = false
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	_origin = global_position
	_phase = randf() * TAU


func _behaviour(delta: float) -> void:
	_phase += delta * frequency * TAU
	match pattern:
		Pattern.SINE:
			_turn_before_walls()
			# Weaves around the height it started at, so brushing a floor or a
			# ceiling can't leave it drifting off up or down over time.
			var weave := cos(_phase) * amplitude * frequency * TAU * 0.16
			velocity = Vector2(speed * facing, weave + (_origin.y - global_position.y) * 1.5)
		Pattern.TRACK_Y:
			_turn_before_walls()
			var dy := 0.0
			if player and is_instance_valid(player):
				dy = signf(player.global_position.y - 8.0 - global_position.y) * track_strength
			velocity = Vector2(speed * facing, dy)
		Pattern.SWOOP:
			_swoop(delta)

	_animate()


## Drifting patterns: turn back short of a wall or the room's edge.
func _turn_before_walls() -> void:
	if blocked_ahead(facing, 3.0):
		facing = -facing


func _on_room_edge(side: int) -> void:
	super(side)
	if _swooping:
		_head_home()


func _on_leave_screen() -> void:
	# Don't freeze mid-dive; pick it up from home next time.
	if _swooping or _returning:
		_swooping = false
		_returning = false
		_trail.clear()
		global_position = _origin
		velocity = Vector2.ZERO


func _animate() -> void:
	if _swooping:
		play_anim(&"attack")
	elif _returning or distance_to_player() < aggro_range:
		play_anim(&"aggro")
	else:
		play_anim(&"idle")


func _swoop(delta: float) -> void:
	if _swooping:
		_swoop_clock += delta
		_trail_clock += delta
		if _trail_clock >= TRAIL_STEP:
			_trail_clock = 0.0
			_trail.append(global_position)
		velocity = direction_to_player() * swoop_speed
		facing = 1 if velocity.x >= 0.0 else -1
		# Overshot far enough, ran into something, or went on too long: home.
		if global_position.distance_to(_origin) > swoop_range * 1.6 \
				or get_slide_collision_count() > 0 or _swoop_clock > SWOOP_TIME:
			_head_home()
		return

	if _returning:
		_fly_home(delta)
		return

	velocity = Vector2(0.0, sin(_phase) * amplitude)
	if distance_to_player() < swoop_range and can_see_player():
		_swooping = true
		_swoop_clock = 0.0
		_trail_clock = 0.0
		_trail.clear()
		face_player()


func _head_home() -> void:
	_swooping = false
	_returning = true
	_stuck = 0.0


## Back along the dive's own path -- it was clear on the way out, so it's clear
## on the way back -- then to its post.
func _fly_home(delta: float) -> void:
	var target: Vector2 = _trail.back() if not _trail.is_empty() else _origin
	var to := target - global_position
	if to.length() <= 2.0:
		if _trail.is_empty():
			_returning = false
			velocity = Vector2.ZERO
		else:
			_trail.pop_back()
		return
	# Not getting anywhere: skip a point, and with none left make this its post.
	if get_real_velocity().length() < 4.0 and velocity.length() > 8.0:
		_stuck += delta
		if _stuck > STUCK_TIME:
			_stuck = 0.0
			if _trail.is_empty():
				_origin = global_position
				_returning = false
				velocity = Vector2.ZERO
				return
			_trail.pop_back()
	else:
		_stuck = 0.0
	velocity = to.normalized() * minf(swoop_speed * 0.6, to.length() * 8.0)
	facing = 1 if velocity.x >= 0.0 else -1
