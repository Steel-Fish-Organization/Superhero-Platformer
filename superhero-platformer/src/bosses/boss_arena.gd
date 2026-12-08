class_name BossArena
extends Node2D
## Runs one boss fight, Mega Man style. Walk in, the shutter drops behind you,
## the music cuts, the boss falls in and its bar fills while you stand still,
## then you fight. Win, and the way on opens: the exit door of a mid-boss room
## unlocks, or a stage boss leaves the exit to the stage behind.
##
## Die mid-fight and the fight is called off: the boss goes back to waiting,
## and walking back in starts it again from the top. A beaten boss stays
## beaten.
##
## Place the arena at the top-left of the boss's room, with the boss as a
## child. Optional children it looks for by name:
##   EntryDoor  -- a ShutterDoor; the fight waits for it to shut behind you
##   ExitDoor   -- a ShutterDoor kept locked until the boss is beaten
##   Exit       -- a StageGoal kept hidden until the boss is beaten

signal fight_started
signal fight_won

enum State { WAITING, CLOSING_IN, INTRO, FIGHT, WON }

## The room, from the arena's position. The fight starts once the hero is this
## far inside it.
@export var size := Vector2(432, 240)
@export var inset := 28.0
## Played during the fight in place of the stage's own music.
@export var music: AudioStream = preload("res://assets/audio/music/boss.wav")
## Played once the boss is beaten.
@export var victory_sound: AudioStream = preload("res://assets/audio/sfx/stage_clear.wav")
## The pause between the door shutting and the boss dropping in.
@export var intro_delay := 0.6
## The pause between the last explosion and the way on opening.
@export var clear_delay := 1.2

var state := State.WAITING
var boss: Boss

var _clock := 0.0
var _hero: Node2D
## The arena is holding the hero still for the intro.
var _hero_held := false
var _entry: ShutterDoor
var _exit_door: ShutterDoor
var _exit: Node2D
var _victory: AudioStreamPlayer


func _ready() -> void:
	add_to_group(&"boss_arenas")
	for child in get_children():
		if child is Boss:
			boss = child
			break
	_entry = get_node_or_null(^"EntryDoor") as ShutterDoor
	_exit_door = get_node_or_null(^"ExitDoor") as ShutterDoor
	_exit = get_node_or_null(^"Exit") as Node2D
	if boss:
		boss.intro_finished.connect(_on_intro_finished)
		boss.defeated.connect(_on_defeated)
	else:
		push_warning("BossArena %s has no Boss child." % name)
	if _exit_door:
		_exit_door.locked = true
	if _exit:
		_hide_exit.call_deferred()
	_victory = AudioStreamPlayer.new()
	_victory.bus = &"Music"
	_victory.stream = victory_sound
	add_child(_victory)
	# The hero is spawned by the Level after this runs.
	_find_hero.call_deferred()


func _find_hero() -> void:
	_hero = get_tree().get_first_node_in_group(&"player") as Node2D
	if _hero and _hero.has_signal(&"respawned"):
		_hero.connect(&"respawned", _on_hero_respawned)


func _hide_exit() -> void:
	_exit.visible = false
	_exit.set_process(false)
	(_exit as Area2D).monitoring = false


func rect() -> Rect2:
	return Rect2(global_position, size)


func _physics_process(delta: float) -> void:
	if _hero == null or not is_instance_valid(_hero) or boss == null:
		return
	match state:
		State.WAITING:
			if rect().grow(-inset).has_point(_hero.global_position) and not _hero.get(&"dying"):
				state = State.CLOSING_IN
				_clock = intro_delay
				fight_started.emit()
		State.CLOSING_IN:
			# Wait for the shutter to drop and the screen to stop scrolling.
			if _entry and not _entry.is_shut():
				return
			if _hero.get(&"frozen") and not _hero_held:
				return
			if not _hero_held:
				_hold_hero(true)
				_quiet_music()
			_clock -= delta
			if _clock <= 0.0:
				state = State.INTRO
				_show_bar(true)
				boss.begin_intro()



func _hold_hero(hold: bool) -> void:
	_hero_held = hold
	_hero.set(&"frozen", hold)
	if hold:
		_hero.set(&"velocity", Vector2.ZERO)


func _on_intro_finished() -> void:
	state = State.FIGHT
	_hold_hero(false)
	var level := _level()
	if level and music:
		level.call(&"play_music", music)


func _on_defeated() -> void:
	state = State.WON
	var level := _level()
	if level:
		level.call(&"stop_music")
	_victory.play()
	get_tree().create_timer(clear_delay).timeout.connect(_open_the_way)
	fight_won.emit()


func _open_the_way() -> void:
	if not is_inside_tree():
		return
	_show_bar(false)
	if _exit_door:
		_exit_door.locked = false
	if _exit:
		_exit.visible = true
		_exit.set_process(true)
		(_exit as Area2D).set_deferred(&"monitoring", true)
	# A mid-boss room goes back to the stage's music.
	var level := _level()
	if level and _exit == null:
		level.call(&"resume_music")


## The hero lost a life: call the fight off, unless it's already won.
func _on_hero_respawned() -> void:
	if state == State.WAITING or state == State.WON:
		return
	state = State.WAITING
	_hero_held = false
	boss.reset_fight()
	_show_bar(false)
	var level := _level()
	if level:
		level.call(&"resume_music")


func _quiet_music() -> void:
	var level := _level()
	if level and level.has_method(&"stop_music"):
		level.call(&"stop_music")


func _show_bar(on: bool) -> void:
	var hud := get_tree().get_first_node_in_group(&"hud")
	if hud == null or not hud.has_method(&"show_boss"):
		return
	if on:
		hud.call(&"show_boss", boss)
	else:
		hud.call(&"hide_boss")


func _level() -> Node:
	var level := get_tree().get_first_node_in_group(&"level")
	return level if level and level.has_method(&"play_music") else null
