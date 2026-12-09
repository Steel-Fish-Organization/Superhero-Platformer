extends Boss
## BROODMOTHER, the Undercity's boss: a larva-machine queen the size of a
## sewer pipe. Where HIVE GUARD patrols the air and BULWARK leaps and slams,
## this one stays on the floor and fills the room with trouble instead:
##
##   CRAWL  inches toward you; it stops to turn round, so jumping over it
##          buys you a moment
##   LAY    shudders (the tell), then drops one or two larvae from its tail
##          that crawl at you -- one hit each, worth shooting
##   SPIT   rears up (the tell), then lobs sludge globs that land where you
##          stand and just past you -- move, or get under the arc
##
## Enraged (below 40%) it crawls faster, lobs three globs and lays two at a
## time, with more alive at once.
##
## The brood and the globs belong to the fight: the queen keeps a list of
## every one, they never drop anything, the EnemyRespawner never hears of
## them, and they're all cleared when the fight is reset by a death or won.

enum Action { CRAWL, TURN, LAY_TELL, SPIT_TELL, RECOVER }

const LARVA_SCENE := preload("res://src/bosses/broodmother_larva.tscn")
const GLOB_SCENE := preload("res://src/bosses/broodmother_glob.tscn")
const SPIT_SOUND := preload("res://assets/audio/sfx/boss_jump.wav")
const LAY_SOUND := preload("res://assets/audio/sfx/boss_slam.wav")

@export_group("Crawl")
@export var crawl_speed := 26.0
@export var enraged_crawl_speed := 44.0
## How long it crawls between attacks.
@export var crawl_time := 1.5
@export var enraged_crawl_time := 0.9
## The pause while it turns round, after you've jumped over it.
@export var turn_time := 0.35
## Keeps its middle this far from the arena's sides, in pixels.
@export var wall_margin := 40.0

@export_group("Lay")
@export var lay_tell := 0.6
@export var larvae_per_lay := 1
@export var enraged_larvae_per_lay := 2
## The most larvae alive at once. A lay never goes over it.
@export var max_larvae := 3
@export var enraged_max_larvae := 4

@export_group("Spit")
@export var spit_tell := 0.55
@export var globs := 2
@export var enraged_globs := 3
## Space between where the globs land, in pixels.
@export var glob_spacing := 36.0
## Seconds a glob is in the air: this, plus a little more the further it goes.
@export var glob_flight := 0.55
## Where the globs leave its mouth, for the art facing right.
@export var mouth := Vector2(18, -22)

@export_group("Recover")
@export var recover_time := 0.45

var action := Action.CRAWL
var _timer := 0.0
var _anim := 0.0
var _last := Action.CRAWL
var _spits_in_row := 0
var _larvae: Array[Node] = []
var _globs: Array[Node] = []


func _on_spawn() -> void:
	super()
	add_to_group(&"broodmother")


func _on_fight_started() -> void:
	_enter(Action.CRAWL, timed(crawl_time))


func _on_reset() -> void:
	clear_brood(false)
	_enter(Action.CRAWL, 0.0)
	_last = Action.CRAWL
	_spits_in_row = 0
	_pose(0.0, 0.0)


func _pose_entering() -> void:
	_pose(0.0, 0.0)
	_frame(1)


## Beaten: its brood bursts with it.
func die() -> void:
	super()
	clear_brood(true)


