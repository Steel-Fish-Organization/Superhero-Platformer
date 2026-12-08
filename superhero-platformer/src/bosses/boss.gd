class_name Boss
extends Enemy
## Base for mid-bosses and stage bosses. Plays the Mega Man fight opening: the
## boss drops in, everything holds still while its health bar fills a unit at a
## time, then the fight starts. Death is a chain of explosions and a burst of
## orbs, after which `defeated` goes out.
##
## A BossArena runs the fight -- it calls begin_intro() when the hero walks in,
## and reset_fight() if they die partway through. A boss isn't put back by the
## EnemyRespawner, and it never drops anything.
##
## A boss type extends this and fills in `_fight(delta)`, plus `_on_fight_started`
## and `_on_enraged` if it wants them. Timers should be multiplied by
## alert_scale(), so a hero who took their time rescuing people meets a faster
## boss.

## The health bar has finished filling and the fight is on.
signal intro_finished
## The bar moved: the HUD draws `displayed` out of `max_health`.
signal bar_changed(displayed: int, maximum: int)
## The death sequence has played out.
signal defeated

enum Phase { DORMANT, ENTERING, FILLING, FIGHT, DYING, DEFEATED }

const FILL_SOUND := preload("res://assets/audio/sfx/bar_fill.wav")
const APPEAR_SOUND := preload("res://assets/audio/sfx/boss_appear.wav")
const EXPLODE_SOUND := preload("res://assets/audio/sfx/explode.wav")
const BURST_SCENE := preload("res://src/fx/death_burst.tscn")

@export_group("Boss")
@export var boss_name := "BOSS"
## The health bar's colour on the HUD.
@export var bar_color := Color(0.85, 0.4, 1.0)
## Falls in from this far above where it was placed.
@export var entry_drop := 150.0
@export var entry_speed := 300.0
## Seconds per unit while the bar fills.
@export var fill_step := 0.04
## Below this share of its health it gets faster or meaner -- see _on_enraged.
@export_range(0.0, 1.0) var enrage_at := 0.4
## A slide does a charged shot's damage to an ordinary enemy. A boss takes
## this much at most, so the fight is about shooting.
@export var slide_damage := 2
## After a hit it flashes and shrugs off anything else for this long, as Mega
## Man bosses do -- so holding fire isn't a strategy, and a charged shot is
## worth the wait.
@export var hit_guard := 0.4
@export var death_time := 1.6

var phase := Phase.DORMANT
var displayed_health := 0
var enraged := false
## Where it was placed: the intro ends here, and a reset puts it back.
var home := Vector2.ZERO

var _clock := 0.0
var _guard := 0.0
var _sfx: AudioStreamPlayer2D


func _on_spawn() -> void:
	add_to_group(&"boss")
	home = position
	only_active_on_screen = false
	drop_chance = 0.0
	_sfx = AudioStreamPlayer2D.new()
	_sfx.name = "BossSound"
	add_child(_sfx)
	_go_dormant()


func _go_dormant() -> void:
	phase = Phase.DORMANT
	health = max_health
	displayed_health = 0
	enraged = false
	visible = false
	invulnerable = true
	collision_layer = 0
	velocity = Vector2.ZERO
	position = home
	_flash = 0.0
	if _visual():
		_visual().modulate = Color.WHITE


## The arena calls this once the doors are shut and the hero is in.
func begin_intro() -> void:
	if phase != Phase.DORMANT:
		return
	position = home - Vector2(0.0, entry_drop)
	visible = true
	phase = Phase.ENTERING
	face_player()
	play_sound(APPEAR_SOUND)


## Back to before the fight, for when the hero dies mid-fight. A boss that has
## already been beaten stays beaten.
func reset_fight() -> void:
	if phase == Phase.DYING or phase == Phase.DEFEATED:
		return
	_go_dormant()
	_guard = 0.0
	_on_reset()
	bar_changed.emit(0, max_health)


func is_fighting() -> bool:
	return phase == Phase.FIGHT


func is_beaten() -> bool:
	return phase == Phase.DYING or phase == Phase.DEFEATED


