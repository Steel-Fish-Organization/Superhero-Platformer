extends CharacterBody2D
## Mega Man / Mega Man X style movement and shooting.
##
## Everything worth tuning is an @export below, so you can drag the values in
## the inspector. Speeds are pixels/second at 60 physics ticks; the original
## per-frame values from the games are noted in the comments.
##
## Controls (either layout):
##   arrows / WASD   			move and climb
##	 left shift	+ arrows/WASD	hold to run
##   X / K / Space   			jump, hold for height
##   Z / J / LMB     			fire, hold to charge
##   C / L           			slide (or down + jump)
##   hold down       			crouch (on the ground)
##   mouse           			aim, once it moves
##   Q               			next weapon
##   R              			 respawn (debug builds only)
##
## Gamepad: left stick / D-pad move, right stick aims. Jump A or LT, fire X or
## RT, slide B or LB -- the shoulder buttons are there so you can keep your
## right thumb on the aim stick.

## The camera listens for this so it snaps to the spawn room instead of
## scrolling to it as if you had walked there.
signal respawned
## The HUD listens for this.
signal health_changed(current: int, maximum: int)
## A weapon's energy bar went up or down. `index` is its slot in `weapons`.
signal energy_changed(index: int, current: int, maximum: int)
## A different weapon was equipped.
signal weapon_changed(index: int)


# These are @export rather than const so you can drag them in the inspector
# while the game is running (Debug > "Remote" tree) and feel the change live.
# Editing the numbers here works too, as long as you haven't overridden them on
# the Player node -- an inspector tweak saves into player.tscn and wins.

@export_group("Running")
@export var run_speed := 90.0           # 1.5 px/frame  (MM ~1.36, MMX walk 1.5)

@export_group("Jumping")
## Initial upward speed. Bigger number = higher jump.
@export var jump_velocity := -310.0     # 5.17 px/frame
## Pulls you down. Smaller number = floatier, longer hang time.
@export var gravity := 720.0            # 0.2 px/frame^2
## Fastest you can ever fall.
@export var max_fall := 360.0           # 6 px/frame
## Releasing jump mid-rise multiplies the remaining rise by this.
@export var jump_cut := 0.45
## You can still jump this long after walking off a ledge.
@export var coyote_time := 0.06
## A jump pressed this soon before landing still counts.
@export var jump_buffer := 0.08

@export_group("Slide")
@export var slide_speed := 150.0        # 2.5 px/frame
@export var slide_time := 0.42          # ~26 frames, as in MM4-6
@export var slide_cooldown := 0.06
## A slide pressed this soon before one can start (the tail of the previous
## slide, or its cooldown) still happens. Longer than the jump buffer so that
## chaining slides never drops a press: it covers the last ~8 frames of a slide
## plus slide_cooldown.
@export var slide_buffer := 0.22

@export_group("Ladders")
@export var climb_speed := 60.0
@export var ladder_snap := 2.0          # px/frame pull toward the ladder centre
## The little hop that pops you onto the ledge at the top of a ladder.
@export var ladder_dismount_hop := -110.0
## Jumping off a ladder uses this share of a normal jump.
@export var ladder_jump_scale := 0.85

@export_group("Earned abilities")
## These do nothing until an Upgrade grants the matching ability -- see
## src/rescue/upgrades/. The numbers are here so they stay tunable either way.
## The mid-air jump, usually a little weaker than the one off the ground.
@export var double_jump_velocity := -270.0
## Jumps allowed in the air once "double_jump" is earned.
@export var air_jumps := 1
## Air dash: a flat burst forward, on the slide button, once per time airborne.
@export var air_dash_speed := 220.0
@export var air_dash_time := 0.18
## What jumping off a hook or ledge is multiplied by with "hook_boost".
@export var hook_boost_jump := 1.2
@export var hook_boost_speed := 1.6

@export_group("Hanging")
## Jump up into the underside of a one-way platform, or touch a hook from any
## angle, and the hero latches on -- Darkwing Duck style. Hanging you can shoot
## in any direction, jump off, drop off with down, or press up to climb onto a
## platform you're hanging under.
@export var hang_enabled := true
## How far below the grabbed surface the hero's feet end up.
@export var hang_drop := 26.0
## Jumping off a hang, as a share of a normal jump.
@export var hang_jump_scale := 1.0
## After letting go, nothing can be grabbed for this long...
@export var regrab_delay := 0.25
## ...and the hook or platform you just left stays off limits for this long, so
## jumping straight up off one doesn't snap you back onto it.
@export var same_grab_delay := 0.7
## How far above the head to look for a platform underside to grab.
@export var grab_reach := 6.0

@export_group("Aiming")
## Aim at the mouse (or touchpad) once it moves. The reticle replaces the cursor.
@export var mouse_aim := true
## Aim with the right stick while it's pushed.
@export var stick_aim := true
## How far out from the hero the reticle sits when aiming with the stick.
@export var stick_reticle_distance := 56.0

@export_group("Weapons")
## The main gun goes here: unlimited, always carried. Darkwing Duck style, the
## hero holds at most one special weapon on top of it, picked up from canisters
## in the stage (Pickup, kind SPECIAL) -- it joins as slot 1 and Q switches
## between the two. Anything past the first entry is dropped at start; the
## special comes from GameState, so it follows you from stage to stage.
## Everything about how a weapon behaves lives in its resource file.
@export var weapons: Array[Weapon] = []

## Slots in `weapons`.
const MAIN := 0
const SPECIAL := 1

## How fast the buster charges. Upgrades raise it; 2.0 charges twice as fast.
@export var charge_rate := 1.0
## Size of every weapon's energy bar. Each weapon's shots cost `energy_cost`
## units of it; a weapon whose shots cost nothing never shows a bar.
@export var max_energy := 28

@export_group("Health")
@export var max_health := 28
## Seconds of stun after a hit.
@export var hurt_time := 0.35
## Seconds you can't be hit again for.
@export var invuln_time := 1.2
@export var knockback := 55.0

@export_group("Environment")
## None of these do anything on ordinary ground in open air. Water and currents
## are zones in src/hazards/ that tell the hero when they're inside; ice is a
## floor tile whose "surface" custom data is 1 (SURFACE_ICE).
## Underwater, Mega Man style: gravity is multiplied by this, so the same jump
## goes much higher and hangs longer. Walking speed doesn't change.
@export var water_gravity_scale := 0.6
## Fastest you sink underwater.
@export var water_max_fall := 150.0
## On ice, walking speeds up at this rate (px/s per second) instead of at once...
@export var ice_accel := 240.0
## ...and slows down, or turns round, at this one: let go and you slide.
@export var ice_decel := 160.0
## Holding jump as a spring throws you adds this share to its height.
@export var spring_hold_bonus := 0.25
## Walking against a current, it pushes you back no faster than this share of
## run_speed -- so even a strong one can be walked against, slowly.
@export var current_walk_cap := 0.75

## The "surface" custom data value of an icy floor tile.
const SURFACE_ICE := 1

const MID_CHARGE_TINT := Color(1.35, 1.35, 1.6)
const FULL_CHARGE_TINT := Color(1.7, 1.9, 2.2)
## Shoulder height while crouched or sliding, where low shots come from.
const LOW_SHOULDER_Y := -8.0
## Mouse travel (in game pixels, at 432x240) needed to switch to mouse aiming,
## so a bumped desk doesn't take over a keyboard player's aim.
const MOUSE_WAKE_DISTANCE := 12.0

