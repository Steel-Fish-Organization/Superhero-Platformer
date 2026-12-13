extends Boss
## RAILRUNNER, Midnight Transit's boss: a maintenance engine that has slipped
## its brakes and runs the length of the engine shed, wall to wall. Charge Man
## in Mega Man 5 is the model -- a boss that is mostly one big readable dash.
## Two attacks, each with a tell:
##
##   CHARGE  the headlamp flashes and it revs on the spot (the tell), then it
##           runs the whole width of the room. Jump it, or hang from a hook till
##           it's gone by. It slams into the far wall and sits there stunned:
##           that's the window to punish it. While it revs and runs, its plough
##           turns shots from the front: get behind it, or wait for the stun.
##   SPARKS  it grinds its wheels, sparks spraying at its feet (the tell), and
##           flings sparks that skitter along the floor at you -- plus one lobbed
##           at where you are, so a hook isn't somewhere to hide all fight.
##
## Enraged (below 40%) the tells are shorter, there's a third skittering spark,
## and a charge doesn't stop at the wall: it rocks back and comes straight
## across again before it's stunned.
##
## It only ever moves along the floor, between its arena's walls -- the bounds
## are taken from the BossArena, so it stops at them even if a wall were open.

enum Action { IDLE, REV, CHARGE, REVERSE, STUNNED, GRIND, RECOVER }

const REV_SOUND := preload("res://assets/audio/sfx/boss_jump.wav")
const CRASH_SOUND := preload("res://assets/audio/sfx/boss_slam.wav")
const GRIND_SOUND := preload("res://assets/audio/sfx/door.wav")
## Half the body's width, from the collision shape. Keeps it off the walls.
const HALF_WIDTH := 17.0
## The arena's side walls are a tile (16 px) thick.
const WALL := 16.0
## Where the headlamp sits, for the art facing right.
const LAMP := Vector2(11.0, -21.0)

@export_group("Pattern")
@export var idle_time := 0.9
@export var enraged_idle := 0.5
@export var recover_time := 0.35

@export_group("Charge")
## How long the headlamp flashes before it goes.
@export var rev_time := 0.8
@export var enraged_rev := 0.5
@export var charge_speed := 230.0
@export var enraged_charge_speed := 260.0
## Enraged: the beat against the wall before it comes back the other way.
@export var reverse_time := 0.3
@export var stun_time := 1.3
@export var enraged_stun := 1.0

@export_group("Sparks")
@export var spark: PackedScene = preload("res://src/bosses/railrunner_spark.tscn")
@export var grind_time := 0.55
@export var enraged_grind := 0.35
## One spark per entry, thrown low along the floor; a third joins once enraged.
@export var skitter_speeds: PackedFloat32Array = [115.0, 165.0]
@export var enraged_skitter_speed := 215.0
## Upward lean of a skittering spark's throw: 0 is flat, 1 is 45 degrees.
@export var skitter_lift := 0.55
## Seconds the lobbed spark takes per 170 px to reach you, give or take.
@export var lob_pace := 170.0

var action := Action.IDLE
var _timer := 0.0
var _anim := 0.0
var _next_is_charge := true
## Legs left in the charge that's under way: 2 for an enraged double charge.
var _legs := 0
var _left := -INF
var _right := INF
var _shots: Array[Node] = []
var _fx: Node2D


func _on_spawn() -> void:
	super()
	_fx = Node2D.new()
	_fx.name = "Fx"
	_fx.z_index = 1
	add_child(_fx)
	_fx.draw.connect(_draw_fx)


func _on_fight_started() -> void:
	_find_bounds()
	_next_is_charge = true
	_enter(Action.IDLE, timed(idle_time))


func _on_reset() -> void:
	clear_shots()
	_enter(Action.IDLE, 0.0)
	_next_is_charge = true
	_legs = 0
	if sprite:
		sprite.rotation = 0.0
		sprite.position.x = 0.0
	_fx.queue_redraw()


func die() -> void:
	clear_shots()
	if sprite:
		sprite.rotation = 0.0
	super()


## Coming at you, its plough takes the shots: anything fired at its front while
## it revs or runs glances off. Hit it from behind, or while it's stunned.
func take_damage(amount: int, from: Node = null) -> bool:
	if phase == Phase.FIGHT and _guarded_from(from):
		return false
	return super(amount, from)