func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group(&"player") as Node2D
	match phase:
		Phase.ENTERING:
			position.y = move_toward(position.y, home.y, entry_speed * delta)
			_pose_entering()
			if is_equal_approx(position.y, home.y):
				phase = Phase.FILLING
				_clock = 0.0
		Phase.FILLING:
			_clock -= delta
			if _clock <= 0.0:
				_clock = fill_step
				displayed_health = mini(displayed_health + 1, max_health)
				bar_changed.emit(displayed_health, max_health)
				play_sound(FILL_SOUND, -6.0)
				if displayed_health >= max_health:
					_start_fight()
		Phase.FIGHT:
			_guard = maxf(_guard - delta, 0.0)
			super(delta)
		Phase.DYING:
			_dying(delta)


func _start_fight() -> void:
	phase = Phase.FIGHT
	invulnerable = false
	collision_layer = HOSTILE_LAYER
	_woken = true
	intro_finished.emit()
	_on_fight_started()


# ---------------------------------------------------------------------------
# for each boss to fill in
# ---------------------------------------------------------------------------
func _behaviour(delta: float) -> void:
	_fight(delta)


## The fight itself. Set `velocity`; move_and_slide is called for you.
func _fight(_delta: float) -> void:
	pass


func _on_fight_started() -> void:
	pass


## Health has dropped below `enrage_at`.
func _on_enraged() -> void:
	pass


## The fight was called off by a reset: clear any attack in progress.
func _on_reset() -> void:
	pass


## Sets the sprite while it drops in.
func _pose_entering() -> void:
	pass


# ---------------------------------------------------------------------------
# damage and death
# ---------------------------------------------------------------------------
func take_damage(amount: int, from: Node = null) -> bool:
	if phase != Phase.FIGHT:
		return false
	# Still flashing from the last hit: the shot is used up, to no effect.
	if _guard > 0.0:
		return true
	# A slide is the hero themselves coming through.
	if from != null and from == player:
		amount = mini(amount, slide_damage)
	if not super(amount, from):
		return false
	_guard = hit_guard
	_flash = hit_guard
	displayed_health = maxi(health, 0)
	bar_changed.emit(displayed_health, max_health)
	if not enraged and health > 0 and float(health) / float(max_health) <= enrage_at:
		enraged = true
		_on_enraged()
	return true


func get_contact_damage() -> int:
	return contact_damage if phase == Phase.FIGHT else 0


func die() -> void:
	if phase == Phase.DYING or phase == Phase.DEFEATED:
		return
	phase = Phase.DYING
	_dead = true
	invulnerable = true
	collision_layer = 0
	velocity = Vector2.ZERO
	health = 0
	displayed_health = 0
	bar_changed.emit(0, max_health)
	_clock = 0.0
	died.emit(self)


## A string of explosions across the body, then the orbs, then gone.
func _dying(delta: float) -> void:
	var before := _clock
	_clock += delta
	var visual := _visual()
	if visual:
		visual.modulate = Color(3, 3, 3) if int(_clock * 20.0) % 2 == 0 else Color.WHITE
	# One explosion every 0.12s.
	if int(_clock / 0.12) != int(before / 0.12) and _clock < death_time:
		var fx := death_effect.instantiate() as Node2D if death_effect else null
		if fx:
			fx.position = position + _sprite_offset() + Vector2(randf_range(-16, 16), randf_range(-16, 16))
			get_parent().add_child(fx)
		play_sound(EXPLODE_SOUND, -4.0)
	if _clock >= death_time:
		phase = Phase.DEFEATED
		visible = false
		var burst := BURST_SCENE.instantiate() as Node2D
		burst.position = position + _sprite_offset()
		burst.set(&"colour", bar_color)
		get_parent().add_child(burst)
		play_sound(EXPLODE_SOUND)
		defeated.emit()


## No little health pip: the HUD has the boss's bar.
func _draw() -> void:
	pass


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
func play_sound(stream: AudioStream, volume_db := 0.0) -> void:
	if _sfx == null or stream == null:
		return
	_sfx.stream = stream
	_sfx.volume_db = volume_db
	_sfx.play()


## Shakes the screen, for landings and slams.
func shake(amount: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam and cam.has_method(&"shake"):
		cam.call(&"shake", amount)


## Seconds scaled by the alert level: the longer the hero took, the shorter.
func timed(seconds: float) -> float:
	return seconds * alert_scale()
