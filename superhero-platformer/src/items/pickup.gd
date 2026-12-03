@tool
class_name Pickup
extends Area2D
## Health and weapon energy capsules, 1-ups and energy tanks -- the things
## enemies drop and levels leave lying around, as in Mega Man.
##
## Placed in a level, a pickup sits there until taken. Dropped by an enemy, it
## falls to the floor, then blinks and vanishes after `lifetime` seconds, so you
## have to decide whether it's worth going back for.
##
## Placeholder art drawn in _draw, like the rest of the greybox.

signal collected(kind: Kind)

## SPECIAL is a weapon canister, Darkwing Duck style: it hands over `special`
## with `special_ammo` units of ammo. Holding the same special tops it up;
## holding a different one swaps it out. Canisters are placed, never dropped.
enum Kind { HEALTH_SMALL, HEALTH_LARGE, ENERGY_SMALL, ENERGY_LARGE, EXTRA_LIFE, TANK, SPECIAL }

const TRIGGER_LAYER := 64     # physics layer 7, "trigger"
const PLAYER_LAYER := 2
const WORLD_LAYER := 1
const GRAVITY := 900.0
const MAX_FALL := 360.0
## Units restored by each capsule, out of a 28-unit bar.
const SMALL_AMOUNT := 2
const LARGE_AMOUNT := 10
## The last stretch of a dropped pickup's life, spent blinking.
const BLINK_TIME := 1.5

## What an enemy drops, and how often, when it drops anything at all. Roughly
## Mega Man's spread: small capsules are common, 1-ups are rare, and tanks are
## only ever placed by hand.
const DROP_WEIGHTS := {
	Kind.HEALTH_SMALL: 40,
	Kind.ENERGY_SMALL: 30,
	Kind.HEALTH_LARGE: 12,
	Kind.ENERGY_LARGE: 12,
	Kind.EXTRA_LIFE: 3,
}

const PICKUP_SOUND := preload("res://assets/8Bit-Sounds/SFX - Player/Item Pickup.mp3")
const BIG_SOUND := preload("res://assets/8Bit-Sounds/SFX - Environment/Repair Kit.mp3")

@export var kind := Kind.HEALTH_SMALL:
	set(value):
		kind = value
		queue_redraw()
## Fall until it lands. On for drops; placed pickups usually float where put.
@export var falls := false
## Seconds before it vanishes. 0 keeps it until it's taken.
@export var lifetime := 0.0

@export_group("Special weapon canister")
## The weapon a SPECIAL canister holds: a .tres from src/weapons/.
@export var special: Weapon:
	set(value):
		special = value
		queue_redraw()
## Ammo it comes with, out of the hero's 28-unit bar.
@export_range(1, 28) var special_ammo := 28

var _velocity := 0.0
var _age := 0.0
var _taken := false


## Picks what an enemy drops: a Kind, or -1 for nothing. `chance` is how likely
## a drop is at all.
static func roll_drop(chance: float, rng: RandomNumberGenerator = null) -> int:
	var roll := rng.randf() if rng else randf()
	if roll >= chance:
		return -1
	var total := 0
	for weight in DROP_WEIGHTS.values():
		total += weight
	var pick := (rng.randi_range(0, total - 1) if rng else randi_range(0, total - 1))
	for k in DROP_WEIGHTS:
		pick -= DROP_WEIGHTS[k]
		if pick < 0:
			return k
	return -1


## A pickup that drops from `where`, falls, and times out.
static func make_drop(drop_kind: int, where: Vector2) -> Pickup:
	var scene: PackedScene = load("res://src/items/pickup.tscn")
	var item := scene.instantiate() as Pickup
	item.kind = drop_kind
	item.falls = true
	item.lifetime = 5.0
	item.position = where
	return item


func _ready() -> void:
	collision_layer = TRIGGER_LAYER
	collision_mask = PLAYER_LAYER
	monitorable = false
	if Engine.is_editor_hint():
		return
	add_to_group(&"pickups")
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or _taken:
		return
	if falls:
		_fall(delta)
	if lifetime > 0.0:
		_age += delta
		if _age >= lifetime:
			queue_free()
			return
		visible = _age < lifetime - BLINK_TIME or int(_age * 15.0) % 2 == 0
	# Something standing in it already when it lands still gets it.
	for body in get_overlapping_bodies():
		_on_body_entered(body)


