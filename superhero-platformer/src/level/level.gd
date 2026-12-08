class_name Level
extends Node2D
## The root of every stage. The router loads a level and the level sets itself
## up: it spawns the hero at its PlayerSpawn marker and brings in the camera,
## the HUD, the pause menu and the bookkeeping every stage needs. A level scene
## only holds what makes it *that* level -- tiles, rooms, enemies, civilians,
## caches, exits. See docs/three-paths.md §8 for the contract.
##
## Anything already in the scene is used as is, so a level that needs a special
## camera or a hand-tuned tracker can still have one.
##
## It also owns what happens when the hero dies: a life is spent and the stage
## resets from the last checkpoint, or it's game over.

const PLAYER_SCENE := preload("res://src/player.tscn")
const HUD_SCENE := preload("res://src/ui/hud.tscn")
const PAUSE_SCENE := preload("res://src/ui/pause_menu.tscn")
const CAMERA_SCRIPT := preload("res://src/room_camera.gd")
const TRACKER_SCRIPT := preload("res://src/rescue/rescue_tracker.gd")
const ALERT_SCRIPT := preload("res://src/rescue/alert.gd")
const GAME_OVER_SCENE := "res://src/ui/game_over.tscn"

## Which stage this is, as the stage graph and the save file know it. Left
## empty, it's the scene's file name: levels/rooftops.tscn is &"rooftops".
@export var stage_id: StringName = &""
## Looped for as long as the stage runs. Leave empty for silence.
@export var music: AudioStream
@export_range(-40.0, 6.0, 0.5) var music_volume_db := -8.0

var player: CharacterBody2D
var camera: Camera2D
var hud: CanvasLayer
var pause_menu: CanvasLayer
var tracker: Node
var alert: Node
var respawner: EnemyRespawner

var _music_player: AudioStreamPlayer


func _ready() -> void:
	add_to_group(&"level")
	if stage_id == &"":
		stage_id = StringName(scene_file_path.get_file().get_basename())
	# A level opened straight from the editor still knows where it is, so a
	# game over continues here rather than wherever the save file last was.
	var state := get_node_or_null(^"/root/GameState")
	if state and state.graph and state.graph.has_stage(stage_id):
		state.current_stage_id = stage_id

	tracker = _find_or_add(&"rescue_tracker", TRACKER_SCRIPT, "RescueTracker")
	tracker.set(&"stage_id", stage_id)
	alert = _find_or_add(&"alert", ALERT_SCRIPT, "Alert")

	# Everything placed in the scene is in by now, and nothing has had a frame
	# to move: the right moment to note where every enemy starts.
	respawner = EnemyRespawner.new()
	respawner.name = "EnemyRespawner"
	add_child(respawner)
	respawner.register_all(self)

	player = _spawn_player()
	camera = _spawn_camera()
	hud = _find_child_in_group(&"hud") as CanvasLayer
	if hud == null:
		hud = HUD_SCENE.instantiate()
		hud.name = "HUD"
		add_child(hud)
	pause_menu = PAUSE_SCENE.instantiate()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	_start_music()


## The hero, or the one already placed in the scene by hand.
func _spawn_player() -> CharacterBody2D:
	var existing := _find_child_in_group(&"player") as CharacterBody2D
	if existing:
		return existing
	var hero := PLAYER_SCENE.instantiate() as CharacterBody2D
	hero.name = "Player"
	var spawn := get_node_or_null(^"PlayerSpawn") as Node2D
	if spawn:
		hero.position = spawn.position
	else:
		push_warning("Level %s has no PlayerSpawn marker; the hero starts at 0,0." % stage_id)
	add_child(hero)
	return hero


func _spawn_camera() -> Camera2D:
	for child in get_children():
		if child is Camera2D:
			return child
	var cam := Camera2D.new()
	cam.name = "RoomCamera"
	cam.set_script(CAMERA_SCRIPT)
	cam.set(&"target", player)
	add_child(cam)
	return cam


func _find_or_add(group: StringName, script: Script, node_name: String) -> Node:
	var found := _find_child_in_group(group)
	if found:
		return found
	var node := Node.new()
	node.name = node_name
	node.set_script(script)
	add_child(node)
	return node


## A direct child in a group. Groups are joined in _ready, which every child
## has run by now; the name check catches the ones that join later.
func _find_child_in_group(group: StringName) -> Node:
	for child in get_children():
		if child.is_in_group(group):
			return child
	match group:
		&"rescue_tracker":
			return get_node_or_null(^"RescueTracker")
		&"alert":
			return get_node_or_null(^"Alert")
	return null


func _start_music() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "Music"
	_music_player.bus = &"Music"
	_music_player.volume_db = music_volume_db
	add_child(_music_player)
	resume_music()


## Swaps in another track, looped -- a boss fight's, say.
func play_music(stream: AudioStream) -> void:
	if _music_player == null or stream == null:
		return
	if &"loop" in stream:
		stream.set(&"loop", true)
	# A .wav loops by its loop mode rather than a flag.
	if stream is AudioStreamWAV and (stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(stream as AudioStreamWAV).loop_end = int((stream as AudioStreamWAV).get_length() * (stream as AudioStreamWAV).mix_rate)
	if _music_player.stream == stream and _music_player.playing:
		return
	_music_player.stream = stream
	_music_player.play()


func stop_music() -> void:
	if _music_player:
		_music_player.stop()


## Back to the stage's own track.
func resume_music() -> void:
	if music:
		play_music(music)
	else:
		stop_music()


# ---------------------------------------------------------------------------
# lives
# ---------------------------------------------------------------------------
## The player calls this once their death animation has played out (or at
## once, for a pit). Spends a life and resets the stage from the last
## checkpoint, Mega Man style: every enemy back where it started. With no lives
## left, it's game over.
func on_player_died(hero: Node) -> void:
	var state := get_node_or_null(^"/root/GameState")
	if state == null or state.lose_life():
		hero.call(&"respawn")
		respawner.reset_all()
		return
	var router := get_node_or_null(^"/root/SceneRouter")
	if router:
		router.change_scene(GAME_OVER_SCENE, 0.6, 0.35)
	else:
		hero.call(&"respawn")