## STRAIGHT is classic Mega Man: shots go the way you face.
enum AimMode { STRAIGHT, MOUSE, STICK }

# Standing box is 3 tiles tall so it fits 3-tile corridors; the slide box is
# short enough to fit a 2-tile (16px) gap.
const STAND_SIZE := Vector2(12, 24)
## Backstop only: fall past this and you respawn. The room camera handles normal
## pits, since it knows where the rooms actually are.
@export var fall_limit := 4000.0

var facing := 1
var sliding := false
var crouching := false
var climbing := false
var hanging := false
var dashing := false
var aim_mode := AimMode.STRAIGHT
## Unit vector shots are fired along.
var aim_dir := Vector2.RIGHT
## Set by the room camera during a screen transition -- input is ignored and the
## camera moves the player through the doorway itself.
var frozen := false
## Out of health and playing the death animation. Respawns when it finishes.
var dying := false

var health := 0
var weapon_index := 0
## Energy left in each weapon, by slot. Free weapons sit at max and stay there.
var energy: Array[int] = []

var _hurt_timer := 0.0
var _invuln := 0.0
## Counts down after a respawn. A hazard's list of what it touches is a
## frame behind, so without this one that just killed you would kill you again
## at the checkpoint.
var _respawn_grace := 0.0
var _spawn_point := Vector2.ZERO
var _slide_timer := 0.0
var _slide_cooldown := 0.0
var _slide_buffer := 0.0
## Which way the current slide goes. Separate from `facing`, which follows the
## aim, so you can slide away from where you're shooting.
var _slide_dir := 1
## Enemies the current slide has already hit. Each takes one hit per slide.
var _slide_hits: Array[Node] = []
var _coyote := 0.0
var _jump_buffer := 0.0
var _jump_cut_used := false
var _fire_cooldown := 0.0
var _charge := 0.0
var _charging := false
var _fire_down := false
## Set by ignore_fire_until_released().
var _swallow_fire := false
## Shot waiting for atk_release to finish before it leaves the muzzle.
var _pending_shot: Weapon = null
var _ladder: Area2D = null
## What we're hanging from: the world point the hands hold, the top of the
## platform (INF for a hook, which has no top to climb onto), and the hook node.
var _hang_anchor := Vector2.ZERO
var _hang_surface := INF
var _hang_hook: Area2D = null
var _regrab := 0.0
var _last_grab := 0.0
var _last_grab_anchor := Vector2.ZERO
var _last_grab_hook: Area2D = null
var _shots: Array[Node] = []
## The muzzle's right-facing position from the scene: its y is the standing
## shoulder height, its x how far out along the aim shots appear.
var _muzzle_offset := Vector2.ZERO
var _mouse_travel := 0.0
## Whatever an upgrade touches is remembered here first, so applying the set
## again never compounds.
var _base_properties: Dictionary = {}
## Abilities granted by the upgrades earned so far.
var _abilities: Array[StringName] = []
var _air_jumps_used := 0
var _air_dash_used := false
var _dash_timer := 0.0
var _dash_dir := 1
var _was_on_floor := false
var _floor_state_initialized := false
## Hurtbox shapes for standing and for sliding/crouching, built in _ready.
var _hurt_stand: Shape2D
var _hurt_low: RectangleShape2D
var _hurt_stand_y := 0.0
var _hurt_low_y := 0.0
## True while the hero's middle is inside a water zone.
var in_water := false
## The "surface" custom data of the floor tile underfoot: 0 normal, 1 ice.
var floor_surface := 0
## Water and current zones the hero is touching, in the order entered.
var _env_zones: Array[Area2D] = []

@onready var anim_spr: AnimatedSprite2D = $AnimatedSprite
@onready var stand_shape: CollisionShape2D = $StandShape
@onready var slide_shape: CollisionShape2D = $SlideShape
@onready var muzzle: Marker2D = $Muzzle
@onready var hurtbox: Area2D = $Hurtbox
@onready var hurt_shape: CollisionShape2D = $Hurtbox/Shape
@onready var hook_probe: Area2D = $HookProbe
@onready var reticle: Node2D = $Reticle


func _ready() -> void:
	add_to_group(&"player")
	_spawn_point = global_position
	_muzzle_offset = muzzle.position
	health = max_health
	_load_loadout()
	_build_low_hurtbox()
	$LadderProbe.area_entered.connect(func(a: Area2D) -> void: _ladder = a)
	$LadderProbe.area_exited.connect(func(a: Area2D) -> void:
		if _ladder == a:
			_ladder = null)

	# Whatever you earned by saving people, you keep.
	var state := get_node_or_null(^"/root/GameState")
	if state:
		state.upgrade_unlocked.connect(_on_upgrade_unlocked)
		state.progress_reset.connect(apply_upgrades)
		apply_upgrades()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Picks the aiming device from whatever was touched last. Right-stick aiming is
## picked up in _update_aim, since it's a held state rather than an event.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if mouse_aim and aim_mode != AimMode.MOUSE:
			_mouse_travel += (event as InputEventMouseMotion).relative.length()
			if _mouse_travel >= MOUSE_WAKE_DISTANCE:
				_set_aim_mode(AimMode.MOUSE)
	elif aim_mode == AimMode.MOUSE:
		# Picking up the controller hands aiming back to it.
		var pad_button := event is InputEventJoypadButton and event.is_pressed()
		var pad_stick := event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5
		if pad_button or pad_stick:
			_set_aim_mode(AimMode.STRAIGHT)


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	_update_environment()

	# A free respawn is a testing aid: debug builds only, so a player can't
	# skip the life it would cost.
	if OS.is_debug_build() and Input.is_action_just_pressed(&"restart"):
		respawn()
		return
	if global_position.y > fall_limit:
		fall_into_pit()
		return

	if dying:
		_dying(delta)
		return

	if frozen:
		velocity = Vector2.ZERO
		_update_sprite()
		return

	# Touching an enemy hurts. Their shots find us on their own.
	_check_contact()
	# A fatal touch has already started the death animation. Stop here, or
	# _update_sprite below swaps it straight back to idle.
	if dying:
		return

	if _hurt_timer > 0.0:
		_hurt(delta)
	elif hanging:
		_hang()
	elif climbing:
		_climb(delta)
	elif sliding:
		_slide(delta)
	elif dashing:
		_dash(delta)
	elif crouching:
		_crouch(delta)
	else:
		_walk(delta)

	_read_floor_surface()
	_apply_current(delta)
	_check_landing()
	_update_aim()
	_handle_firing(delta)
	_update_sprite()