func _fall(delta: float) -> void:
	_velocity = minf(_velocity + GRAVITY * delta, MAX_FALL)
	var step := _velocity * delta
	var query := PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0.0, step + 1.0))
	query.collision_mask = WORLD_LAYER
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position.y += step
	else:
		global_position.y = hit["position"].y
		_velocity = 0.0
		falls = false


func _on_body_entered(body: Node) -> void:
	if _taken or not body.is_in_group(&"player") or body.get(&"dying"):
		return
	_taken = true
	apply_to(body)
	collected.emit(kind)
	queue_free()


## Gives the hero whatever this is. Public so tests and scripts can hand one out.
func apply_to(hero: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var state := tree.root.get_node_or_null(^"GameState") if tree else null
	var sound: AudioStream = PICKUP_SOUND
	match kind:
		Kind.HEALTH_SMALL:
			hero.call(&"heal", SMALL_AMOUNT)
		Kind.HEALTH_LARGE:
			hero.call(&"heal", LARGE_AMOUNT)
			sound = BIG_SOUND
		Kind.ENERGY_SMALL:
			hero.call(&"restore_energy", SMALL_AMOUNT)
		Kind.ENERGY_LARGE:
			hero.call(&"restore_energy", LARGE_AMOUNT)
			sound = BIG_SOUND
		Kind.EXTRA_LIFE:
			if state:
				state.add_life()
			sound = BIG_SOUND
		Kind.TANK:
			if state:
				state.add_tank()
			sound = BIG_SOUND
		Kind.SPECIAL:
			hero.call(&"give_special", special, special_ammo)
			sound = BIG_SOUND
	_play(sound)


## Played from the level, since this node is about to be freed.
func _play(stream: AudioStream) -> void:
	var host := get_parent()
	if host == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.finished.connect(player.queue_free)
	host.add_child(player)
	player.play()


func _draw() -> void:
	match kind:
		Kind.HEALTH_SMALL:
			_capsule(Vector2(6, 5), Color(1.0, 0.45, 0.5), Color(1.0, 0.85, 0.85))
		Kind.HEALTH_LARGE:
			_capsule(Vector2(10, 9), Color(1.0, 0.45, 0.5), Color(1.0, 0.85, 0.85))
		Kind.ENERGY_SMALL:
			_capsule(Vector2(6, 5), Color(0.35, 0.75, 1.0), Color(1.0, 0.9, 0.45))
		Kind.ENERGY_LARGE:
			_capsule(Vector2(10, 9), Color(0.35, 0.75, 1.0), Color(1.0, 0.9, 0.45))
		Kind.EXTRA_LIFE:
			# a little head in the hero's colours
			draw_circle(Vector2(0, -6), 5.0, Color(0.35, 0.45, 1.0))
			draw_rect(Rect2(-3, -7, 6, 3), Color(0.9, 0.95, 1.0), true)
			draw_rect(Rect2(-1, -6, 1, 1), Color(0.1, 0.1, 0.2), true)
			draw_rect(Rect2(1, -6, 1, 1), Color(0.1, 0.1, 0.2), true)
		Kind.SPECIAL:
			# a gas canister in the weapon's colour, with its initial on the band
			var tint := special.bar_color if special else Color(0.8, 0.8, 0.8)
			draw_rect(Rect2(-5, -15, 10, 15), Color(0.08, 0.08, 0.14), true)
			draw_rect(Rect2(-4, -14, 8, 13), tint, true)
			draw_rect(Rect2(-2, -17, 4, 3), Color(0.75, 0.78, 0.85), true)
			draw_rect(Rect2(-4, -9, 8, 5), Color(0.1, 0.1, 0.18), true)
			if special:
				draw_string(ThemeDB.fallback_font, Vector2(-3, -4.5), special.display_name.substr(0, 1),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color.WHITE)
		Kind.TANK:
			draw_rect(Rect2(-6, -13, 12, 13), Color(0.1, 0.12, 0.2), true)
			draw_rect(Rect2(-5, -12, 10, 11), Color(0.35, 0.75, 1.0), true)
			draw_rect(Rect2(-1, -10, 2, 7), Color.WHITE, true)
			draw_rect(Rect2(-3, -8, 6, 2), Color.WHITE, true)


## A two-tone capsule sitting on its origin.
func _capsule(size: Vector2, body: Color, cap: Color) -> void:
	var rect := Rect2(-size.x * 0.5, -size.y, size.x, size.y)
	draw_rect(rect.grow(1.0), Color(0.08, 0.08, 0.14), true)
	draw_rect(rect, body, true)
	draw_rect(Rect2(rect.position, Vector2(size.x, size.y * 0.4)), cap, true)
