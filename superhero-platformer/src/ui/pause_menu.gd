extends CanvasLayer
## Escape / Enter / gamepad Start pauses. Like a Mega Man weapon screen, it's
## where you switch between the main gun and the special you're carrying, drink an
## energy tank, open the options, and leave for the title screen or quit the
## game. It shows lives, tanks and the letters found.
##
## Keyboard, gamepad and mouse all work: point at a row and click it, or move
## and choose with the keys. Picking a weapon equips it and resumes. Using a tank
## refills health and leaves the menu open. TITLE SCREEN and QUIT GAME ask twice,
## since both give up the stage in progress. QUIT GAME isn't offered on the web
## build. Pause again to resume without changing anything. In a level editor
## playtest, BACK TO EDITOR takes the place of both: it ends the test at once.
##
## The Level adds one to every stage. Drawn with draw_* like the HUD, so it all
## lands on whole pixels at 432x240.

signal opened
signal closed

const PANEL := Rect2(116, 22, 200, 200)
const BG := Color(0.06, 0.07, 0.12, 0.94)
const BORDER := Color(0.35, 0.75, 1.0)
const TEXT := Color(0.85, 0.95, 1.0)
const DIM := Color(0.42, 0.45, 0.58)
const CURSOR := Color(1.0, 0.85, 0.35)
const BAR_EMPTY := Color(0.16, 0.16, 0.26)
const CONFIRM: Array[StringName] = [&"jump", &"fire", &"interact", &"ui_accept"]
const ROW_HEIGHT := 15.0

var is_open := false
var cursor := 0
## One entry per selectable row: {"kind": "weapon", "index": i}, {"kind": "tank"},
## {"kind": "options"}, {"kind": "title"}, {"kind": "quit"} or, in a level
## editor playtest, {"kind": "editor"}.
var rows: Array[Dictionary] = []
## TITLE SCREEN or QUIT GAME, whichever the cursor is on, was chosen once;
## choosing it again leaves. Moving the cursor or closing the menu calls it off.
var quit_armed := false
## The options screen, while it's open over this.
var options_menu: OptionsMenu

var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE

@onready var _canvas: Control = $Draw


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_canvas.draw.connect(_draw_menu)
	_canvas.visible = false


# ---------------------------------------------------------------------------
# input
# ---------------------------------------------------------------------------
## Events, unhandled ones only: an options screen on top takes what it uses.
func _unhandled_input(event: InputEvent) -> void:
	if options_menu:
		return
	if event.is_action_pressed(&"pause") and not (is_open and event.is_action_pressed(&"ui_accept") and _enter_chooses()):
		get_viewport().set_input_as_handled()
		if is_open:
			close()
		elif can_open():
			open()
		return
	if not is_open:
		return
	if event is InputEventMouse:
		var row := row_at((event as InputEventMouse).position)
		if row >= 0 and row != cursor:
			move_cursor(row - cursor)
		var click := event as InputEventMouseButton
		if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and row >= 0:
			choose()
		get_viewport().set_input_as_handled()
		return
	if event.is_echo() or not event.is_pressed():
		return
	if _is(event, [&"move_up", &"ui_up"]):
		move_cursor(-1)
	elif _is(event, [&"move_down", &"ui_down"]):
		move_cursor(1)
	elif _is(event, CONFIRM):
		choose()
	else:
		return
	get_viewport().set_input_as_handled()


## Enter both pauses and confirms. With the menu open it confirms -- except on
## a weapon row, where choosing one resumes anyway.
func _enter_chooses() -> bool:
	return not rows.is_empty() and rows[cursor]["kind"] != "weapon"


func _is(event: InputEvent, actions: Array) -> bool:
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false


func move_cursor(step: int) -> void:
	cursor = wrapi(cursor + step, 0, rows.size())
	quit_armed = false
	_canvas.queue_redraw()


func _player() -> Node:
	return get_tree().get_first_node_in_group(&"player")


func _state() -> Node:
	return get_node_or_null(^"/root/GameState")


## Not mid-death, mid-scroll, at the exit, or while a scene is loading.
func can_open() -> bool:
	var hero := _player()
	if hero == null or hero.get(&"dying") or hero.get(&"frozen"):
		return false
	var router := get_node_or_null(^"/root/SceneRouter")
	if router and router.is_busy():
		return false
	return not get_tree().paused


