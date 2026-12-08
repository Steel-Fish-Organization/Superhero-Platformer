class_name OptionsMenu
extends CanvasLayer
## The options screen, opened over the title screen or the pause menu. Two
## pages: the main one (volumes, fullscreen, screen shake, the route panel) and
## CONTROLS, where each action's two keys can be rebound.
##
## Keyboard, gamepad and mouse all work: up/down to pick a row, left/right to
## change it, jump/Enter to choose, Escape to go back. The mouse can point at
## and click any row, click a volume bar where it wants it, and use the wheel on
## one. Every change saves straight away.
##
## It takes all input while it's open, so whatever opened it doesn't react to
## the same keys. Whoever opens it frees it when `closed` goes out.

signal closed

const PANEL := Rect2(60, 14, 312, 212)
const BG := Color(0.06, 0.07, 0.12, 0.97)
const BORDER := Color(0.35, 0.75, 1.0)
const TEXT := Color(0.85, 0.95, 1.0)
const DIM := Color(0.42, 0.45, 0.58)
const CURSOR := Color(1.0, 0.85, 0.35)
const WARN := Color(1.0, 0.45, 0.4)
const ON := Color(0.45, 0.95, 0.55)
const VALUE_X := 150.0
const SLOT_W := 70.0

enum Page { MAIN, CONTROLS }

var page := Page.MAIN
var cursor := 0
## Which of an action's two keys the cursor is on, on the controls page.
var slot := 0
## Waiting for a key to bind to the selected action and slot.
var listening := false

var _canvas: Control
var _settings: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 40
	_settings = get_node_or_null(^"/root/Settings")
	_canvas = Control.new()
	_canvas.name = "Draw"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_canvas.draw.connect(_draw_menu)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_canvas.queue_redraw()


# ---------------------------------------------------------------------------
# rows
# ---------------------------------------------------------------------------
## The rows of the page showing: [kind, label] or, on controls, [action, label].
func rows() -> Array:
	if page == Page.MAIN:
		return [
			["master", "MASTER VOLUME"],
			["music", "MUSIC VOLUME"],
			["sfx", "SOUND EFFECTS"],
			["fullscreen", "FULLSCREEN"],
			["shake", "SCREEN SHAKE"],
			["route", "ROUTE PANEL"],
			["controls", "CONTROLS"],
			["back", "BACK"],
		]
	var out := []
	for entry in _settings.REBINDABLE:
		out.append(["key", entry[1], entry[0]])
	out.append(["reset", "RESET CONTROLS"])
	out.append(["back", "BACK"])
	return out


func row_height() -> float:
	return 16.0 if page == Page.MAIN else 13.0


## Baseline of row `i`.
func row_y(i: int) -> float:
	var first := PANEL.position.y + (56.0 if page == Page.MAIN else 44.0)
	var y := first + i * row_height()
	# BACK and RESET sit a little apart from the rest.
	if page == Page.CONTROLS and i >= _settings.REBINDABLE.size():
		y += 4.0
	elif page == Page.MAIN and i == rows().size() - 1:
		y += 4.0
	return y


## The row under a point in screen space, or -1.
func row_at(point: Vector2) -> int:
	if point.x < PANEL.position.x + 6.0 or point.x > PANEL.end.x - 6.0:
		return -1
	for i in rows().size():
		var y := row_y(i)
		if point.y >= y - row_height() + 3.0 and point.y < y + 3.0:
			return i
	return -1


func _volume_of(kind: String) -> float:
	match kind:
		"master": return _settings.master_volume
		"music": return _settings.music_volume
		"sfx": return _settings.sfx_volume
	return 0.0


func set_volume(kind: String, value: float) -> void:
	value = clampf(snappedf(value, _settings.VOLUME_STEP), 0.0, 1.0)
	match kind:
		"master": _settings.master_volume = value
		"music": _settings.music_volume = value
		"sfx": _settings.sfx_volume = value
	_changed()


func _changed() -> void:
	_settings.apply()
	_settings.save_settings()
	_canvas.queue_redraw()


# ---------------------------------------------------------------------------
# acting on rows
# ---------------------------------------------------------------------------
## Jump / Enter / a click on the row: whatever the row does.
func choose(i: int) -> void:
	var row: Array = rows()[i]
	match row[0]:
		"master", "music", "sfx":
			var v: float = _volume_of(row[0]) + _settings.VOLUME_STEP
			set_volume(row[0], 0.0 if v > 1.001 else v)
		"fullscreen", "shake", "route":
			adjust(i, 1)
		"controls":
			_go(Page.CONTROLS)
		"key":
			listening = true
		"reset":
			_settings.reset_bindings()
			_settings.save_settings()
		"back":
			back()
	_canvas.queue_redraw()


