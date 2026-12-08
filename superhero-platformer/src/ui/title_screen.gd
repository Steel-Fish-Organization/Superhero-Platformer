extends MenuScreen
## The first thing on screen. CONTINUE picks the saved run back up at the stage
## it had reached; it's only offered when there's a run to continue. NEW GAME
## starts a run from the first stage, and asks twice if that would throw one
## away. Upgrades, letters and tanks belong to the save, not the run, so a new
## game keeps them.
##
## Opened by project.godot, and by SceneRouter.goto_title().

const BACKDROP := preload("res://assets/background/sindrehsoereide-comicbook-4785537_640.jpg")
const MUSIC := preload("res://assets/8Bit-Sounds/Songs/Menu Theme.mp3")
const MUSIC_VOLUME_DB := -10.0
const CONTROLS := [
	"MOVE  arrows / WASD     JUMP  space / X     FIRE  mouse / Z     SLIDE  C",
	"RUN  shift     RESCUE  E     SPECIAL  Q     PAUSE  esc",
]

## NEW GAME was chosen once while a run is under way; again starts over.
var new_game_armed := false

var _state: Node
var _music: AudioStreamPlayer


func _ready() -> void:
	_state = get_node_or_null(^"/root/GameState")
	if _state:
		_state.progress_reset.connect(rebuild)      # F2, in debug builds
	rebuild()
	_start_music()
	super()


func has_run() -> bool:
	return _state != null and _state.run_active


func rebuild() -> void:
	options = ["NEW GAME", "QUIT GAME"]
	if has_run():
		options.push_front("CONTINUE")
	cursor = 0
	new_game_armed = false
	queue_redraw()


func _on_cursor_moved() -> void:
	new_game_armed = false


func _on_chosen(index: int) -> bool:
	var router := get_node_or_null(^"/root/SceneRouter")
	if _state == null or router == null:
		return false
	match options[index]:
		"CONTINUE":
			router.continue_run()
		"NEW GAME":
			if has_run() and not new_game_armed:
				new_game_armed = true
				return false
			_state.start_new_run()
			router.goto_stage(_state.current_stage_id)
		"QUIT GAME":
			_state.quit_game()
	return true


func _start_music() -> void:
	var track: AudioStream = MUSIC
	track.set(&"loop", true)
	_music = AudioStreamPlayer.new()
	_music.stream = track
	_music.volume_db = MUSIC_VOLUME_DB
	add_child(_music)
	_music.play()


## What the option under the cursor would do, in a line under the list.
func hint() -> String:
	match options[cursor]:
		"CONTINUE":
			var stage: StringName = _state.resume_stage()
			return "the ending" if stage == &"" else String(_state.graph.display_name(stage)).to_lower()
		"NEW GAME":
			if new_game_armed:
				return "this ends your current run - press again to start over"
			if _state and not (_state.unlocked.is_empty() and _state.letters.is_empty() and _state.tanks == 0):
				return "upgrades, letters and tanks carry over"
	return ""


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.06), true)
	# Fill the width and crop the rest, so the page isn't stretched.
	var page := BACKDROP.get_size()
	var shown := Vector2(page.x, page.x * size.y / size.x)
	draw_texture_rect_region(BACKDROP, Rect2(Vector2.ZERO, size),
		Rect2(Vector2(0, (page.y - shown.y) * 0.5), shown), Color(0.2, 0.22, 0.36))

	for pass_colour in [[Vector2(2, 2), Color(0.02, 0.02, 0.05)], [Vector2.ZERO, HERO]]:
		draw_set_transform(pass_colour[0])
		draw_centred("SUPERHERO", 62, 32, pass_colour[1])
	for pass_colour in [[Vector2(2, 2), Color(0.02, 0.02, 0.05)], [Vector2.ZERO, CURSOR]]:
		draw_set_transform(pass_colour[0])
		draw_centred("PLATFORMER", 88, 22, pass_colour[1])
	draw_set_transform(Vector2.ZERO)

	draw_options(options.find("NEW GAME") if new_game_armed else -1)
	draw_centred(hint(), first_row_y + options.size() * ROW_HEIGHT + 2.0, 7, WARN if new_game_armed else TEXT.darkened(0.25))

	if _state and not _state.endings_seen.is_empty():
		draw_centred("ENDINGS SEEN  %d/2" % _state.endings_seen.size(), 106, 8, TEXT)
	draw_rect(Rect2(0, 208, size.x, 32), Color(0.03, 0.03, 0.06, 0.75), true)
	for i in CONTROLS.size():
		draw_centred(CONTROLS[i], 221 + i * 11, 7, TEXT.darkened(0.25))