func open() -> void:
	_build_rows()
	var hero := _player()
	cursor = 0
	if hero:
		# Start on the equipped weapon.
		for i in rows.size():
			if rows[i]["kind"] == "weapon" and rows[i]["index"] == hero.weapon_index:
				cursor = i
	is_open = true
	quit_armed = false
	_canvas.visible = true
	_canvas.queue_redraw()
	get_tree().paused = true
	# Mouse aiming hides the pointer; a menu needs it.
	_mouse_mode_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opened.emit()


func close() -> void:
	if options_menu:
		_close_options()
	is_open = false
	quit_armed = false
	_canvas.visible = false
	get_tree().paused = false
	Input.mouse_mode = _mouse_mode_before
	# A click that closed the menu is also `fire`: don't let it shoot.
	var hero := _player()
	if hero and hero.has_method(&"ignore_fire_until_released"):
		hero.call(&"ignore_fire_until_released")
	closed.emit()


func _build_rows() -> void:
	rows.clear()
	var hero := _player()
	if hero:
		for i in hero.weapons.size():
			rows.append({"kind": "weapon", "index": i})
	rows.append({"kind": "tank"})
	rows.append({"kind": "options"})
	# A playtest goes back to the editor, never to the title or out of the game.
	if _playtest():
		rows.append({"kind": "editor"})
		return
	rows.append({"kind": "title"})
	if Settings.can_quit():
		rows.append({"kind": "quit"})


## Acts on the row under the cursor.
func choose() -> void:
	if rows.is_empty():
		return
	var row: Dictionary = rows[cursor]
	var hero := _player()
	match row["kind"]:
		"weapon":
			if hero:
				hero.select_weapon(row["index"])
			close()
		"tank":
			use_tank()
		"options":
			open_options()
		"editor":
			back_to_editor()
		"title", "quit":
			if not quit_armed:
				quit_armed = true
				_canvas.queue_redraw()
			elif row["kind"] == "title":
				goto_title()
			else:
				quit_game()


func open_options() -> void:
	if options_menu:
		return
	options_menu = OptionsMenu.new()
	options_menu.closed.connect(_close_options)
	add_child(options_menu)


func _close_options() -> void:
	if options_menu:
		options_menu.queue_free()
		options_menu = null
	_canvas.queue_redraw()


## Back to the title screen. The run is kept: CONTINUE there restarts this stage.
func goto_title() -> void:
	var router := get_node_or_null(^"/root/SceneRouter")
	if router == null:
		return
	close()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Nothing should happen to the hero while the screen fades.
	var hero := _player()
	if hero:
		hero.set(&"frozen", true)
	router.goto_title()


## The level editor's playtest running this level, if any.
func _playtest() -> Node:
	return get_tree().get_first_node_in_group(&"editor_playtest") if is_inside_tree() else null


## Ends a level editor playtest.
func back_to_editor() -> void:
	var playtest := _playtest()
	close()
	if playtest:
		# Deferred: this runs inside the pause menu's own input handling.
		playtest.call_deferred(&"back", "menu")


## Saves and closes the game. Separate so tests can stop short of it.
func quit_game() -> void:
	var state := _state()
	if state:
		state.quit_game()
	else:
		get_tree().quit()


## Refills health from a tank. Refused when health is already full, so a tank
## is never wasted by a stray press.
func use_tank() -> bool:
	var hero := _player()
	var state := _state()
	if hero == null or state == null or hero.health >= hero.max_health:
		return false
	if not state.use_tank():
		return false
	hero.heal(hero.max_health)
	_canvas.queue_redraw()
	return true


# ---------------------------------------------------------------------------
# layout
# ---------------------------------------------------------------------------
## Baseline of row `i`. Leaving the stage is set a little apart from the rest,
## and with no special a line says where one comes from.
func row_y(i: int) -> float:
	var y := PANEL.position.y + 38.0 + i * ROW_HEIGHT
	var hero := _player()
	var no_special: bool = hero != null and hero.special_weapon() == null
	for j in i + 1:
		if rows[j]["kind"] == "tank" and no_special:
			y += ROW_HEIGHT
		if rows[j]["kind"] in ["title", "editor"]:
			y += 6.0
	return y