# ---------------------------------------------------------------------------
# movement
# ---------------------------------------------------------------------------
func _walk(delta: float) -> void:
	var input_x := _input_x()
	if input_x != 0.0:
		facing = int(input_x)
	
	if Input.is_action_pressed("run"):
		# run if run key is pressed
		velocity.x = _steer_x(input_x * run_speed * 2, delta)
	else:
		# walk if run key is not pressed
		velocity.x = _steer_x(input_x * run_speed, delta)
	velocity.y = _fall_step(delta)

	# On the ground, holding down always means crouching, from the very first
	# frame -- unless you're standing on top of a ladder, where it climbs down.
	if is_on_floor() and Input.is_action_pressed(&"move_down"):
		if _try_grab_ladder():
			return
		_enter_crouch()
		_crouch(delta)
		return

	# The slide key works standing up, too.
	if _slide_buffer > 0.0 and is_on_floor() and _slide_cooldown <= 0.0:
		_start_slide(input_x)
		return
	# Off the ground, that same button is the air dash, once you've earned it.
	if _slide_buffer > 0.0 and not is_on_floor() and not _air_dash_used and has_ability(&"air_dash"):
		_start_dash(input_x)
		return

	if _jump_buffer > 0.0 and _coyote > 0.0:
		_jump()
	elif _jump_buffer > 0.0 and not is_on_floor() and _air_jumps_used < _air_jumps_allowed():
		_air_jump()

	# Variable jump height: letting go mid-rise trims what's left of it. Applied
	# once per jump -- doing it every frame would compound and kill the rise
	# almost instantly, making the jump_cut number meaningless.
	if velocity.y < 0.0 and not _jump_cut_used and not Input.is_action_pressed(&"jump"):
		velocity.y *= jump_cut
		_jump_cut_used = true

	if _try_grab_ladder():
		return

	# In the air, jumping into a hook or the underside of a one-way platform
	# latches on.
	if hang_enabled and not is_on_floor() and _try_hang(delta):
		return

	move_and_slide()


## Left/right as exactly -1, 0 or 1. A half-tilted stick reports something like
## 0.4, which used to walk at 40% speed and, worse, round `facing` down to 0 --
## leaving shots with no direction and slides going nowhere. Mega Man has one
## walking speed, so any tilt past the deadzone counts as a full press.
func _input_x() -> float:
	return signf(Input.get_axis(&"move_left", &"move_right"))


func _jump() -> void:
	velocity.y = jump_velocity
	_jump_buffer = 0.0
	_slide_buffer = 0.0
	_coyote = 0.0
	_jump_cut_used = false
	$SFX/SndJump.play()


# ---------------------------------------------------------------------------
# environment: water, currents, ice and springs
# ---------------------------------------------------------------------------
# Every hook below hands back exactly what the movement code did before unless
# the hero is in water, in a current, on ice, or on a spring.

## Water and current zones (src/hazards/) call these as the hero touches them
## and leaves them.
func add_environment_zone(zone: Area2D) -> void:
	if not _env_zones.has(zone):
		_env_zones.append(zone)


func remove_environment_zone(zone: Area2D) -> void:
	_env_zones.erase(zone)


## Gravity for one frame: the old `minf(velocity.y + gravity * delta, max_fall)`,
## made lighter and slower underwater.
func _fall_step(delta: float) -> float:
	return minf(velocity.y + _gravity_now() * delta, _max_fall_now())


func _gravity_now() -> float:
	return gravity * water_gravity_scale if in_water else gravity


func _max_fall_now() -> float:
	return minf(max_fall, water_max_fall) if in_water else max_fall


## Ground speed this frame, given the speed the input asks for. Anywhere but on
## ice that's simply `target`; on ice it gets there slowly, Mario style.
func _steer_x(target: float, delta: float) -> float:
	if floor_surface != SURFACE_ICE or not is_on_floor():
		return target
	var rate := ice_accel
	if target == 0.0 or (velocity.x != 0.0 and signf(target) != signf(velocity.x)):
		rate = ice_decel
	return move_toward(velocity.x, target, rate * delta)


## The hero's middle, which is what has to be underwater to swim.
func _env_point() -> Vector2:
	return global_position + Vector2(0.0, -STAND_SIZE.y * 0.5)


## Works out `in_water` from the zones being touched.
func _update_environment() -> void:
	in_water = false
	var point := _env_point()
	for zone in _env_zones.duplicate():
		if not is_instance_valid(zone) or not zone.is_inside_tree():
			_env_zones.erase(zone)
		elif zone.is_in_group(&"water_zones") and zone.call(&"contains_point", point):
			in_water = true


## The push of the current the hero is in: the one around their middle, or
## failing that the last one they touched.
func current_push() -> Vector2:
	var last := Vector2.ZERO
	var point := _env_point()
	for zone in _env_zones:
		if not is_instance_valid(zone) or not zone.is_in_group(&"current_zones"):
			continue
		if zone.call(&"contains_point", point):
			return zone.get(&"push")
		last = zone.get(&"push")
	return last


## A current carries the hero along on top of whatever they're doing. It's a
## separate move, so it never builds up in `velocity` and never changes a jump.
func _apply_current(delta: float) -> void:
	if climbing or hanging or _env_zones.is_empty():
		return
	var push := current_push()
	if push == Vector2.ZERO:
		return
	var input_x := _input_x()
	if input_x != 0.0 and push.x != 0.0 and signf(input_x) != signf(push.x):
		push.x = signf(push.x) * minf(absf(push.x), run_speed * current_walk_cap)
	# A current too weak to lift the hero off the ground doesn't.
	if push.y < 0.0 and is_on_floor() and -push.y < _max_fall_now():
		push.y = 0.0
	var hit := move_and_collide(push * delta)
	if hit:
		move_and_collide(hit.get_remainder().slide(hit.get_normal()))


## Reads the "surface" custom data of the tile under the hero's feet, from the
## TileMapLayer the floor collision came from.
func _read_floor_surface() -> void:
	floor_surface = 0
	if climbing or hanging or not is_on_floor():
		return
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().y > -0.5:
			continue
		var tiles := hit.get_collider() as TileMapLayer
		if tiles == null or tiles.tile_set == null:
			continue
		var layer := tiles.tile_set.get_custom_data_layer_by_name("surface")
		if layer < 0:
			continue
		# Under the middle first; standing on an edge, whichever foot is on a tile.
		var feet := global_position.y + 2.0
		for x in [global_position.x, global_position.x - 5.0, global_position.x + 5.0]:
			var data := tiles.get_cell_tile_data(tiles.local_to_map(tiles.to_local(Vector2(x, feet))))
			if data:
				floor_surface = int(data.get_custom_data_by_layer_id(layer))
				return


## A spring (src/hazards/spring.gd) throws the hero `height` pixels up --
## a little higher with jump held. Returns false if they can't be thrown now.
func bounce(height: float) -> bool:
	if dying or frozen or climbing or hanging:
		return false
	if Input.is_action_pressed(&"jump"):
		height *= 1.0 + spring_hold_bonus
	if (sliding or crouching) and _has_headroom():
		sliding = false
		crouching = false
		_set_shape(false)
	dashing = false
	# The speed that peaks `height` above here, stepped the way _fall_step steps
	# it (v -= g*dt, then move): v*v/2g alone comes up about v*dt/2 short.
	var g := _gravity_now()
	var half_step := g / Engine.physics_ticks_per_second * 0.5
	velocity.y = -(half_step + sqrt(half_step * half_step + 2.0 * g * maxf(height, 0.0)))
	# Letting go of jump doesn't cut a spring's throw short.
	_jump_cut_used = true
	_jump_buffer = 0.0
	_coyote = 0.0
	_reset_air_moves()
	return true


# ---------------------------------------------------------------------------
# earned abilities
# ---------------------------------------------------------------------------
func has_ability(id: StringName) -> bool:
	return _abilities.has(id)


## The hook being hung from, or null. A hook switch watches this to know when
## someone's weight is on it.
func hanging_from() -> Node:
	return _hang_hook if hanging else null


func _air_jumps_allowed() -> int:
	return air_jumps if has_ability(&"double_jump") else 0


## Anything the ground gives back: both air moves recharge on landing, on a
## ladder, and on a hook or ledge.
func _reset_air_moves() -> void:
	_air_jumps_used = 0
	_air_dash_used = false