## Left / right on a row: -1 or 1.
func adjust(i: int, step: int) -> void:
	var row: Array = rows()[i]
	match row[0]:
		"master", "music", "sfx":
			set_volume(row[0], _volume_of(row[0]) + step * _settings.VOLUME_STEP)
		"fullscreen":
			_settings.set_fullscreen(not _settings.is_fullscreen())
			_changed()
		"shake":
			_settings.screen_shake = not _settings.screen_shake
			_changed()
		"route":
			_settings.route_panel = not _settings.route_panel
			_changed()
		"key":
			slot = clampi(slot + step, 0, 1)
	_canvas.queue_redraw()


## Escape, or BACK: the controls page goes back to the main one, which closes.
func back() -> void:
	listening = false
	if page == Page.CONTROLS:
		_go(Page.MAIN)
		cursor = rows().size() - 2      # back on CONTROLS
		return
	closed.emit()


func _go(to: Page) -> void:
	page = to
	cursor = 0
	slot = 0
	_canvas.queue_redraw()


func move_cursor(to: int) -> void:
	cursor = wrapi(to, 0, rows().size())
	_canvas.queue_redraw()


# ---------------------------------------------------------------------------
# input
# ---------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover(event.position)
		get_viewport().set_input_as_handled()
		return
	if listening:
		_listen(event)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		_click(event as InputEventMouseButton)
		get_viewport().set_input_as_handled()
		return
	if not event.is_pressed() or event.is_echo() and not _is(event, [&"move_left", &"move_right", &"ui_left", &"ui_right"]):
		# Swallow releases too: nothing underneath should see half a press.
		if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE or _is(event, [&"ui_cancel"]):
		back()
	elif _is(event, [&"move_up", &"ui_up"]):
		move_cursor(cursor - 1)
	elif _is(event, [&"move_down", &"ui_down"]):
		move_cursor(cursor + 1)
	elif _is(event, [&"move_left", &"ui_left"]):
		adjust(cursor, -1)
	elif _is(event, [&"move_right", &"ui_right"]):
		adjust(cursor, 1)
	elif _is(event, [&"jump", &"interact", &"ui_accept", &"fire"]):
		choose(cursor)
	elif _is(event, [&"pause"]):
		back()
	get_viewport().set_input_as_handled()


func _is(event: InputEvent, actions: Array) -> bool:
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action, true):
			return true
	return false


func _hover(point: Vector2) -> void:
	var i := row_at(point)
	if i < 0 or listening:
		return
	if i != cursor:
		cursor = i
	if rows()[i][0] == "key":
		slot = 0 if point.x < PANEL.position.x + VALUE_X + SLOT_W else 1
	_canvas.queue_redraw()


func _click(button: InputEventMouseButton) -> void:
	if not button.pressed:
		return
	var i := row_at(button.position)
	if i < 0:
		return
	cursor = i
	var row: Array = rows()[i]
	var is_volume: bool = row[0] in ["master", "music", "sfx"]
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if is_volume:
				adjust(i, 1)
		MOUSE_BUTTON_WHEEL_DOWN:
			if is_volume:
				adjust(i, -1)
		MOUSE_BUTTON_LEFT:
			if is_volume and button.position.x >= PANEL.position.x + VALUE_X - 4.0:
				# Click along the bar to put the volume there.
				var along := (button.position.x - (PANEL.position.x + VALUE_X)) / 100.0
				set_volume(row[0], ceilf(clampf(along, 0.0, 1.0) * 10.0) / 10.0)
			else:
				if row[0] == "key":
					slot = 0 if button.position.x < PANEL.position.x + VALUE_X + SLOT_W else 1
				choose(i)
	_canvas.queue_redraw()


