extends Enemy
## Crouch-and-leap enemy, like the frog/spring types in MM5-6. Hops toward the
## player on a timer; the crouch frame telegraphs the jump. It looks before it
## leaps: a hop that would land in a pit or out of its room is cut short, or
## becomes a hop on the spot.

@export var hop_interval := 1.3
@export var hop_speed_x := 70.0
@export var hop_speed_y := -230.0
## Only hops when the player is within this range. 0 = always hop.
@export var trigger_range := 0.0
@export var telegraph_time := 0.25

var _timer := 0.0
var _charging := false

# CUSTOM FUNCTIONS
func _on_spawn() -> void:
	_timer = hop_interval * randf_range(0.4, 1.0)


func _behaviour(delta: float) -> void:
	if not is_on_floor():
		_animate_air()
		return

	velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
	_timer -= delta

	if _charging:
		if _timer <= 0.0:
			_leap()
		return

	if _timer <= 0.0 and _in_range():
		_charging = true
		_timer = telegraph_time
		# Squeeze the crouch animation into the telegraph so it lands on the leap.
		var length := anim_length(&"pre-jump")
		play_anim(&"pre-jump", length / telegraph_time if telegraph_time > 0.0 else 1.0)
	else:
		play_anim(&"idle")


func _in_range() -> bool:
	return trigger_range <= 0.0 or distance_to_player() <= trigger_range


func _leap() -> void:
	face_player()
	_charging = false
	_timer = hop_interval
	velocity = _safe_hop()


## The leap toward the hero if it lands somewhere safe, else a shorter one,
## else straight up: a hopper never jumps into a pit it can't hop back out of,
## or out of its room.
func _safe_hop() -> Vector2:
	for share in [1.0, 0.5, 0.25]:
		var launch := Vector2(hop_speed_x * facing * share, hop_speed_y)
		if _lands_safely(launch):
			return launch
	return Vector2(0.0, hop_speed_y)


## Follows the leap the way the physics will, a frame at a time, with our own
## collision shape. Safe when it comes down on a floor inside the room no
## lower than it could hop back up from.
func _lands_safely(launch: Vector2) -> bool:
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var max_drop := hop_speed_y * hop_speed_y / (2.0 * GRAVITY) - 4.0
	var t := global_transform.translated(Vector2(0.0, -1.0))
	var v := launch
	var hit := KinematicCollision2D.new()
	for i in 240:
		var step := v * dt
		if test_move(t, step, hit):
			t = t.translated(hit.get_travel())
			var n := hit.get_normal()
			if n.y < -0.7:
				var landed := t.origin
				var inside: bool = not has_room() or (landed.x + body_rect().position.x >= _room.position.x
					and landed.x + body_rect().end.x <= _room.end.x)
				return inside and landed.y - global_position.y <= max_drop
			if absf(n.x) > 0.7:
				v.x = 0.0           # into a wall: it'll slide down it
			if n.y > 0.7:
				v.y = maxf(v.y, 0.0)  # bumped its head
		else:
			t = t.translated(step)
		v.y = minf(v.y + GRAVITY * dt, MAX_FALL)
		if t.origin.y - global_position.y > max_drop + 64.0:
			return false            # still falling well below: a pit
	return false


func _animate_air() -> void:
	play_anim(&"jump" if velocity.y < 0.0 else &"fall")