# ---------------------------------------------------------------------------
# the fight
# ---------------------------------------------------------------------------
func _fight(delta: float) -> void:
	_timer -= delta
	_anim += delta
	match action:
		Action.CRAWL:
			_pose(0.0, 0.0)
			var dx := _to_hero()
			if absf(dx) > 8.0 and signf(dx) != float(facing):
				# You got behind it: it stops and heaves itself round.
				_enter(Action.TURN, timed(turn_time))
				velocity.x = 0.0
				return
			velocity.x = (enraged_crawl_speed if enraged else crawl_speed) * facing
			if _at_side(facing):
				velocity.x = 0.0
			_frame(1 + int(_anim * 8.0) % 6)
			if _timer <= 0.0 and is_on_floor():
				_choose()
		Action.TURN:
			velocity.x = 0.0
			_frame(1 + int(_anim * 4.0) % 6)
			if _timer <= 0.0:
				face_player()
				_enter(Action.CRAWL, maxf(_timer_left_after_turn(), 0.2))
		Action.LAY_TELL:
			# The tell: it stops and shudders, its tail swelling.
			velocity.x = 0.0
			var swell := 1.0 - clampf(_timer / maxf(timed(lay_tell), 0.01), 0.0, 1.0)
			_pose(0.0, swell * 0.35)
			sprite_shake(1.5)
			_frame(1 + int(_anim * 16.0) % 6)
			if _timer <= 0.0:
				_lay()
				_enter(Action.RECOVER, timed(recover_time))
		Action.SPIT_TELL:
			# The tell: it rears its head up.
			velocity.x = 0.0
			var rear := 1.0 - clampf(_timer / maxf(timed(spit_tell), 0.01), 0.0, 1.0)
			_pose(rear * 0.3, rear * 0.5)
			_frame(3)
			if _timer <= 0.0:
				_spit()
				_enter(Action.RECOVER, timed(recover_time))
		Action.RECOVER:
			velocity.x = 0.0
			_pose(0.0, 0.0)
			_frame(1)
			if _timer <= 0.0:
				_enter(Action.CRAWL, timed(enraged_crawl_time if enraged else crawl_time))


## Never more than two spits in a row while there's room for larvae, and never
## two lays in a row: readable without being fully predictable.
func _choose() -> void:
	face_player()
	var room := brood_cap() - live_larvae().size()
	var pick := Action.SPIT_TELL
	if room > 0 and _last != Action.LAY_TELL and (_spits_in_row >= 2 or randf() < 0.45):
		pick = Action.LAY_TELL
	_last = pick
	_spits_in_row = _spits_in_row + 1 if pick == Action.SPIT_TELL else 0
	if pick == Action.LAY_TELL:
		play_sound(LAY_SOUND, -10.0)
	_enter(pick, timed(lay_tell if pick == Action.LAY_TELL else spit_tell))


func _lay() -> void:
	var count := mini(enraged_larvae_per_lay if enraged else larvae_per_lay, brood_cap() - live_larvae().size())
	var sides := _sides(12.0)
	for i in count:
		var larva := LARVA_SCENE.instantiate() as Node2D
		# Built from a scene, but not one the EnemyRespawner should ever rebuild:
		# it skips anything without a scene path.
		larva.scene_file_path = ""
		var x := clampf(global_position.x - facing * (26.0 + i * 12.0), sides.x, sides.y)
		larva.set(&"velocity", Vector2(-facing * (40.0 + i * 25.0), -130.0))
		get_parent().add_child(larva, true)
		larva.global_position = Vector2(x, global_position.y - 4.0)
		_larvae.append(larva)
	shake(1.0)


func _spit() -> void:
	play_sound(SPIT_SOUND, -4.0)
	var n := enraged_globs if enraged else globs
	var from := global_position + Vector2(mouth.x * facing, mouth.y)
	var target := player.global_position.x if player and is_instance_valid(player) else global_position.x + facing * 80.0
	var away := signf(target - global_position.x)
	if away == 0.0:
		away = float(facing)
	var sides := _sides(10.0)
	for i in n:
		# Two: on you and just past you. Three: either side of you as well.
		var step := float(i) if n < 3 else float(i - 1)
		var land := Vector2(clampf(target + step * glob_spacing * away, sides.x, sides.y), _floor_y() - 4.0)
		var glob := shoot(GLOB_SCENE, Vector2.RIGHT, from - global_position)
		if glob == null:
			continue
		glob.set(&"velocity", lob(from, land, glob.get(&"gravity_accel")))
		_globs.append(glob)