func _air_jump() -> void:
	_air_jumps_used += 1
	velocity.y = double_jump_velocity
	_jump_buffer = 0.0
	_slide_buffer = 0.0
	_jump_cut_used = false


func _start_dash(dir_x: float) -> void:
	dashing = true
	_air_dash_used = true
	_dash_dir = int(dir_x) if dir_x != 0.0 else facing
	facing = _dash_dir
	_dash_timer = air_dash_time
	_slide_buffer = 0.0
	velocity = Vector2(air_dash_speed * _dash_dir, 0.0)


## A flat burst forward with gravity switched off, like Mega Man X's air dash.
## It ends on the timer, a wall, or the ground -- and you can jump or grab out
## of it, which is most of what makes dashing feel good.
func _dash(delta: float) -> void:
	_dash_timer -= delta
	velocity = Vector2(air_dash_speed * _dash_dir, 0.0)
	move_and_slide()

	if hang_enabled and _try_hang(delta):
		dashing = false
		return

	if _jump_buffer > 0.0 and (is_on_floor() or _air_jumps_used < _air_jumps_allowed()):
		dashing = false
		if is_on_floor():
			_jump()
		else:
			_air_jump()
		return

	if _dash_timer <= 0.0 or is_on_wall() or is_on_floor():
		dashing = false
		# Keep running speed on the way out rather than stopping dead.
		velocity.x = run_speed * _dash_dir


func _enter_crouch() -> void:
	if crouching:
		return
	crouching = true
	_set_shape(true)


## Crouched: slide-height hitbox, no walking, but you can still turn and shoot.
## Jump from here always slides, never jumps. A press made a moment too early
## (the tail of the previous slide, or its cooldown) waits in _slide_buffer
## until the slide can start, rather than being lost or turning into a jump.
func _crouch(delta: float) -> void:
	var input_x := _input_x()
	var holding := Input.is_action_pressed(&"move_down") and is_on_floor()
	if not holding and _has_headroom():
		crouching = false
		_set_shape(false)
		_walk(delta)
		return

	if input_x != 0.0:
		facing = int(input_x)
	velocity.x = _steer_x(0.0, delta)
	velocity.y = _fall_step(delta)

	if _slide_buffer > 0.0 and _slide_cooldown <= 0.0 and is_on_floor():
		_start_slide(input_x)
		return
	move_and_slide()


## Slides the way you're pushing, or the way you face if you aren't.
func _start_slide(dir_x: float) -> void:
	$SFX/SndSlide.play()
	sliding = true
	crouching = false
	_slide_dir = int(dir_x) if dir_x != 0.0 else facing
	facing = _slide_dir
	_slide_timer = slide_time
	_jump_buffer = 0.0
	_slide_buffer = 0.0
	_slide_hits.clear()
	_set_shape(true)


func _slide(delta: float) -> void:
	_slide_timer -= delta
	velocity.x = slide_speed * _slide_dir
	velocity.y = _fall_step(delta)
	move_and_slide()

	var cancelled := Input.is_action_just_pressed(&"jump") and not Input.is_action_pressed(&"move_down")
	var finished := _slide_timer <= 0.0 or is_on_wall() or not is_on_floor()
	if not (finished or cancelled):
		return

	# Still holding down on the ground: straight into a crouch, same low hitbox,
	# no standing-up frame in between, ready for the next slide.
	var crouch_next := not cancelled and is_on_floor() and Input.is_action_pressed(&"move_down")

	# Inside a 2-tile tunnel the slide keeps going until there's headroom again,
	# even if you're holding down -- stalling in a crouch in there is no fun.
	if not _has_headroom():
		_slide_timer = 0.05
		return

	sliding = false
	_slide_cooldown = slide_cooldown
	if crouch_next:
		crouching = true
		return
	_set_shape(false)
	if cancelled and is_on_floor():
		_jump()


## While climbing the player is moved directly rather than through
## move_and_slide, so he passes cleanly through the one-way ledge at the top of
## the ladder. The ladder itself defines how far up and down he can go.
func _climb(delta: float) -> void:
	if _ladder == null or not is_instance_valid(_ladder):
		climbing = false
		return

	# Jumping off a ladder is a real jump, and you keep your steering.
	if Input.is_action_just_pressed(&"jump"):
		climbing = false
		velocity = Vector2(_input_x() * run_speed, jump_velocity * ladder_jump_scale)
		_jump_cut_used = false
		# Consume the buffered press, or _walk would fire a second, full-strength
		# jump on the very next frame and override ladder_jump_scale.
		_jump_buffer = 0.0
		_slide_buffer = 0.0
		_coyote = 0.0
		return

	var top_y: float = _ladder.get_meta(&"top_y", global_position.y)
	var bottom_y: float = _ladder.get_meta(&"bottom_y", global_position.y)

	velocity = Vector2.ZERO
	global_position.y += Input.get_axis(&"move_up", &"move_down") * climb_speed * delta
	global_position.x = move_toward(global_position.x, _ladder.global_position.x, ladder_snap)

	if global_position.y <= top_y:
		# Reached the top: hop up and land on the ledge that sits there.
		global_position.y = top_y - 1.0
		climbing = false
		velocity.y = ladder_dismount_hop
	elif global_position.y >= bottom_y:
		# Reached the bottom: step off onto whatever is underneath.
		global_position.y = bottom_y
		climbing = false


func _try_grab_ladder() -> bool:
	if _ladder == null:
		return false
	var up := Input.is_action_pressed(&"move_up")
	var down := Input.is_action_pressed(&"move_down")
	if not (up or down):
		return false

	var top_y: float = _ladder.get_meta(&"top_y", global_position.y)
	var bottom_y: float = _ladder.get_meta(&"bottom_y", global_position.y)
	# Already standing on top of it -- up does nothing, down climbs back on.
	if up and global_position.y <= top_y + 2.0:
		return false
	# Standing at the foot of it -- down does nothing.
	if down and global_position.y >= bottom_y - 2.0:
		return false

	climbing = true
	dashing = false
	_reset_air_moves()
	velocity = Vector2.ZERO
	return true


# ---------------------------------------------------------------------------
# hanging (Darkwing Duck style)
# ---------------------------------------------------------------------------
## Looks for something to latch onto, and does it. Hooks catch you from any
## angle; a platform underside only catches you on the way up, so you don't
## snag on every ledge you drop past.
func _try_hang(delta: float) -> bool:
	if _regrab > 0.0:
		return false

	for area in hook_probe.get_overlapping_areas():
		if not _grab_blocked(area, area.global_position):
			_grab(area.global_position, INF, area)
			return true

	if velocity.y > 0.0:
		return false
	var found := _platform_above(delta)
	if found.is_empty() or _grab_blocked(null, found["anchor"]):
		return false
	_grab(found["anchor"], found["surface"], null)
	return true


## The underside of a one-way platform within reach above the head, as
## {anchor, surface}, or {} for nothing grabbable. The ray is stretched by this
## frame's rise so a fast jump can't skip straight past a platform.
func _platform_above(delta: float) -> Dictionary:
	var head := global_position + Vector2(0.0, -STAND_SIZE.y)
	var reach := grab_reach + absf(velocity.y) * delta
	var query := PhysicsRayQueryParameters2D.create(head, head + Vector2(0.0, -reach))
	query.collision_mask = 1        # world
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}

	var anchor := Vector2(global_position.x, hit["position"].y)
	var collider = hit["collider"]
	if collider is TileMapLayer:
		# Only tiles whose collision is one-way: solid ceilings aren't grabbable.
		var tiles := collider as TileMapLayer
		var cell := tiles.local_to_map(tiles.to_local(hit["position"] + Vector2(0.0, -1.0)))
		var data := tiles.get_cell_tile_data(cell)
		if data == null or not data.is_collision_polygon_one_way(0, 0):
			return {}
		var centre := tiles.to_global(tiles.map_to_local(cell))
		return {"anchor": anchor, "surface": centre.y - float(tiles.tile_set.tile_size.y) * 0.5}

	# The ledges ladders.gd builds on top of each ladder.
	if collider is Node and (collider as Node).is_in_group(&"grabbable"):
		return {"anchor": anchor, "surface": (collider as Node).get_meta(&"surface_y", anchor.y)}
	return {}


