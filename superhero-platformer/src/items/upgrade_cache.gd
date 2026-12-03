@tool
class_name UpgradeCache
extends Area2D
## A hidden reward: an upgrade, a letter of the word, or both. Touch it to take
## it. This is the exploration half of docs/three-paths.md §4 -- Mega Man's heart
## tanks -- kept apart from civilians, so saving people never makes you
## stronger and the hero path never becomes the optimal one.
##
## Taken once, gone for good: a cache whose upgrade and letter you already have
## doesn't appear again. Hide them off the critical path, and give each branch of
## the stage graph a comparable share.

signal taken(cache: UpgradeCache)

const TRIGGER_LAYER := 64     # physics layer 7, "trigger"
const PLAYER_LAYER := 2

## What it gives. Leave empty for a letter-only cache.
@export var upgrade: Upgrade:
	set(value):
		upgrade = value
		queue_redraw()
## One letter of GameState.WORD. Leave empty for an upgrade-only cache.
@export var letter := "":
	set(value):
		letter = value.substr(0, 1).to_upper()
		queue_redraw()

var _bob := 0.0
var _taken := false


func _ready() -> void:
	collision_layer = TRIGGER_LAYER
	collision_mask = PLAYER_LAYER
	monitorable = false
	if Engine.is_editor_hint():
		return
	add_to_group(&"caches")
	if not has_anything_left():
		queue_free()
		return
	body_entered.connect(_on_body_entered)


## False once everything in it is already yours.
func has_anything_left() -> bool:
	var state := get_node_or_null(^"/root/GameState")
	if state == null:
		return upgrade != null or letter != ""
	var new_upgrade: bool = upgrade != null and not state.has_upgrade(upgrade.id)
	var new_letter: bool = letter != "" and not state.letters.has(letter)
	return new_upgrade or new_letter


func _process(delta: float) -> void:
	_bob += delta
	queue_redraw()


func _on_body_entered(body: Node) -> void:
	if _taken or not body.is_in_group(&"player"):
		return
	take()


## Hands everything over. The HUD announces it from GameState's signals.
func take() -> void:
	if _taken:
		return
	_taken = true
	var state := get_node_or_null(^"/root/GameState")
	if state:
		if letter != "":
			state.collect_letter(letter)
		if upgrade:
			state.unlock(upgrade)
	var snd := get_node_or_null(^"SndTake") as AudioStreamPlayer2D
	if snd:
		# Outlive the cache by handing the sound to the level.
		remove_child(snd)
		get_parent().add_child(snd)
		snd.global_position = global_position
		snd.finished.connect(snd.queue_free)
		snd.play()
	taken.emit(self)
	queue_free()


func _draw() -> void:
	# A glinting crate: gold for an upgrade, white for a letter.
	var y := sin(_bob * 3.0) * 1.5
	var colour := Color(1.0, 0.8, 0.3) if upgrade else Color(0.9, 0.95, 1.0)
	var rect := Rect2(-6.0, -14.0 + y, 12.0, 12.0)
	draw_rect(rect.grow(1.0), Color(0.08, 0.08, 0.14), true)
	draw_rect(rect, colour, true)
	draw_rect(Rect2(rect.position + Vector2(2, 2), Vector2(8, 8)), colour.darkened(0.35), true)
	if letter != "":
		draw_string(ThemeDB.fallback_font, Vector2(-3.0, -4.0 + y), letter,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)
	elif int(_bob * 4.0) % 4 == 0:
		draw_rect(Rect2(3.0, -13.0 + y, 2.0, 2.0), Color.WHITE, true)
