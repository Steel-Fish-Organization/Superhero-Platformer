extends Boss
## WEATHERVANE, the Rooftops boss: a rooftop weather machine that got ideas.
## It never touches the floor. It perches on the three high ledges at the top of
## its room and hops between them, and everything it does comes down from above:
##
##   BOLTS   on a perch it crackles (the tell), then fires three bolts, one at a
##           time, each aimed where you are at that instant -- keep moving
##   STRIKE  raises its rod (the tell); a marker flashes on the ground under you,
##           and lightning comes down that column -- step out of it
##   HOP     crouches (the tell) and hops in an arc to another perch -- its
##           body hurts, so don't be on the ledge it's landing on
##
## Perched it's a sitting target from the platforms below it, or from the floor
## with an aimed shot. Enraged (below 40%) it hops faster, waits less, and its
## strike comes down twice: the second marker lands where you stepped to.

enum Action { PERCH, BOLT_TELL, BOLTS, STRIKE_TELL, STRIKE_HOLD, HOP_TELL, HOP }

const JUMP_SOUND := preload("res://assets/audio/sfx/boss_jump.wav")
const CHARGE_SOUND := preload("res://assets/audio/sfx/bar_fill.wav")
const WORLD_MASK := 1

@export_group("Perches")
## Where it can sit, as offsets from where it was placed. Its feet go here.
@export var perches: Array[Vector2] = [Vector2(-128, 32), Vector2.ZERO, Vector2(128, 32)]
@export var perch_time := 0.6
@export var enraged_perch_time := 0.4
@export var hop_tell := 0.35
@export var hop_time := 0.9
@export var enraged_hop_time := 0.6
## How far above the higher perch the arc goes.
@export var hop_height := 36.0

@export_group("Bolts")
@export var projectile: PackedScene = preload("res://src/bosses/weathervane_bolt.tscn")
@export var bolts := 3
@export var bolt_gap := 0.22
@export var bolt_speed := 165.0
@export var bolt_tell := 0.5
## Where the bolts leave from, from its feet.
@export var muzzle := Vector2(0, -20)

@export_group("Strike")
@export var strike_scene: PackedScene = preload("res://src/bosses/weathervane_strike.tscn")
## The boss raises its rod for this long before the marker appears.
@export var rod_tell := 0.35
## How long the marker flashes on the ground before the lightning lands.
@export var strike_tell := 0.8
## The marker never flashes for less than this, however high the alert.
@export var min_strike_tell := 0.55
@export var strike_damage := 4
## Strikes per attack: 1, and 2 once enraged.
@export var strikes := 1
## Between the first marker and the second.
@export var strike_gap := 0.45

var action := Action.PERCH
## Which of `perches` it's on, or hopping to.
var perch := 1
## Attacks made: odd ones are strikes.
var attacks := 0

var _timer := 0.0
var _anim := 0.0
var _left := 0
var _hop_from := Vector2.ZERO
var _hop_to := Vector2.ZERO
var _hop_t := 0.0
var _hop_len := 1.0
## Bolts and strikes it put in the arena, cleared on a reset or its death.
var _spawned: Array[Node] = []


func _on_spawn() -> void:
	super()
	use_gravity = false
	# It flies: no floor or wall stops it, and its moves never leave the room.
	collision_mask = 0


func _on_fight_started() -> void:
	perch = 1
	_enter(Action.PERCH, timed(perch_time))


func _on_reset() -> void:
	_clear_spawned()
	perch = 1
	attacks = 0
	strikes = 1
	_enter(Action.PERCH, 0.0)
	queue_redraw()


func _on_enraged() -> void:
	strikes = 2


func die() -> void:
	super()
	_clear_spawned()
	queue_redraw()


func _pose_entering() -> void:
	_frame(0)


func perch_point(index: int) -> Vector2:
	return home + perches[clampi(index, 0, perches.size() - 1)]


func _fight(delta: float) -> void:
	_timer -= delta
	_anim += delta
	queue_redraw()
	match action:
		Action.PERCH:
			_hold(delta)
			face_player()
			_frame(0)
			if _timer <= 0.0:
				attacks += 1
				if attacks % 2 == 0:
					_enter(Action.STRIKE_TELL, timed(rod_tell))
					play_sound(CHARGE_SOUND, -4.0)
				else:
					_enter(Action.BOLT_TELL, timed(bolt_tell))
		Action.BOLT_TELL:
			_hold(delta)
			face_player()
			_frame(1)
			if _timer <= 0.0:
				_left = bolts
				_enter(Action.BOLTS, 0.0)
		Action.BOLTS:
			_hold(delta)
			face_player()
			_frame(2)
			if _timer <= 0.0:
				_bolt()
				_left -= 1
				if _left > 0:
					_timer = timed(bolt_gap)
				else:
					_enter(Action.HOP_TELL, timed(hop_tell))
		Action.STRIKE_TELL:
			_hold(delta)
			_frame(1)
			if _timer <= 0.0:
				_strike()
				_left = strikes - 1
				_enter(Action.STRIKE_HOLD, timed(strike_gap) if _left > 0 else _strike_tell() + 0.3)
		Action.STRIKE_HOLD:
			_hold(delta)
			_frame(2)
			if _timer <= 0.0:
				if _left > 0:
					_strike()
					_left -= 1
					_timer = _strike_tell() + 0.3 if _left == 0 else timed(strike_gap)
				else:
					_enter(Action.HOP_TELL, timed(hop_tell))
		Action.HOP_TELL:
			# Crouches on the ledge before it goes.
			_hold(delta)
			_frame(1)
			if _timer <= 0.0:
				_start_hop()
		Action.HOP:
			_frame(0)
			_hop_t = minf(_hop_t + delta / _hop_len, 1.0)
			var target := _hop_from.lerp(_hop_to, _hop_t) + Vector2(0.0, -sin(_hop_t * PI) * _hop_arc())
			velocity = (target - position) / maxf(delta, 0.0001)
			facing = 1 if _hop_to.x > _hop_from.x else -1
			if _hop_t >= 1.0:
				position = _hop_to
				velocity = Vector2.ZERO
				_enter(Action.PERCH, timed(enraged_perch_time if enraged else perch_time))


