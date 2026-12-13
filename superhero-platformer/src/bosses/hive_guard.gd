extends Boss
## HIVE GUARD, the Foundry's boss: an outsized wasp bot, a room-sized guard in
## the Mega Man 2 mould. It patrols the top
## of the room and alternates two attacks:
##
##   STING  stops, flares (the tell), and fires a fan of stingers at you
##   DIVE   pulls back (the tell), then dives at where you were standing and
##          climbs back up -- step out of the way, then shoot it on the way up

enum Action { PATROL, STING_TELL, DIVE_TELL, DIVE, CLIMB }

@export_group("Patrol")
@export var patrol_width := 120.0
@export var patrol_speed := 55.0
@export var patrol_time := 1.3
@export var enraged_patrol_time := 0.8

@export_group("Sting")
@export var projectile: PackedScene = preload("res://src/projectiles/enemy_shot.tscn")
@export var stings := 3
@export var sting_arc := 36.0
@export var sting_speed := 135.0
@export var tell_time := 0.45

@export_group("Dive")
@export var dive_speed := 200.0
@export var climb_speed := 90.0
## Longest the climb home can take before it gives up and patrols from where
## it is (patrolling then steers it back into its band anyway).
@export var climb_time := 4.0

var action := Action.PATROL
var _timer := 0.0
var _dir := 1.0
var _dive_to := Vector2.ZERO
var _attacks := 0
var _anim := 0.0


func _on_spawn() -> void:
	super()
	use_gravity = false


func _on_fight_started() -> void:
	_enter(Action.PATROL, timed(patrol_time))


func _on_reset() -> void:
	_enter(Action.PATROL, 0.0)
	_attacks = 0
	stings = 3


func _on_enraged() -> void:
	stings = 5
	sting_arc = 60.0


func _pose_entering() -> void:
	_frame(0)


func _fight(delta: float) -> void:
	_timer -= delta
	_anim += delta
	match action:
		Action.PATROL:
			# Side to side across the top of the room, bobbing. Outside the band
			# (a dive can leave it there) it heads back in -- flipping at the
			# edge from outside would just jitter it in place against a wall.
			var off := position.x - home.x
			if absf(off) > patrol_width:
				_dir = -signf(off)
			elif absf(off + _dir * patrol_speed * delta) > patrol_width:
				_dir = -_dir
			velocity = Vector2(_dir * patrol_speed, (home.y + sin(_anim * 3.0) * 6.0 - position.y) * 4.0)
			facing = 1 if _dir > 0.0 else -1
			_frame(0)
			if _timer <= 0.0:
				# Every third attack is a dive.
				_attacks += 1
				face_player()
				if _attacks % 3 == 0:
					_enter(Action.DIVE_TELL, timed(tell_time))
				else:
					_enter(Action.STING_TELL, timed(tell_time))
		Action.STING_TELL:
			velocity = Vector2.ZERO
			face_player()
			_frame(1)
			if _timer <= 0.0:
				_sting()
				_enter(Action.PATROL, timed(enraged_patrol_time if enraged else patrol_time))
		Action.DIVE_TELL:
			# Rears back before it commits.
			velocity = Vector2(0.0, -30.0)
			face_player()
			_frame(2)
			if _timer <= 0.0:
				var target := player.global_position + Vector2(0.0, -10.0) if player else position + Vector2(0, 100)
				_dive_to = target
				_enter(Action.DIVE, 1.4)
		Action.DIVE:
			_frame(2)
			var to := _dive_to - position
			velocity = to.normalized() * dive_speed * (1.25 if enraged else 1.0)
			if to.length() < 6.0 or is_on_floor() or is_on_wall() or _timer <= 0.0:
				shake(1.5 if is_on_floor() else 0.0)
				_enter(Action.CLIMB, climb_time)
		Action.CLIMB:
			# All the way back to its post, not just back up to its height: a
			# dive at a hero jumping high can end above home.y, off to one side.
			_frame(0)
			velocity = (home - position).normalized() * climb_speed
			if position.distance_to(home) < 4.0 or _timer <= 0.0:
				_enter(Action.PATROL, timed(patrol_time))


func _sting() -> void:
	var from := Vector2(0.0, 10.0)
	var aim := direction_to_player(global_position + from)
	var arc := deg_to_rad(sting_arc)
	for i in stings:
		var t := 0.0 if stings == 1 else float(i) / float(stings - 1) - 0.5
		shoot(projectile, aim.rotated(t * arc), from, sting_speed)


func _enter(next: Action, time: float) -> void:
	action = next
	_timer = time


## Rows of the sheet: 0 idle, 1 angry, 2 attacking, 3 hurt.
func _frame(row: int) -> void:
	if sprite == null:
		return
	if _flash > 0.0:
		row = 3
	sprite.frame = row * 7 + int(_anim * 10.0) % 3