## Waiting for the new key. Escape or a click calls it off.
func _listen(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed():
		listening = false
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		var code := (event as InputEventKey).physical_keycode
		if code == 0:
			code = (event as InputEventKey).keycode
		listening = false
		if code != KEY_ESCAPE:
			bind(rows()[cursor][2], slot, code)
	_canvas.queue_redraw()


## Rebinds and saves. Separate so tests can do it without a key event.
func bind(action: StringName, which: int, code: int) -> bool:
	var ok: bool = _settings.rebind(action, which, code)
	if ok:
		_settings.save_settings()
	_canvas.queue_redraw()
	return ok


# ---------------------------------------------------------------------------
# drawing
# ---------------------------------------------------------------------------
func _draw_menu() -> void:
	var font := ThemeDB.fallback_font
	var c := _canvas
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0, 0, 0, 0.5), true)
	c.draw_rect(PANEL, BG, true)
	c.draw_rect(PANEL, BORDER, false, 1.0)
	var title := "OPTIONS" if page == Page.MAIN else "CONTROLS"
	c.draw_string(font, Vector2(PANEL.position.x, PANEL.position.y + 20), title,
		HORIZONTAL_ALIGNMENT_CENTER, PANEL.size.x, 10, TEXT)
	if page == Page.CONTROLS:
		c.draw_string(font, Vector2(PANEL.position.x + VALUE_X, PANEL.position.y + 32), "KEY 1",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 7, DIM)
		c.draw_string(font, Vector2(PANEL.position.x + VALUE_X + SLOT_W, PANEL.position.y + 32), "KEY 2",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 7, DIM)

	var all := rows()
	for i in all.size():
		var row: Array = all[i]
		var y := row_y(i)
		var x := PANEL.position.x + 18.0
		var selected := i == cursor
		if selected:
			c.draw_string(font, Vector2(x - 10.0, y), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, CURSOR)
		c.draw_string(font, Vector2(x, y), row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, CURSOR if selected else TEXT)
		var vx := PANEL.position.x + VALUE_X
		match row[0]:
			"master", "music", "sfx":
				_draw_volume(Vector2(vx, y - 7.0), _volume_of(row[0]), selected)
			"fullscreen":
				_draw_switch(Vector2(vx, y), _settings.is_fullscreen())
			"shake":
				_draw_switch(Vector2(vx, y), _settings.screen_shake)
			"route":
				_draw_switch(Vector2(vx, y), _settings.route_panel)
			"key":
				var keys: Array = _settings.keys_for(row[2])
				for k in 2:
					var sx := vx + k * SLOT_W
					var on_slot := selected and k == slot
					var label: String = _settings.key_name(keys[k]) if k < keys.size() else "--"
					if on_slot and listening:
						label = "PRESS A KEY"
					if on_slot:
						c.draw_rect(Rect2(sx - 3.0, y - 9.0, SLOT_W - 6.0, 12.0), Color(1, 1, 1, 0.08), true)
					c.draw_string(font, Vector2(sx, y), label, HORIZONTAL_ALIGNMENT_LEFT, SLOT_W - 8.0, 8,
						WARN if on_slot and listening else (CURSOR if on_slot else TEXT))

	c.draw_string(font, Vector2(PANEL.position.x, PANEL.end.y - 8.0), _hint(),
		HORIZONTAL_ALIGNMENT_CENTER, PANEL.size.x, 7, DIM.lightened(0.2))


func _draw_volume(at: Vector2, value: float, selected: bool) -> void:
	var lit := int(round(value * 10.0))
	for i in 10:
		var col := (CURSOR if selected else BORDER) if i < lit else Color(0.16, 0.16, 0.26)
		_canvas.draw_rect(Rect2(at + Vector2(i * 10.0, 0.0), Vector2(8.0, 8.0)), col, true)
	_canvas.draw_string(ThemeDB.fallback_font, at + Vector2(106.0, 7.0), "%d%%" % int(round(value * 100.0)),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 7, DIM.lightened(0.3))


func _draw_switch(at: Vector2, on: bool) -> void:
	var font := ThemeDB.fallback_font
	_canvas.draw_string(font, at, "ON", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, ON if on else DIM)
	_canvas.draw_string(font, at + Vector2(24.0, 0.0), "OFF", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, DIM if on else WARN)


func _hint() -> String:
	if listening:
		return "press the new key  -  esc to cancel"
	var row: Array = rows()[cursor]
	match row[0]:
		"master", "music", "sfx":
			return "left / right, the wheel, or click along the bar"
		"fullscreen":
			return "in a browser, esc leaves fullscreen" if OS.has_feature("web") else "switch between a window and the full screen"
		"shake":
			return "the screen shakes when bosses land and slam"
		"route":
			return "debug: shows the hero / neutral / dark readout while you play"
		"key":
			return "choose a key slot, then press the key to use"
		"reset":
			return "back to the keys the game ships with"
	return "esc to go back"