## Sits on its perch, with a little bob.
func _hold(_delta: float) -> void:
	var at := perch_point(perch) + Vector2(0.0, -absf(sin(_anim * 4.0)) * 1.5)
	velocity = (at - position) * 10.0


func _hop_arc() -> float:
	return hop_height + absf(_hop_to.y - _hop_from.y) * 0.5


func _start_hop() -> void:
	var others := []
	for i in perches.size():
		if i != perch:
			others.append(i)
	perch = others.pick_random() if not others.is_empty() else perch
	_hop_from = position
	_hop_to = perch_point(perch)
	_hop_t = 0.0
	_hop_len = timed(enraged_hop_time if enraged else hop_time)
	play_sound(JUMP_SOUND)
	_enter(Action.HOP, _hop_len)


func _bolt() -> void:
	var aim := direction_to_player(global_position + muzzle)
	_track(shoot(projectile, aim, muzzle, bolt_speed))


## Puts a strike marker on the ground under the hero.
func _strike() -> void:
	if strike_scene == null or player == null or not is_instance_valid(player):
		return
	var strike := strike_scene.instantiate() as Node2D
	strike.set(&"tell", _strike_tell())
	strike.set(&"damage", strike_damage)
	get_parent().add_child(strike)
	strike.global_position = _ground_under(player.global_position)
	strike.set(&"top", _room_top())
	_track(strike)


func _strike_tell() -> float:
	return maxf(timed(strike_tell), min_strike_tell)


## The first floor or ledge at or below `point`.
func _ground_under(point: Vector2) -> Vector2:
	var from := point + Vector2(0.0, -4.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 400.0), WORLD_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return Vector2(point.x, hit["position"].y) if not hit.is_empty() else point


## The top of the arena, which the lightning comes down from.
func _room_top() -> float:
	var arena := get_parent() as Node2D
	return arena.global_position.y if arena is BossArena else global_position.y - 200.0


func _track(thing: Node) -> void:
	if thing == null:
		return
	var alive: Array[Node] = []
	for n in _spawned:
		if is_instance_valid(n):
			alive.append(n)
	alive.append(thing)
	_spawned = alive


## Its bolts and strikes, gone -- a fight called off by a death mustn't leave
## lightning waiting for the hero when they walk back in.
func _clear_spawned() -> void:
	for thing in _spawned:
		if is_instance_valid(thing):
			thing.queue_free()
	_spawned.clear()


func _enter(next: Action, time: float) -> void:
	action = next
	_timer = time


## Rows of the sheet: 0 idle, 1 aggro (its tells), 2 attacking, 3 hurt.
func _frame(row: int) -> void:
	if sprite == null:
		return
	if _flash > 0.0:
		row = 3
	sprite.frame = row * 10 + 1 + int(_anim * 10.0) % 3


## The weathervane on its head, and its tells: sparks while it charges bolts,
## the rod lit up while it calls a strike, a squash before it hops.
func _draw() -> void:
	if not visible or phase == Phase.DYING or phase == Phase.DEFEATED:
		return
	var head := Vector2(0.0, -40.0)
	var tip := head + Vector2(0.0, -12.0)
	var rod_lit := phase == Phase.FIGHT and (action == Action.STRIKE_TELL or action == Action.STRIKE_HOLD)
	var rod_colour := Color(1.0, 0.95, 0.45) if rod_lit and int(_anim * 16.0) % 2 == 0 else Color(0.62, 0.68, 0.8)
	draw_line(head, tip, rod_colour, 2.0)
	# The vane: an arrow that spins in the wind, and points at you while it's busy.
	var spin := _anim * 3.0 if action == Action.PERCH or action == Action.HOP else (0.0 if facing > 0 else PI)
	var dir := Vector2(cos(spin), 0.0)
	draw_line(tip + Vector2(0, 2) - dir * 8.0, tip + Vector2(0, 2) + dir * 8.0, rod_colour, 2.0)
	draw_circle(tip + Vector2(0, 2) + dir * 8.0, 2.0, rod_colour)
	if rod_lit:
		draw_circle(tip, 4.0 + sin(_anim * 30.0), Color(1.0, 0.95, 0.45, 0.7))
	if phase == Phase.FIGHT and action == Action.BOLT_TELL:
		# Sparks crawling over its body.
		for i in 4:
			var a := _anim * 9.0 + i * TAU / 4.0
			var p := Vector2(cos(a), sin(a)) * 16.0 + Vector2(0, -22)
			draw_line(p, p + Vector2(cos(a * 3.0), sin(a * 3.0)) * 5.0, Color(0.6, 0.95, 1.0), 1.5)
	if phase == Phase.FIGHT and action == Action.HOP_TELL:
		draw_line(Vector2(-12, 0), Vector2(12, 0), Color(1, 1, 1, 0.6), 1.0)