## Refuses the hook or platform you just let go of, for same_grab_delay.
func _grab_blocked(hook: Area2D, anchor: Vector2) -> bool:
	if _last_grab <= 0.0:
		return false
	if hook != null:
		return hook == _last_grab_hook
	return _last_grab_hook == null \
		and absf(anchor.y - _last_grab_anchor.y) < 4.0 \
		and absf(anchor.x - _last_grab_anchor.x) < 12.0


func _grab(anchor: Vector2, surface: float, hook: Area2D) -> void:
	$SFX/SndGrab.play()
	hanging = true
	sliding = false
	crouching = false
	climbing = false
	dashing = false
	# Grabbing hold counts as a fresh start in the air.
	_reset_air_moves()
	_hang_anchor = anchor
	_hang_surface = surface
	_hang_hook = hook
	velocity = Vector2.ZERO
	_set_shape(false)
	_snap_to_hang()


func _snap_to_hang() -> void:
	if _hang_hook and is_instance_valid(_hang_hook):
		# Hooks hold you centred under them; platforms let you hang where you hit.
		_hang_anchor = _hang_hook.global_position
		global_position.x = _hang_anchor.x
	global_position.y = _hang_anchor.y + hang_drop


func _hang() -> void:
	if _hang_hook and not is_instance_valid(_hang_hook):
		_release(false)
		return

	velocity = Vector2.ZERO
	var input_x := _input_x()
	if input_x != 0.0 and aim_mode == AimMode.STRAIGHT:
		facing = int(input_x)

	# Jump lets go and jumps; down just drops. Both start the regrab delay, so
	# you get clear of what you were holding.
	if Input.is_action_just_pressed(&"jump"):
		_release(true)
		return
	if Input.is_action_just_pressed(&"move_down"):
		_release(false)
		return
	# Up pulls you onto a platform you're hanging under -- the easy way up.
	if Input.is_action_pressed(&"move_up") and _hang_surface < INF:
		_climb_onto()
		return

	_snap_to_hang()


func _release(with_jump: bool) -> void:
	hanging = false
	_regrab = regrab_delay
	_last_grab = same_grab_delay
	_last_grab_anchor = _hang_anchor
	_last_grab_hook = _hang_hook
	_hang_hook = null
	_hang_surface = INF
	_jump_buffer = 0.0
	_jump_cut_used = false
	_reset_air_moves()
	# "hook_boost" turns letting go into a launch.
	var boosted := has_ability(&"hook_boost")
	var speed := run_speed * (hook_boost_speed if boosted else 1.0)
	var lift := jump_velocity * hang_jump_scale * (hook_boost_jump if boosted else 1.0)
	velocity.x = _input_x() * speed
	velocity.y = lift if with_jump else 0.0


## Pulls up onto the platform being hung from, and stands on it.
func _climb_onto() -> void:
	var surface := _hang_surface
	hanging = false
	_regrab = regrab_delay
	_last_grab = same_grab_delay
	_last_grab_anchor = _hang_anchor
	_last_grab_hook = null
	_hang_hook = null
	_hang_surface = INF
	# Feet land on the top edge; the platform is one-way, so it holds from here.
	global_position.y = surface
	velocity = Vector2.ZERO


# ---------------------------------------------------------------------------
# shooting
# ---------------------------------------------------------------------------
## The weapon currently equipped, or null if the array is empty.
func current_weapon() -> Weapon:
	if weapons.is_empty():
		return null
	return weapons[clampi(weapon_index, 0, weapons.size() - 1)]


## Q. Skips a special that's out of ammo: there's nothing to fire with it.
func next_weapon() -> void:
	var index := weapon_index
	for _i in weapons.size() - 1:
		index = wrapi(index + 1, 0, weapons.size())
		if not is_spent(index):
			select_weapon(index)
			return


## Equips the weapon in slot `index`. The pause menu uses this.
func select_weapon(index: int) -> void:
	if index < 0 or index >= weapons.size():
		return
	weapon_index = index
	_charging = false
	_fire_down = false
	_pending_shot = null
	_charge = 0.0
	$SFX/SndCharge.stop()
	weapon_changed.emit(weapon_index)


# ---------------------------------------------------------------------------
# weapon energy and pickups
# ---------------------------------------------------------------------------
func energy_of(index: int) -> int:
	return energy[index] if index >= 0 and index < energy.size() else 0


## True if the weapon in slot `index` has a bar that can run down.
func weapon_uses_energy(index: int) -> bool:
	return index >= 0 and index < weapons.size() and weapons[index] != null and weapons[index].uses_energy()


## True if the weapon in slot `index` hasn't enough energy left for one shot.
## The bomb costs 2, so a single unit left is as good as none.
func is_spent(index: int) -> bool:
	return weapon_uses_energy(index) and energy_of(index) < weapons[index].energy_cost


## The main gun, plus whatever special GameState says you're carrying, with
## the ammo it had left.
func _load_loadout() -> void:
	weapons = weapons.slice(0, 1)
	energy.clear()
	if weapons.is_empty():
		return
	energy.append(max_energy)
	var state := get_node_or_null(^"/root/GameState")
	if state and state.special() != null:
		weapons.append(state.special())
		energy.append(clampi(state.special_energy, 0, max_energy))
	weapon_index = MAIN
	for i in energy.size():
		energy_changed.emit(i, energy[i], max_energy)


## The special weapon carried, or null.
func special_weapon() -> Weapon:
	return weapons[SPECIAL] if weapons.size() > SPECIAL else null


## A canister was picked up. The same special you're holding gets `ammo` more;
## a different one replaces it, Darkwing Duck style, arriving with `ammo` and
## equipped straight away so you see what you got. Returns true if it changed
## anything.
func give_special(weapon: Weapon, ammo: int) -> bool:
	if weapon == null or weapons.is_empty():
		return false
	var held := special_weapon()
	if held != null and (held == weapon or (held.id != &"" and held.id == weapon.id)):
		if energy[SPECIAL] >= max_energy:
			return false
		energy[SPECIAL] = mini(energy[SPECIAL] + ammo, max_energy)
	else:
		if held == null:
			weapons.append(weapon)
			energy.append(0)
		else:
			weapons[SPECIAL] = weapon
		energy[SPECIAL] = mini(ammo, max_energy)
		select_weapon(SPECIAL)
	energy_changed.emit(SPECIAL, energy[SPECIAL], max_energy)
	_sync_special()
	return true


## Keeps GameState's copy of the special and its ammo current.
func _sync_special() -> void:
	var state := get_node_or_null(^"/root/GameState")
	if state:
		state.set_special(special_weapon(), energy_of(SPECIAL))


## Health back, up to the bar's size. Returns how much actually went in.
func heal(amount: int) -> int:
	if dying or amount <= 0:
		return 0
	var before := health
	health = mini(health + amount, max_health)
	if health != before:
		health_changed.emit(health, max_health)
	return health - before


