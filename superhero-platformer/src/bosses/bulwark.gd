extends Boss
## BULWARK, the Power Plant's boss. A heavy robot with three attacks in the
## MM5 mould, each with a tell you can read and a recovery you can punish:
##
##   LEAP    jumps at you -- slide or run under it
##   SPREAD  a fan of three shots (five once enraged) -- jump between them
##   SLAM    rises, drops on where you're standing, and sends a shockwave
##           along the floor both ways -- jump it
##
## Ported from the reference/full-framework branch onto this branch's Enemy.

enum Action { WAIT, TELL, LEAP, SPREAD, SLAM, RECOVER }

const JUMP_SOUND := preload("res://assets/audio/sfx/boss_jump.wav")
const SLAM_SOUND := preload("res://assets/audio/sfx/boss_slam.wav")

@export_group("Pattern")
@export var wait_time := 0.6
@export var enraged_wait := 0.3
@export var tell_time := 0.35

@export_group("Leap")
@export var leap_speed_x := 105.0
@export var leap_speed_y := 300.0

@export_group("Spread")
@export var projectile: PackedScene = preload("res://src/projectiles/enemy_shot.tscn")
@export var spread_shots := 3
@export var spread_arc := 40.0
@export var shot_speed := 150.0
@export var muzzle := Vector2(18, -24)

@export_group("Slam")
@export var slam_rise := 330.0
@export var shockwave_speed := 170.0

var action := Action.WAIT
## The attack the tell leads into.
var next_attack := Action.LEAP
var _last := Action.WAIT
var _timer := 0.0
var _falling := false


func _on_fight_started() -> void:
	_enter(Action.WAIT, timed(wait_time))


func _on_reset() -> void:
	_enter(Action.WAIT, 0.0)
	spread_shots = 3


func _on_enraged() -> void:
	spread_shots = 5
	spread_arc = 64.0


func _pose_entering() -> void:
	_frame(4)


func _fight(delta: float) -> void:
	_timer -= delta
	match action:
		Action.WAIT:
			velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
			face_player()
			_frame(int(Time.get_ticks_msec() / 300.0) % 2)
			if _timer <= 0.0 and is_on_floor():
				_choose()
		Action.TELL:
			velocity.x = 0.0
			_frame(2)
			if _timer <= 0.0:
				_attack()
		Action.LEAP:
			_frame(4)
			if is_on_floor() and velocity.y >= 0.0 and _timer <= 0.0:
				velocity.x = 0.0
				shake(2.0)
				_enter(Action.RECOVER, 0.35)
		Action.SLAM:
			_frame(4)
			if not _falling and velocity.y >= 0.0:
				_falling = true
				# Hang for a beat over where the hero is, then drop.
				if player and is_instance_valid(player):
					velocity.x = clampf((player.global_position.x - global_position.x) * 3.0, -160.0, 160.0)
			if _falling and is_on_floor():
				velocity.x = 0.0
				shake(4.0)
				play_sound(SLAM_SOUND)
				for dir in [-1.0, 1.0]:
					shoot(projectile, Vector2(dir, 0.0), Vector2(dir * 16.0, -5.0), shockwave_speed)
				_enter(Action.RECOVER, 0.6)
		Action.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
			_frame(0)
			if _timer <= 0.0:
				_enter(Action.WAIT, timed(enraged_wait if enraged else wait_time))


## Picks the next attack, rerolling once if it's the same as last time --
## readable without being fully predictable.
func _choose() -> void:
	var pick := _roll()
	if pick == _last:
		pick = _roll()
	_last = pick
	next_attack = pick
	face_player()
	_enter(Action.TELL, timed(tell_time))


func _roll() -> Action:
	var r := randf()
	if r < 0.4:
		return Action.LEAP
	if r < 0.75:
		return Action.SPREAD
	return Action.SLAM


func _attack() -> void:
	match next_attack:
		Action.LEAP:
			face_player()
			velocity = Vector2(leap_speed_x * facing, -leap_speed_y)
			play_sound(JUMP_SOUND)
			_enter(Action.LEAP, 0.1)
		Action.SLAM:
			velocity = Vector2(0.0, -slam_rise)
			_falling = false
			play_sound(JUMP_SOUND)
			_enter(Action.SLAM, 0.0)
		_:
			_spread()
			_enter(Action.RECOVER, 0.45)


func _spread() -> void:
	_frame(3)
	var arc := deg_to_rad(spread_arc)
	var from := Vector2(muzzle.x * facing, muzzle.y)
	var aim := direction_to_player(global_position + from)
	# Never fire into the floor or straight up: keep the fan roughly level.
	aim = Vector2(facing, clampf(aim.y, -0.5, 0.35)).normalized()
	for i in spread_shots:
		var t := 0.0 if spread_shots == 1 else float(i) / float(spread_shots - 1) - 0.5
		shoot(projectile, aim.rotated(t * arc), from, shot_speed)


func _enter(next: Action, time: float) -> void:
	action = next
	_timer = time
	_falling = false


func _frame(index: int) -> void:
	if sprite:
		sprite.frame = 5 if _flash > 0.0 and int(_flash * 40.0) % 2 == 0 else index