func _guarded_from(from: Node) -> bool:
	if not (action == Action.REV or action == Action.CHARGE or action == Action.REVERSE):
		return false
	if not (from is Projectile):
		return false
	return ((from as Node2D).global_position.x - global_position.x) * facing > 0.0


## Sparks it threw that are still about. Gone on a reset, and on its death.
func clear_shots() -> void:
	for shot in _shots:
		if is_instance_valid(shot):
			shot.queue_free()
	_shots.clear()


func live_shots() -> Array[Node]:
	var alive: Array[Node] = []
	for shot in _shots:
		if is_instance_valid(shot) and not shot.is_queued_for_deletion():
			alive.append(shot)
	_shots = alive
	return alive


func _find_bounds() -> void:
	var arena := get_parent()
	if arena and arena.has_method(&"rect"):
		var room: Rect2 = arena.call(&"rect")
		_left = room.position.x + WALL + HALF_WIDTH
		_right = room.end.x - WALL - HALF_WIDTH


func _pose_entering() -> void:
	_frame(0)


func _fight(delta: float) -> void:
	_timer -= delta
	_anim += delta
	if sprite:
		sprite.position.x = 0.0
	match action:
		Action.IDLE:
			velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
			face_player()
			_frame(int(_anim * 3.0) % 2)
			if _timer <= 0.0 and is_on_floor():
				if _next_is_charge:
					_start_rev()
				else:
					_start_grind()
				_next_is_charge = not _next_is_charge
		Action.REV:
			# The tell: headlamp flashing, the whole body shaking on its wheels.
			velocity.x = 0.0
			_frame(int(_anim * 14.0) % 4)
			if sprite:
				sprite.position.x = 1.0 if int(_anim * 30.0) % 2 == 0 else -1.0
			if _timer <= 0.0:
				_go()
		Action.CHARGE:
			velocity.x = facing * (enraged_charge_speed if enraged else charge_speed)
			_frame(int(_anim * 16.0) % 4)
			if _at_end():
				_crash()
		Action.REVERSE:
			velocity.x = 0.0
			_frame(int(_anim * 20.0) % 4)
			if _timer <= 0.0:
				facing = -facing
				_go()
		Action.STUNNED:
			velocity.x = 0.0
			_frame(1)
			if sprite:
				# Rocked back off the wall it hit.
				sprite.rotation = -0.12 * facing
			if _timer <= 0.0:
				if sprite:
					sprite.rotation = 0.0
				_enter(Action.RECOVER, recover_time)
		Action.GRIND:
			velocity.x = 0.0
			face_player()
			_frame(int(_anim * 18.0) % 4)
			if _timer <= 0.0:
				_throw_sparks()
				_enter(Action.RECOVER, recover_time)
		Action.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
			_frame(0)
			if _timer <= 0.0:
				_enter(Action.IDLE, timed(enraged_idle if enraged else idle_time))
	_keep_in_room()
	_fx.queue_redraw()


func _start_rev() -> void:
	face_player()
	# Backed against a wall with nowhere to go that way: run the other way.
	if _room_ahead() < 48.0:
		facing = -facing
	_legs = 2 if enraged else 1
	play_sound(REV_SOUND, -2.0)
	_sfx.pitch_scale = 0.6
	_enter(Action.REV, timed(enraged_rev if enraged else rev_time))


func _go() -> void:
	_sfx.pitch_scale = 1.0
	_enter(Action.CHARGE, 0.0)


## Hit the wall at the end of a run.
func _crash() -> void:
	velocity.x = 0.0
	_legs -= 1
	shake(3.0)
	_sfx.pitch_scale = 1.0
	play_sound(CRASH_SOUND)
	if _legs > 0:
		_enter(Action.REVERSE, timed(reverse_time))
	else:
		_enter(Action.STUNNED, timed(enraged_stun if enraged else stun_time))


func _start_grind() -> void:
	face_player()
	_sfx.pitch_scale = 1.4
	play_sound(GRIND_SOUND, -2.0)
	_enter(Action.GRIND, timed(enraged_grind if enraged else grind_time))