## The launch velocity that carries something from `from` to `to` under
## `gravity`, taking longer the further it has to go.
func lob(from: Vector2, to: Vector2, gravity: float) -> Vector2:
	var d := to - from
	var t := clampf(glob_flight + absf(d.x) / 300.0, 0.6, 1.1)
	return Vector2(d.x / t, (d.y - 0.5 * gravity * t * t) / t)


# ---------------------------------------------------------------------------
# the brood
# ---------------------------------------------------------------------------
func brood_cap() -> int:
	return enraged_max_larvae if enraged else max_larvae


func live_larvae() -> Array[Node]:
	var alive: Array[Node] = []
	for larva in _larvae:
		if is_instance_valid(larva) and not larva.get(&"_dead"):
			alive.append(larva)
	_larvae = alive
	return _larvae


func live_globs() -> Array[Node]:
	var alive: Array[Node] = []
	for glob in _globs:
		if is_instance_valid(glob) and not glob.is_queued_for_deletion():
			alive.append(glob)
	_globs = alive
	return _globs


## Clears every larva and glob it has out. `burst` blows the larvae up (the
## win); otherwise they just go (a reset, behind the death screen).
func clear_brood(burst: bool) -> void:
	for larva in _larvae:
		if is_instance_valid(larva):
			if burst and not larva.get(&"_dead"):
				larva.call(&"die")
			else:
				larva.queue_free()
	for glob in _globs:
		if is_instance_valid(glob):
			glob.queue_free()
	_larvae.clear()
	_globs.clear()


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
func _enter(next: Action, time: float) -> void:
	action = next
	_timer = time


func _timer_left_after_turn() -> float:
	return timed(enraged_crawl_time if enraged else crawl_time) * 0.5


func _to_hero() -> float:
	if player == null or not is_instance_valid(player):
		return 0.0
	return player.global_position.x - global_position.x


## The room's floor from side to side, less `inset` from each wall.
func _sides(inset: float) -> Vector2:
	var arena := get_parent()
	if arena and arena.has_method(&"rect"):
		var r: Rect2 = arena.call(&"rect")
		return Vector2(r.position.x + 16.0 + inset, r.end.x - 16.0 - inset)
	var x := _home_global().x
	return Vector2(x - 160.0, x + 160.0)


## True at the side of the room it's heading for.
func _at_side(dir: int) -> bool:
	var arena := get_parent()
	if arena == null or not arena.has_method(&"rect"):
		return false
	var r: Rect2 = arena.call(&"rect")
	return (dir < 0 and global_position.x <= r.position.x + wall_margin) \
		or (dir > 0 and global_position.x >= r.end.x - wall_margin)


## Rears (`tilt`, the head up) and swells (`stretch`, taller), keeping its
## underside on the floor.
func _pose(tilt: float, stretch: float) -> void:
	if sprite == null:
		return
	sprite.scale = Vector2(3.0 + stretch * 0.4, 3.0 + stretch)
	sprite.position = Vector2(0.0, -8.0 * sprite.scale.y)
	sprite.rotation = -facing * tilt


func sprite_shake(amount: float) -> void:
	if sprite:
		sprite.position.x = sin(_anim * 70.0) * amount


## Row 0 is the crawl, frames 1-6; frame 8 is the hurt flash.
func _frame(index: int) -> void:
	if sprite == null:
		return
	sprite.frame = 8 if _flash > 0.0 and int(_flash * 40.0) % 2 == 0 else index


## `home` is where it was placed, in its arena's space; this is in the world's.
func _home_global() -> Vector2:
	var parent := get_parent() as Node2D
	return parent.to_global(home) if parent else home


## The floor it crawls on, in the world's space.
func _floor_y() -> float:
	return _home_global().y
