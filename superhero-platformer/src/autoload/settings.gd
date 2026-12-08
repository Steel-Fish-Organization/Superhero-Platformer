extends Node
## Player options: volumes, fullscreen, screen shake, the route panel and key
## bindings. Autoloaded as `Settings`; the options menu (src/ui/options_menu.gd)
## edits these and calls save_settings().
##
## Kept apart from GameState on purpose: progress is what you've done, settings
## are how you like to play, and wiping one shouldn't touch the other. Saved to
## user://settings.cfg -- on the web build that's the browser's storage.
##
## Audio goes through three buses: Master, and Music and SFX under it. Any
## player added to the tree on the Master bus is moved to SFX, so only music
## players have to say where they go.

signal changed

const DEFAULT_PATH := "user://settings.cfg"
## Volume steps the menu moves in.
const VOLUME_STEP := 0.1

## The actions a player can rebind, with the names the menu shows.
const REBINDABLE := [
	[&"move_left", "MOVE LEFT"],
	[&"move_right", "MOVE RIGHT"],
	[&"move_up", "UP / CLIMB"],
	[&"move_down", "DOWN / CROUCH"],
	[&"jump", "JUMP"],
	[&"fire", "FIRE"],
	[&"slide", "SLIDE"],
	[&"interact", "RESCUE"],
	[&"weapon_next", "SWITCH WEAPON"],
	[&"run", "RUN"],
]
## Keys a player can't bind: they pause, and back out of menus.
const RESERVED_KEYS := [KEY_ESCAPE, KEY_ENTER]

var save_path := DEFAULT_PATH
## 0 to 1.
var master_volume := 1.0
var music_volume := 0.7
var sfx_volume := 0.8
var fullscreen := false
var screen_shake := true
## The hero / neutral / dark readout in the corner. Off by default: the SAVED
## count is enough to play by, and the panel covered the level.
var route_panel := false
## action -> keyboard keys (physical keycodes), for actions the player has
## rebound. Anything not in here keeps the project's own keys.
var bindings := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	get_tree().node_added.connect(_on_node_added)
	load_settings()
	apply()


# ---------------------------------------------------------------------------
# audio
# ---------------------------------------------------------------------------
func _ensure_buses() -> void:
	for bus in [&"Music", &"SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, &"Master")


## Every sound that doesn't say otherwise is a sound effect.
func _on_node_added(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		if node.bus == &"Master":
			node.bus = &"SFX"


func _apply_volume(bus: StringName, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index == -1:
		return
	AudioServer.set_bus_mute(index, linear <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.001)))


# ---------------------------------------------------------------------------
# applying
# ---------------------------------------------------------------------------
func apply() -> void:
	_apply_volume(&"Master", master_volume)
	_apply_volume(&"Music", music_volume)
	_apply_volume(&"SFX", sfx_volume)
	_apply_bindings()
	changed.emit()


## Fullscreen has to come from a click or key press on the web, so it's set
## here only when asked for, not on every apply().
func set_fullscreen(on: bool) -> void:
	fullscreen = on
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


func is_fullscreen() -> bool:
	if DisplayServer.get_name() == "headless":
		return fullscreen
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


## The web build can't quit: a browser tab isn't the game's to close.
static func can_quit() -> bool:
	return not OS.has_feature("web")


# ---------------------------------------------------------------------------
# key bindings
# ---------------------------------------------------------------------------
## The keyboard keys an action answers to, as physical keycodes.
func keys_for(action: StringName) -> Array:
	var out := []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			out.append(_code(event))
	return out


func key_name(code: int) -> String:
	return OS.get_keycode_string(code).to_upper() if code != 0 else "--"


## Binds `code` as key number `slot` (0 or 1) of `action`. Any other action
## using that key loses it, so one key never does two things.
func rebind(action: StringName, slot: int, code: int) -> bool:
	if code in RESERVED_KEYS or not InputMap.has_action(action):
		return false
	for entry in REBINDABLE:
		var other: StringName = entry[0]
		if other == action:
			continue
		var theirs := keys_for(other)
		if theirs.has(code):
			theirs.erase(code)
			bindings[other] = theirs
	var keys := keys_for(action)
	keys.erase(code)
	if slot < keys.size():
		keys[slot] = code
	else:
		keys.append(code)
	bindings[action] = keys
	_apply_bindings()
	changed.emit()
	return true


## Back to the project's own keys.
func reset_bindings() -> void:
	bindings.clear()
	InputMap.load_from_project_settings()
	_apply_bindings()
	changed.emit()


func _apply_bindings() -> void:
	for action in bindings:
		if not InputMap.has_action(action):
			continue
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				InputMap.action_erase_event(action, event)
		for code in bindings[action]:
			var key := InputEventKey.new()
			key.physical_keycode = int(code)
			InputMap.action_add_event(action, key)


static func _code(event: InputEventKey) -> int:
	return event.physical_keycode if event.physical_keycode != 0 else event.keycode


# ---------------------------------------------------------------------------
# saving
# ---------------------------------------------------------------------------
func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.set_value("video", "fullscreen", fullscreen)
	config.set_value("video", "screen_shake", screen_shake)
	config.set_value("video", "route_panel", route_panel)
	for action in bindings:
		config.set_value("keys", String(action), bindings[action])
	config.save(save_path)


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return
	master_volume = clampf(config.get_value("audio", "master", master_volume), 0.0, 1.0)
	music_volume = clampf(config.get_value("audio", "music", music_volume), 0.0, 1.0)
	sfx_volume = clampf(config.get_value("audio", "sfx", sfx_volume), 0.0, 1.0)
	fullscreen = config.get_value("video", "fullscreen", fullscreen)
	screen_shake = config.get_value("video", "screen_shake", screen_shake)
	route_panel = config.get_value("video", "route_panel", route_panel)
	bindings.clear()
	if config.has_section("keys"):
		for action in config.get_section_keys("keys"):
			bindings[StringName(action)] = Array(config.get_value("keys", action, []))
	# A desktop window can start fullscreen; a browser has to be asked by a click.
	if fullscreen and not OS.has_feature("web"):
		set_fullscreen.call_deferred(true)


## Everything back to how it ships. Tests use this.
func reset_to_defaults() -> void:
	master_volume = 1.0
	music_volume = 0.7
	sfx_volume = 0.8
	fullscreen = false
	screen_shake = true
	route_panel = false
	reset_bindings()
	apply()