## Weapon energy from a pickup. Goes into the equipped weapon if it has a bar
## that isn't full; otherwise into whichever weapon is emptiest. Returns how
## much was used -- nothing when every bar is already full.
func restore_energy(amount: int) -> int:
	var target := weapon_index
	if not weapon_uses_energy(target) or energy_of(target) >= max_energy:
		target = -1
		for i in weapons.size():
			if weapon_uses_energy(i) and energy_of(i) < max_energy \
					and (target == -1 or energy_of(i) < energy_of(target)):
				target = i
	if target == -1 or amount <= 0:
		return 0
	var before := energy[target]
	energy[target] = mini(before + amount, max_energy)
	energy_changed.emit(target, energy[target], max_energy)
	_sync_special()
	return energy[target] - before


## A menu was closed with a click, which is also the fire button: whatever the
## button does until it's let go isn't a shot.
func ignore_fire_until_released() -> void:
	_swallow_fire = true
	_fire_down = false
	_charging = false
	_charge = 0.0


func _handle_firing(delta: float) -> void:
	if Input.is_action_just_pressed(&"weapon_next"):
		next_weapon()
	if _swallow_fire:
		if Input.is_action_pressed(&"fire"):
			return
		_swallow_fire = false

	var weapon := current_weapon()
	if weapon == null:
		return

	# A pending shot whose release animation can no longer play (jumped, got
	# hurt...) leaves right away instead of being lost.
	if _pending_shot and not _can_play_attack_anim():
		_fire(_pending_shot)
		_pending_shot = null

	# Nothing fires on press: the shot leaves on release, after atk_release ends
	# (or immediately when that animation can't play).
	if Input.is_action_just_pressed(&"fire"):
		$SFX/SndCharge.stop()
		_fire_down = true
		_pending_shot = null
		_charging = weapon.can_charge()
		_charge = 0.0
	elif _fire_down and Input.is_action_pressed(&"fire"):
		if _charging:
			_charge += delta * charge_rate
			if $SFX/SndCharge.playing == false and _charge > 0.5:
				$SFX/SndCharge.play()
	elif _fire_down:
		$SFX/SndCharge.stop()
		var tier := weapon.tier_for(_charge) if _charging else weapon
		_fire_down = false
		_charging = false
		_charge = 0.0
		if _can_play_attack_anim():
			_pending_shot = tier
		else:
			_fire(tier)


func _fire(weapon: Weapon) -> void:
	if _fire_cooldown > 0.0 or weapon.projectile == null:
		return

	# Drop shots that already hit something, then apply the on-screen limit.
	# Each charge tier has its own limit, so the buster shot that pressing fire
	# always lets off doesn't use up the charged shot's single slot.
	var alive: Array[Node] = []
	var same_tier := 0
	for s in _shots:
		if is_instance_valid(s):
			alive.append(s)
			if s.get_meta(&"weapon", null) == weapon:
				same_tier += 1
	_shots = alive
	if same_tier >= weapon.max_active:
		return

	# Out of energy: back to the main gun, which fires instead, so a press is
	# never wasted. The cost is the tier actually fired, so a charged shot can
	# cost more than a tap.
	var ran_out := false
	if weapon.energy_cost > 0:
		if energy_of(weapon_index) < weapon.energy_cost:
			if weapon_index == MAIN or weapons.is_empty():
				return
			select_weapon(MAIN)
			_fire(weapons[MAIN])
			return
		energy[weapon_index] -= weapon.energy_cost
		energy_changed.emit(weapon_index, energy[weapon_index], max_energy)
		_sync_special()
		# That was the last shot: switch now, so the next press fires the main
		# gun instead of nothing.
		ran_out = weapon_index != MAIN and is_spent(weapon_index)

	# Fired along the aim. launch_angle tilts it upward on whichever side you're
	# aiming, so the bomb still lobs.
	var side := signf(aim_dir.x) if absf(aim_dir.x) > 0.05 else float(facing)
	var base := aim_dir.rotated(deg_to_rad(-weapon.launch_angle * side))
	var spread := deg_to_rad(weapon.spread_degrees)
	var count := maxi(weapon.shot_count, 1)

	for i in count:
		var offset := 0.0 if count == 1 else (float(i) / float(count - 1)) - 0.5
		var shot := weapon.projectile.instantiate()
		shot.damage = weapon.damage
		shot.speed = weapon.speed
		shot.set_meta(&"weapon", weapon)
		get_parent().add_child(shot)
		shot.launch(muzzle.global_position, base.rotated(offset * spread), self)
		_shots.append(shot)

	_fire_cooldown = weapon.cooldown
	if ran_out:
		select_weapon(MAIN)


# ---------------------------------------------------------------------------
# aiming
# ---------------------------------------------------------------------------
## Works out `aim_dir`, turns the hero to face it, and places the muzzle and
## reticle. Straight mode is classic Mega Man; mouse and stick aim freely.
func _update_aim() -> void:
	var shoulder := global_position + _shoulder()

	var stick := Vector2.ZERO
	if stick_aim:
		stick = Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down")
	if stick != Vector2.ZERO:
		if aim_mode != AimMode.STICK:
			_set_aim_mode(AimMode.STICK)
		aim_dir = stick.normalized()
		reticle.global_position = (shoulder + aim_dir * stick_reticle_distance).round()
	elif aim_mode == AimMode.STICK:
		# Let go of the stick: back to shooting straight ahead.
		_set_aim_mode(AimMode.STRAIGHT)

	if aim_mode == AimMode.MOUSE:
		var to_mouse := get_global_mouse_position() - shoulder
		if to_mouse.length() > 4.0:
			aim_dir = to_mouse.normalized()
	elif aim_mode == AimMode.STRAIGHT:
		aim_dir = Vector2(facing, 0.0)

	# Free aim turns the hero to face it -- you can back away while shooting
	# forward. Aiming straight up or down leaves you facing as you were.
	if aim_mode != AimMode.STRAIGHT and absf(aim_dir.x) > 0.05:
		facing = 1 if aim_dir.x > 0.0 else -1

	muzzle.position = _shoulder() + aim_dir * _muzzle_offset.x


func _set_aim_mode(mode: AimMode) -> void:
	aim_mode = mode
	_mouse_travel = 0.0
	# The reticle stands in for the OS cursor while the mouse is aiming.
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if mode == AimMode.MOUSE else Input.MOUSE_MODE_VISIBLE
	reticle.set(&"follow_mouse", mode == AimMode.MOUSE)
	reticle.visible = mode != AimMode.STRAIGHT


## Where shots come from, before being pushed out along the aim.
func _shoulder() -> Vector2:
	return Vector2(0.0, LOW_SHOULDER_Y if (sliding or crouching) else _muzzle_offset.y)


