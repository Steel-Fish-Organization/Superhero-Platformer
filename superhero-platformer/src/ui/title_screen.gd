extends MenuScreen
## The first thing on screen. CONTINUE picks the saved run back up at the stage
## it had reached; it's only offered when there's a run to continue. NEW GAME
## starts a run from the first stage, and asks twice if that would throw one
## away. Upgrades, letters and tanks belong to the save, not the run, so a new
## game keeps them. OPTIONS opens the options screen over this one. QUIT GAME
## isn't offered on the web build.
##
## Opened by project.godot, and by SceneRouter.goto_title().

const BACKDROP := preload("res://assets/background/sindrehsoereide-comicbook-4785537_640.jpg")
const MUSIC := preload("res://assets/8Bit-Sounds/Songs/Menu Theme.mp3")
const MUSIC_VOLUME_DB := -10.0
const EDITOR_SCENE := "res://src/editor/level_editor.tscn"
## The controls strip along the bottom, built from the current key bindings.
const CONTROLS := [
	[["MOVE", [&"move_left", &"move_right"]], ["JUMP", [&"jump"]], ["FIRE", [&"fire"]], ["SLIDE", [&"slide"]]],
	[["RUN", [&"run"]], ["RESCUE", [&"interact"]], ["SPECIAL", [&"weapon_next"]], ["PAUSE", [&"pause"]]],
]

## NEW GAME was chosen once while a run is under way; again starts over.
var new_game_armed := false
## The web build opens on "click or press any key": a browser won't play any
## sound until the player has clicked or pressed something, so that first press
## is what starts the music, and the menu comes up after it.
var waiting_for_start := OS.has_feature("web")
var _blink := 0.0

var _state: Node
var _music: AudioStreamPlayer


func _ready() -> void:
	_state = get_node_or_null(^"/root/GameState")
	if _state:
		_state.progress_reset.connect(rebuild)      # F2, in debug builds
	rebuild()
	if not waiting_for_start:
		_start_music()
	super()


func _process(delta: float) -> void:
	if waiting_for_start:
		_blink += delta
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if waiting_for_start:
		var pressed := event.is_pressed() and not event.is_echo() and \
			(event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch)
		if pressed:
			start()
			get_viewport().set_input_as_handled()
		return
	super(event)


## Past the "press any key" prompt, to the menu.
func start() -> void:
	waiting_for_start = false
	_start_music()
	queue_redraw()


## The level editor is a tool for making the game, so players don't see it.
func has_level_editor() -> bool:
	return OS.is_debug_build() and ResourceLoader.exists(EDITOR_SCENE)


func has_run() -> bool:
	return _state != null and _state.run_active


func rebuild() -> void:
	options = ["NEW GAME", "OPTIONS"]
	if has_level_editor():
		options.append("LEVEL EDITOR")
	if Settings.can_quit():
		options.append("QUIT GAME")
	if has_run():
		options.push_front("CONTINUE")
	# Five rows don't fit above the controls strip at the usual height.
	first_row_y = 136.0 if options.size() <= 4 else 124.0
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
		"OPTIONS":
			open_options()
			return false
		"LEVEL EDITOR":
			router.change_scene(EDITOR_SCENE)
		"QUIT GAME":
			_state.quit_game()
	return true


## A line of the controls strip: each action with its first key, plus the
## mouse for fire.
func controls_line(row: int) -> String:
	var parts := []
	for entry in CONTROLS[row]:
		var keys := []
		# Pause shows both its keys: Escape, and Enter for when a browser has Escape.
		var take := 2 if entry[1][0] == &"pause" else 1
		for action in entry[1]:
			var mine: Array = Settings.keys_for(action)
			for k in mini(take, mine.size()):
				keys.append(Settings.key_name(mine[k]))
		if entry[1][0] == &"fire":
			keys.append("MOUSE")
		parts.append("%s  %s" % [entry[0], " / ".join(keys).to_lower()])
	return "     ".join(parts)


func _start_music() -> void:
	var track: AudioStream = MUSIC
	track.set(&"loop", true)
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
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
		"LEVEL EDITOR":
			return "make and test levels"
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

	if waiting_for_start:
		if fmod(_blink, 1.0) < 0.65:
			draw_centred("CLICK OR PRESS ANY KEY", first_row_y + 16.0, 10, CURSOR)
	else:
		draw_options(options.find("NEW GAME") if new_game_armed else -1)
		draw_centred(hint(), first_row_y + options.size() * ROW_HEIGHT + 2.0, 7, WARN if new_game_armed else TEXT.darkened(0.25))

	if _state and not _state.endings_seen.is_empty():
		draw_centred("ENDINGS SEEN  %d/2" % _state.endings_seen.size(), 106, 8, TEXT)
	draw_rect(Rect2(0, 208, size.x, 32), Color(0.03, 0.03, 0.06, 0.75), true)
	for i in CONTROLS.size():
		draw_centred(controls_line(i), 221 + i * 11, 7, TEXT.darkened(0.25))
