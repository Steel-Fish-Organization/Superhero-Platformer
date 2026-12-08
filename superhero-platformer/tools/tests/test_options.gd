extends GameTest
## The options and the menus' mouse support: the settings themselves (audio
## buses, volumes, screen shake, the route panel, key bindings, saving), the
## options screen driven by clicks and keys, and the pause menu, title screen
## and game over taking the mouse.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_options.gd

var settings: Node
var menu: Node
var options: OptionsMenu
var closed := false


func setup() -> void:
	settings = root.get_node(^"Settings")
	menu = level.get_node(^"PauseMenu")


## Through the real input pipeline -- GUI first, then _input, then
## _unhandled_input -- so a Control swallowing the mouse shows up here.
func send(event: InputEvent) -> void:
	root.push_input(event, true)


var title: Control
var cutscene: Cutscene


func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.position = at
	event.global_position = at
	return event


func key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	return event


## Points somewhere on a row of the options screen.
func options_row(kind: String) -> Vector2:
	var all := options.rows()
	for i in all.size():
		if all[i][0] == kind:
			return Vector2(OptionsMenu.PANEL.position.x + 30.0, options.row_y(i) - 3.0)
	return Vector2(-100, -100)


func step(f: int) -> bool:
	match f:
		# ---- settings ------------------------------------------------------
		2:
			check("music and sound effects have buses of their own",
				AudioServer.get_bus_index(&"Music") > 0 and AudioServer.get_bus_index(&"SFX") > 0)
			check("the stage music plays on the music bus", level.get_node(^"Music").bus == &"Music")
			var beep := AudioStreamPlayer.new()
			level.add_child(beep)
			check("anything else is a sound effect", beep.bus == &"SFX", beep.bus)
			beep.queue_free()
			check("the route panel is off to begin with", not settings.route_panel)
			settings.music_volume = 0.5
			settings.sfx_volume = 0.0
			settings.apply()
			check("a volume sets its bus", is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music")), linear_to_db(0.5)))
			check("and zero mutes it", AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX")))
			settings.screen_shake = false
			camera.shake(5.0)
			check("screen shake can be turned off", camera._shake == 0.0)
			settings.screen_shake = true
			camera.shake(5.0)
			check("and on", camera._shake == 5.0)

		# ---- key bindings ---------------------------------------------------
		4:
			check("jump starts on its project keys", settings.keys_for(&"jump").has(KEY_X))
			check("a key can be rebound", settings.rebind(&"jump", 0, KEY_U) and settings.keys_for(&"jump")[0] == KEY_U)
			check("and the action answers to it", key(KEY_U).is_action_pressed(&"jump"))
			check("the key it replaced no longer jumps", not key(KEY_X).is_action_pressed(&"jump"))
			settings.rebind(&"fire", 1, KEY_U)
			check("one key never does two things", not settings.keys_for(&"jump").has(KEY_U)
				and settings.keys_for(&"fire").has(KEY_U))
			check("escape can't be bound", not settings.rebind(&"jump", 0, KEY_ESCAPE))
			settings.save_settings()
			settings.reset_bindings()
			check("reset puts the project's keys back", settings.keys_for(&"jump").has(KEY_X)
				and not settings.keys_for(&"fire").has(KEY_U))
			settings.load_settings()
			settings.apply()
			check("bindings and volumes survive a save and reload", settings.keys_for(&"fire").has(KEY_U)
				and is_equal_approx(settings.music_volume, 0.5))
			settings.reset_to_defaults()

		# ---- the options screen ----------------------------------------------
		6:
			options = OptionsMenu.new()
			options.closed.connect(func() -> void: closed = true)
			root.add_child(options)
		7:
			send(click(options_row("route")))
			check("clicking a switch flips it", settings.route_panel)
			send(click(options_row("route")))
			# Click halfway along the music bar.
			var bar := Vector2(OptionsMenu.PANEL.position.x + OptionsMenu.VALUE_X + 45.0, options_row("music").y)
			send(click(bar))
			check("clicking along a volume bar sets it there", is_equal_approx(settings.music_volume, 0.5), "%.2f" % settings.music_volume)
			send(click(bar, MOUSE_BUTTON_WHEEL_UP))
			check("the wheel turns it up", is_equal_approx(settings.music_volume, 0.6), "%.2f" % settings.music_volume)
			options.cursor = 0
			send(key(KEY_LEFT))
			check("left turns the selected one down", is_equal_approx(settings.master_volume, 0.9))
			var on_disk := ConfigFile.new()
			check("every change is saved", on_disk.load(settings.save_path) == OK
				and is_equal_approx(on_disk.get_value("audio", "master", 0.0), 0.9))
			send(click(options_row("controls")))
			check("controls opens its page", options.page == OptionsMenu.Page.CONTROLS)
			var jump_row := Vector2(OptionsMenu.PANEL.position.x + OptionsMenu.VALUE_X + 10.0, options.row_y(4) - 3.0)
			send(click(jump_row))
			check("clicking a key slot waits for a key", options.listening and options.rows()[options.cursor][2] == &"jump")
			send(key(KEY_H))
			check("and the next key pressed is bound", not options.listening and settings.keys_for(&"jump")[0] == KEY_H)
			send(key(KEY_ESCAPE))
			check("escape goes back a page", options.page == OptionsMenu.Page.MAIN and not closed)
			send(key(KEY_ESCAPE))
			check("and then closes", closed)
			options.queue_free()
			settings.reset_to_defaults()

		# ---- the pause menu takes the mouse -----------------------------------
		10:
			player.select_weapon(0)
			menu.open()
			check("pausing shows the pointer", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
			var at := Vector2(menu.PANEL.position.x + 40.0, menu.row_y(menu.rows.size() - 3) - 3.0)
			var motion := InputEventMouseMotion.new()
			motion.position = at
			send(motion)
			check("pointing at a row moves the cursor there", menu.rows[menu.cursor]["kind"] == "options")
			send(click(at))
			check("clicking OPTIONS opens them over the pause menu", menu.options_menu != null and menu.is_open)
		11:
			menu.options_menu.back()
		12:
			check("closing them leaves the game paused", menu.options_menu == null and menu.is_open and paused)
			send(click(Vector2(10, 10)))
			check("a click off the menu does nothing", menu.is_open)
			send(click(Vector2(menu.PANEL.position.x + 40.0, menu.row_y(0) - 3.0)))
			check("clicking a weapon equips it and resumes", not menu.is_open and not paused)
			check("and that click won't fire a shot", player._swallow_fire)

		# ---- the title screen and game over ------------------------------------
		14:
			# Menus are the only scene when they run; a level's camera would shift them.
			level.queue_free()
			player = null
			title = load("res://src/ui/title_screen.tscn").instantiate()
			root.add_child(title)
		15:
			check("the title screen has OPTIONS", title.options.has("OPTIONS"))
			check("and QUIT GAME off the web", title.options.has("QUIT GAME") == settings.can_quit())
			var row: int = title.options.find("OPTIONS")
			var at := Vector2(216, title.first_row_y + row * title.ROW_HEIGHT - 4.0)
			send(click(at))
			check("clicking OPTIONS opens them over the title", title.options_menu != null
				and not title.is_listening() and not title.leaving)
			title.options_menu.back()
			check("closing them hands control back", title.options_menu == null and title.is_listening())
			check("the controls strip shows the real keys", title.controls_line(0).contains("JUMP  x"),
				title.controls_line(0))
			title.free()
			var over: Control = load("res://src/ui/game_over.tscn").instantiate()
			root.add_child(over)
			check("game over offers the title screen", over.options.has("TITLE SCREEN"))
			over.free()
			cutscene = load("res://src/cutscenes/ending.tscn").instantiate()
			root.add_child(cutscene)
		20:
			check("a cutscene is typing its first line", cutscene._index == 0 and cutscene._current_panel().is_typing())
			send(click(Vector2(200, 120)))
			check("a click finishes the line", not cutscene._current_panel().is_typing())
			send(click(Vector2(200, 120)))
			check("and the next click turns to the next one", cutscene._index == 1)
			cutscene.free()
			return true
	return false