## The row under a point on screen, or -1.
func row_at(point: Vector2) -> int:
	if point.x < PANEL.position.x + 6.0 or point.x > PANEL.end.x - 6.0:
		return -1
	for i in rows.size():
		var y := row_y(i)
		if point.y >= y - ROW_HEIGHT + 4.0 and point.y < y + 4.0:
			return i
	return -1


func _draw_menu() -> void:
	var font := ThemeDB.fallback_font
	var hero := _player()
	var state := _state()
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0, 0, 0, 0.45), true)
	_canvas.draw_rect(PANEL, BG, true)
	_canvas.draw_rect(PANEL, BORDER, false, 1.0)
	_canvas.draw_string(font, PANEL.position + Vector2(78, 16), "PAUSED", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, TEXT)

	for i in rows.size():
		var row: Dictionary = rows[i]
		var x := PANEL.position.x + 18.0
		var y := row_y(i)
		var selected := i == cursor
		# No special yet: say where one comes from, in the slot it would take.
		if row["kind"] == "tank" and hero and hero.special_weapon() == null:
			var note_y := y - ROW_HEIGHT
			_canvas.draw_string(font, Vector2(x, note_y), "SPECIAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, DIM)
			_canvas.draw_string(font, Vector2(x + 96.0, note_y), "find a canister", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, DIM)
		if selected:
			_canvas.draw_string(font, Vector2(x - 10.0, y), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, CURSOR)
		match row["kind"]:
			"weapon":
				_draw_weapon_row(font, hero, row["index"], Vector2(x, y), selected)
			"tank":
				var tanks: int = state.tanks if state else 0
				var full: bool = hero == null or hero.health >= hero.max_health
				var colour := CURSOR if selected else (TEXT if tanks > 0 and not full else DIM)
				_canvas.draw_string(font, Vector2(x, y), "ENERGY TANK  x%d" % tanks, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, colour)
			"options":
				_canvas.draw_string(font, Vector2(x, y), "OPTIONS", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, CURSOR if selected else TEXT)
			"editor":
				_canvas.draw_string(font, Vector2(x, y), "BACK TO EDITOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, CURSOR if selected else TEXT)
			"title", "quit":
				var quits: bool = row["kind"] == "quit"
				if quit_armed and selected:
					_canvas.draw_string(font, Vector2(x, y), "QUIT? PRESS AGAIN" if quits else "LEAVE STAGE? PRESS AGAIN",
						HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.45, 0.4))
				else:
					_canvas.draw_string(font, Vector2(x, y), "QUIT GAME" if quits else "TITLE SCREEN",
						HORIZONTAL_ALIGNMENT_LEFT, -1, 8, CURSOR if selected else TEXT)

	# What you're carrying.
	var foot := PANEL.end.y - 22.0
	if state:
		_canvas.draw_string(font, Vector2(PANEL.position.x + 18.0, foot), "LIVES x%d" % state.lives,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 8, TEXT)
		var word: String = state.word_progress()
		var spaced := ""
		for i in word.length():
			spaced += word[i] + " "
		_canvas.draw_string(font, Vector2(PANEL.position.x + 100.0, foot), spaced.strip_edges(),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 8, TEXT)
	_canvas.draw_string(font, Vector2(PANEL.position.x + 18.0, foot + 12.0), "PAUSE TO RESUME",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 7, DIM)


func _draw_weapon_row(font: Font, hero: Node, index: int, pos: Vector2, selected: bool) -> void:
	var weapon: Weapon = hero.weapons[index]
	var equipped: bool = hero.weapon_index == index
	var colour := CURSOR if selected else (TEXT if equipped else DIM.lightened(0.3))
	var label := weapon.display_name.to_upper()
	if equipped:
		label += " *"
	_canvas.draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, colour)
	if not hero.weapon_uses_energy(index):
		_canvas.draw_string(font, pos + Vector2(96, 0), "--", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, DIM)
		return
	# A horizontal energy bar, one pixel per unit with a gap every unit pair.
	var units: int = hero.energy_of(index)
	var maximum: int = hero.max_energy
	var origin := pos + Vector2(96, -6)
	_canvas.draw_rect(Rect2(origin - Vector2(1, 1), Vector2(maximum * 2 + 2, 6)), Color(0.04, 0.04, 0.08), true)
	for u in maximum:
		var col := weapon.bar_color if u < units else BAR_EMPTY
		_canvas.draw_rect(Rect2(origin + Vector2(u * 2, 0), Vector2(1, 4)), col, true)