func _throw_sparks() -> void:
	_sfx.pitch_scale = 1.0
	var from := Vector2(facing * 16.0, -6.0)
	var speeds := Array(skitter_speeds)
	if enraged:
		speeds.append(enraged_skitter_speed)
	for speed in speeds:
		_keep(shoot(spark, Vector2(facing, -skitter_lift), from, speed))
	# And one lobbed to land where the hero is, ground or hook.
	if player and is_instance_valid(player):
		var to := player.global_position + PLAYER_CENTRE - (global_position + from)
		var flight := clampf(absf(to.x) / lob_pace, 0.45, 1.1)
		var gravity := _spark_gravity()
		var v := Vector2(to.x / flight, (to.y - 0.5 * gravity * flight * flight) / flight)
		_keep(shoot(spark, v.normalized(), from, v.length()))


func _keep(shot: Node) -> void:
	if shot:
		_shots.append(shot)


func _spark_gravity() -> float:
	var probe := spark.instantiate()
	var g: float = probe.get(&"gravity_accel")
	probe.free()
	return g


## Space left in front of it before the wall it's facing.
func _room_ahead() -> float:
	return (_right - global_position.x) if facing > 0 else (global_position.x - _left)


func _at_end() -> bool:
	return is_on_wall() or _room_ahead() <= 0.5


## It never leaves its room: whatever happens, it stays between the walls.
func _keep_in_room() -> void:
	if global_position.x < _left:
		global_position.x = _left
		velocity.x = maxf(velocity.x, 0.0)
	elif global_position.x > _right:
		global_position.x = _right
		velocity.x = minf(velocity.x, 0.0)


func _enter(next: Action, time: float) -> void:
	action = next
	_timer = time
	_anim = 0.0


func _frame(index: int) -> void:
	if sprite:
		sprite.frame = index


# ---------------------------------------------------------------------------
# effects: the headlamp, sparks at the wheels, stars when it's stunned
# ---------------------------------------------------------------------------
func _lamp_on() -> bool:
	match action:
		Action.REV, Action.REVERSE:
			return int(_anim * 10.0) % 2 == 0
		Action.CHARGE:
			return true
	return false


func _draw_fx() -> void:
	if phase != Phase.FIGHT:
		return
	var f := float(facing)
	var lamp := Vector2(LAMP.x * f, LAMP.y)
	if _lamp_on():
		_fx.draw_colored_polygon(PackedVector2Array([
			lamp, lamp + Vector2(70.0 * f, -16.0), lamp + Vector2(70.0 * f, 18.0)]), Color(1.0, 0.95, 0.6, 0.22))
		_fx.draw_circle(lamp, 4.0, Color(1.0, 1.0, 0.8))
	match action:
		Action.REV:
			# Exhaust puffing out the back.
			for i in 3:
				var t := fmod(_anim * 2.5 + i / 3.0, 1.0)
				_fx.draw_circle(Vector2(-f * (20.0 + t * 14.0), -26.0 - t * 10.0), 2.0 + t * 3.0, Color(0.7, 0.72, 0.8, 0.6 * (1.0 - t)))
		Action.CHARGE:
			for i in 3:
				var y := -8.0 - i * 9.0
				_fx.draw_line(Vector2(-f * 22.0, y), Vector2(-f * (34.0 + i * 6.0), y), Color(1, 1, 1, 0.35), 1.0)
		Action.GRIND:
			# Sparks spraying off the front wheels.
			for i in 6:
				var seed_x := sin(_anim * 40.0 + i * 1.7)
				var seed_y := cos(_anim * 33.0 + i * 2.3)
				var at := Vector2(f * (12.0 + absf(seed_x) * 10.0), -2.0 - absf(seed_y) * 8.0)
				_fx.draw_rect(Rect2(at, Vector2(2, 2)), Color(1.0, 0.9, 0.4) if i % 2 == 0 else Color(0.6, 0.85, 1.0))
		Action.STUNNED:
			for i in 3:
				var a := _anim * 5.0 + i * TAU / 3.0
				_fx.draw_rect(Rect2(Vector2(cos(a) * 12.0 - 1.5, -40.0 + sin(a) * 3.0), Vector2(3, 3)), Color(1.0, 0.95, 0.5))
