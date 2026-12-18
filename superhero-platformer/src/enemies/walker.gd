extends Enemy
## Ground patroller. Walks until it meets a wall or a ledge, then turns around.
## The Mega Man staple -- cheap, predictable, good for teaching a jump.

@export var speed := 34.0
## Turn around at the edge of a platform instead of walking off.
@export var stop_at_ledges := true
## Pause in seconds when turning. 0 = turn instantly.
@export var turn_pause := 0.0
## Walk toward the player instead of patrolling blindly.
@export var chase := false
@export var chase_range := 120.0

var _pause := 0.0

# CUSTOM FUNCTIONS
func _behaviour(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		velocity.x = 0.0
		play_anim(&"patrol", 0.0)
		return

	var chasing := chase and distance_to_player() < chase_range
	if chasing:
		face_player()

	if is_on_floor() and _cant_go(facing):
		if chasing:
			# The hero is past a wall, a pit or the room's edge: wait at the
			# brink, facing them, rather than walking into it.
			velocity.x = 0.0
			play_anim(&"patrol", 0.0)
			return
		facing = -facing
		_pause = turn_pause

	velocity.x = speed * facing
	play_anim(&"patrol")


## A wall, the room's edge, or (unless told otherwise) a drop just ahead.
func _cant_go(dir: int) -> bool:
	return blocked_ahead(dir, 2.0) or (stop_at_ledges and at_ledge(8.0, 12.0, dir))