# ---------------------------------------------------------------------------
# damage
# ---------------------------------------------------------------------------
## Called by enemy shots, blasts, and _check_contact. Returns false when the hit
## was ignored (i-frames, mid-transition), so enemy shots fly on through you
## instead of vanishing, as in Mega Man.
func take_damage(amount: int, from: Node = null) -> bool:
	# Sliding is invincible -- shots pass straight through.
	if _invuln > 0.0 or _respawn_grace > 0.0 or _hurt_timer > 0.0 or frozen or dying or sliding:
		return false

	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	if health <= 0:
		_die()
		return true

	$SFX/SndDamage.play()
	_hurt_timer = hurt_time
	_invuln = invuln_time
	climbing = false
	dashing = false
	# Getting hit shakes you off a hook or platform.
	if hanging:
		_release(false)
	# Standing up inside a 2-tile tunnel would wedge the hero into the ceiling,
	# so a hit while low only stands you up where there's room. Otherwise the
	# slide or crouch simply carries on once the stun wears off.
	if (sliding or crouching) and _has_headroom():
		sliding = false
		crouching = false
		_set_shape(false)

	var away := -facing
	if from is Node2D:
		away = int(signf(global_position.x - (from as Node2D).global_position.x))
		if away == 0:
			away = -facing
	velocity = Vector2(away * knockback, -60.0)
	return true


## Knocked back and not steering, until the stun runs out.
func _hurt(delta: float) -> void:
	_hurt_timer -= delta
	velocity.y = _fall_step(delta)
	velocity.x = move_toward(velocity.x, 0.0, 240.0 * delta)
	move_and_slide()


## Drops everything and plays the death animation. respawn() runs when it ends
## -- see _on_animated_sprite_animation_finished.
func _die() -> void:
	dying = true
	if hanging:
		_release(false)
	climbing = false
	dashing = false
	if (sliding or crouching) and _has_headroom():
		sliding = false
		crouching = false
		_set_shape(false)
	_hurt_timer = 0.0
	_invuln = 0.0
	_charging = false
	_fire_down = false
	_pending_shot = null
	_charge = 0.0
	$SFX/SndCharge.stop()
	$SFX/SndDie.play()
	velocity.x = 0.0
	anim_spr.visible = true
	anim_spr.modulate = Color.WHITE
	anim_spr.play(&"die")


## Spikes and the like: instant death, Mega Man style -- unless you're still
## flashing from a hit, which is the one thing that gets you across spikes.
## Returns true if it killed.
func kill() -> bool:
	if _invuln > 0.0 or _respawn_grace > 0.0 or frozen or dying:
		return false
	health = 0
	health_changed.emit(health, max_health)
	_die()
	return true


## Fell out of the level. No death animation to watch down there, so the life
## is spent straight away.
func fall_into_pit() -> void:
	if dying:
		return
	health = 0
	health_changed.emit(health, max_health)
	_die()
	# Stopped, so the unseen animation doesn't finish and settle the death twice.
	anim_spr.stop()
	anim_spr.visible = false
	_finish_death()


## The death has played out. The level decides what that costs -- a life and a
## reset, or game over -- and a level-less test scene just respawns.
func _finish_death() -> void:
	var level := get_tree().get_first_node_in_group(&"level") if is_inside_tree() else null
	if level and level.has_method(&"on_player_died"):
		level.call(&"on_player_died", self)
	else:
		respawn()


## Still falls if killed in mid-air, but takes no input.
func _dying(delta: float) -> void:
	velocity.y = _fall_step(delta)
	move_and_slide()


## Checked every frame rather than on body_entered: that signal only fires on
## the first touch, so an enemy you were still standing inside when the i-frames
## ran out could never hurt you again.
func _check_contact() -> void:
	if sliding:
		_slide_attack()
		return
	if _invuln > 0.0 or _hurt_timer > 0.0:
		return
	for body in hurtbox.get_overlapping_bodies():
		if not body.has_method(&"get_contact_damage"):
			continue
		var amount: int = body.get_contact_damage()
		if amount > 0 and take_damage(amount, body as Node2D):
			return



## The slide is an attack: every enemy it touches takes a fully charged shot's
## damage, once per slide -- slide again to hit the same one again. Whatever's
## still alive and touching you when the slide ends hurts you as usual.
func _slide_attack() -> void:
	for body in hurtbox.get_overlapping_bodies():
		if body in _slide_hits or not body.has_method(&"take_damage"):
			continue
		_slide_hits.append(body)
		body.take_damage(_slide_damage(), self)


## A fully charged shot: the top tier of the first weapon, the pulse gun. Read
## from the weapon so it follows any change to pulse_full.tres.
func _slide_damage() -> int:
	if weapons.is_empty():
		return 1
	var tier: Weapon = weapons[0]
	while tier.charged != null:
		tier = tier.charged
	return tier.damage


# ---------------------------------------------------------------------------
# housekeeping
# ---------------------------------------------------------------------------
func _check_landing() -> void:
	var on_floor := is_on_floor()
	if not _floor_state_initialized:
		_floor_state_initialized = true
	else:
		if on_floor and not _was_on_floor:
			$SFX/SndLand.play()
	_was_on_floor = on_floor


## Checkpoints call this. Death, pits and R all bring you back here from now on.
func set_checkpoint(point: Vector2) -> void:
	_spawn_point = point


# ---------------------------------------------------------------------------
# upgrades
# ---------------------------------------------------------------------------
## Writes every earned upgrade onto the hero, starting from the values the scene
## was saved with. Rebuilding from those each time means upgrades can't stack up
## on top of themselves when this runs twice.
func apply_upgrades() -> void:
	var state := get_node_or_null(^"/root/GameState")
	if state == null:
		return
	var was_full := health >= max_health
	for property in _base_properties:
		set(property, _base_properties[property])
	_abilities.clear()

	for upgrade in state.unlocked_upgrades():
		for ability in upgrade.abilities:
			if not _abilities.has(ability):
				_abilities.append(ability)
		for property in upgrade.player_properties:
			if not _base_properties.has(property):
				if not (property in self):
					push_warning("Upgrade %s sets unknown property '%s'." % [upgrade.id, property])
					continue
				# Remember what the scene shipped with, to rebuild from later.
				_base_properties[property] = get(property)
			set(property, upgrade.player_properties[property])

	# A bigger health bar is no use if it arrives empty.
	health = max_health if was_full else mini(health, max_health)
	health_changed.emit(health, max_health)


func _on_upgrade_unlocked(_upgrade: Upgrade) -> void:
	apply_upgrades()


func respawn() -> void:
	global_position = _spawn_point
	velocity = Vector2.ZERO
	health = max_health
	health_changed.emit(health, max_health)
	sliding = false
	crouching = false
	climbing = false
	hanging = false
	dashing = false
	frozen = false
	dying = false
	_reset_air_moves()
	_hang_hook = null
	_hang_surface = INF
	_jump_buffer = 0.0
	_slide_buffer = 0.0
	_regrab = 0.0
	_last_grab = 0.0
	_charging = false
	_fire_down = false
	_pending_shot = null
	_charge = 0.0
	_hurt_timer = 0.0
	_invuln = 0.0
	_respawn_grace = 0.1
	_set_shape(false)
	anim_spr.visible = true
	anim_spr.play(&"idle")
	respawned.emit()


func _tick_timers(delta: float) -> void:
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_slide_cooldown = maxf(0.0, _slide_cooldown - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_slide_buffer = maxf(0.0, _slide_buffer - delta)
	_regrab = maxf(0.0, _regrab - delta)
	_last_grab = maxf(0.0, _last_grab - delta)
	# Climbing and hanging don't call move_and_slide, so is_on_floor() stays stuck
	# on whatever it was beforehand -- don't trust it in either state. Left as is,
	# a hang begun from the ground would keep refreshing coyote time and hand you
	# a free mid-air jump the moment you dropped off.
	var grounded := is_on_floor() and not climbing and not hanging
	if grounded:
		_coyote = coyote_time
		_reset_air_moves()
	else:
		_coyote = maxf(0.0, _coyote - delta)

	if Input.is_action_just_pressed(&"jump"):
		var down := Input.is_action_pressed(&"move_down")
		if down and (grounded or sliding or crouching):
			# Down + jump on the ground is a slide and only a slide -- it never
			# queues a jump, which is what used to make chained slides hop.
			_slide_buffer = slide_buffer
		else:
			_jump_buffer = jump_buffer
			# Down + jump in the air: a coyote jump if one's still allowed,
			# otherwise a slide the moment you land.
			if down:
				_slide_buffer = slide_buffer
	if Input.is_action_just_pressed(&"slide"):
		_slide_buffer = slide_buffer

	_respawn_grace = maxf(0.0, _respawn_grace - delta)
	if _invuln > 0.0:
		_invuln -= delta
		# flicker while you can't be hit
		anim_spr.visible = fmod(_invuln, 0.12) < 0.06
		if _invuln <= 0.0:
			anim_spr.visible = true


## True when there's room to stand up where we are.
func _has_headroom() -> bool:
	# The box stops 1px above the feet. Reaching all the way down, it touched the
	# floor you were standing on whenever you sat exactly on it, and read that as
	# a ceiling -- leaving you stuck crouched or sliding with nothing overhead.
	var box := RectangleShape2D.new()
	box.size = STAND_SIZE - Vector2(1.0, 1.0)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = box
	query.transform = Transform2D(0.0, global_position + Vector2(0.0, -(STAND_SIZE.y + 1.0) * 0.5))
	query.collision_mask = 1        # world
	query.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


## Deferred because the physics server refuses shape changes while it is
## resolving collisions, which is where some of these calls come from.
func _set_shape(is_sliding: bool) -> void:
	stand_shape.set_deferred(&"disabled", is_sliding)
	slide_shape.set_deferred(&"disabled", not is_sliding)
	# The hurtbox ducks too, so things passing overhead miss a slide or crouch.
	if _hurt_low:
		hurt_shape.set_deferred(&"shape", _hurt_low if is_sliding else _hurt_stand)
		hurt_shape.set_deferred(&"position", Vector2(hurt_shape.position.x, _hurt_low_y if is_sliding else _hurt_stand_y))


## A low hurtbox for slides and crouches: the standing hurtbox cut down to the
## slide box's height, keeping the same inset from the body box it has standing.
func _build_low_hurtbox() -> void:
	_hurt_stand = hurt_shape.shape
	_hurt_stand_y = hurt_shape.position.y
	var stand_rect := _hurt_stand as RectangleShape2D
	var body_stand := stand_shape.shape as RectangleShape2D
	var body_low := slide_shape.shape as RectangleShape2D
	if stand_rect == null or body_stand == null or body_low == null:
		return
	var inset := body_stand.size.y - stand_rect.size.y
	_hurt_low = RectangleShape2D.new()
	_hurt_low.size = Vector2(stand_rect.size.x, maxf(body_low.size.y - inset, 2.0))
	# Same offset from the body box's centre as when standing.
	_hurt_low_y = slide_shape.position.y + (_hurt_stand_y - stand_shape.position.y)


func _update_sprite() -> void:
	# Dashing shares the slide's low frame for now -- there's no dash art yet.
	if _hurt_timer > 0.0:
		_animate_once(&"hurt")
	elif sliding or dashing:
		_animate(&"slide")
	elif crouching:
		_animate_once(&"duck")
	elif climbing:
		if Input.is_action_pressed("move_down") or Input.is_action_pressed("move_up"):
			_animate(&"climb")
		else:
			_animate(&"climb_idle")
	elif hanging:
		if _pending_shot:
			# Release cancels atk_ready / atk_charge.
			_animate_once(&"atk_release")
		elif _fire_down:
			# atk_ready hands over to atk_charge when it finishes.
			if anim_spr.animation != &"atk_ready" and anim_spr.animation != &"atk_charge":
				anim_spr.play(&"atk_ready")
		else:
			_animate_once(&"hang")
	elif velocity.y < 0:
		_animate(&"jump")
	elif velocity.y > 0:
		# jump-to-fall hands over to the falling loop when it ends -- see
		# _on_animated_sprite_animation_finished.
		if anim_spr.animation != &"fall":
			_animate_once(&"jump-to-fall")
	else:
		var input_x := _input_x()
		if input_x == 0.0:
			if _pending_shot:
				# Release cancels atk_ready / atk_charge.
				_animate_once(&"atk_release")
			elif _fire_down:
				# atk_ready hands over to atk_charge when it finishes.
				if anim_spr.animation != &"atk_ready" and anim_spr.animation != &"atk_charge":
					anim_spr.play(&"atk_ready")
			else:
				_animate(&"idle")
		else:
			# Walking against the way you're aiming plays the cycle in reverse,
			# so backing away from a fight reads as backing away.
			var cycle: StringName = &"run" if Input.is_action_pressed(&"run") else &"walk"
			if int(input_x) == facing:
				anim_spr.play(cycle)
			else:
				anim_spr.play_backwards(cycle)
	anim_spr.flip_h = (_slide_dir if sliding else facing) < 0

	# Charging flashes the hero brighter as each tier is reached.
	var tint := Color.WHITE
	var weapon := current_weapon()
	if _charging and weapon:
		var tier := weapon.tier_for(_charge)
		if tier != weapon:
			# alternate with white so it visibly pulses
			var flash := int(Time.get_ticks_msec() / 60.0) % 2 == 0
			var top := FULL_CHARGE_TINT if tier.charged == null else MID_CHARGE_TINT
			tint = top if flash else Color.WHITE
	anim_spr.modulate = tint
	
	
	

## True in the plain standing state, the only one with attack animations.
func _can_play_attack_anim() -> bool:
	return not (frozen or hanging or climbing or sliding or dashing or crouching) \
		and _hurt_timer <= 0.0 and velocity.y == 0.0 and _input_x() == 0.0


## A looping animation. Safe to call every frame: play() only restarts an
## animation that has run to its end, which a looping one never does.
##
## Setting `anim_spr.animation` instead would NOT start playback. That's what
## used to freeze the duck on its first frame: the sprite was only ever playing
## if you happened to be walking at the time, since walk and run were the only
## states that called play().
func _animate(cycle: StringName) -> void:
	anim_spr.play(cycle)


## A one-shot animation -- duck, and the jump-to-fall hand-off. Started only when
## it isn't already the current one, so it plays through once and holds its last
## frame rather than restarting every frame.
func _animate_once(cycle: StringName) -> void:
	if anim_spr.animation != cycle:
		anim_spr.play(cycle)


## SIGNALS
func _on_animated_sprite_animation_changed() -> void:
	pass # Replace with function body.

func _on_animated_sprite_animation_finished() -> void:
	# when the "jump-to-fall" animation finishes,
	# swtich to fall animation
	#print("time to fall!")
	if anim_spr.animation == "die":
		if dying:
			_finish_death()
		return
	if anim_spr.animation == "jump-to-fall":
		anim_spr.play("fall")
	if anim_spr.animation == "atk_ready" and _fire_down:
		_animate("atk_charge")
	elif anim_spr.animation == "atk_release":
		if _pending_shot:
			_fire(_pending_shot)
			_pending_shot = null
		_animate("idle")

func _on_animated_sprite_animation_looped() -> void:
	pass # Replace with function body.

func _on_animated_sprite_frame_changed() -> void:
	pass # Replace with function body.

func _on_animated_sprite_sprite_frames_changed() -> void:
	pass # Replace with function body.
