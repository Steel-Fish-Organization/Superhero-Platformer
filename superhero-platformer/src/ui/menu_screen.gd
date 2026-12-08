class_name MenuScreen
extends Control
## A full-screen list of options: the title screen, game over and the ending
## card. Up and down move, jump / fire / interact / Enter choose, and the mouse
## can point at a row and click it.
##
## A screen fills `options`, draws itself, and implements `_on_chosen(index)`.
## Input comes in as events, unhandled ones only, so an OptionsMenu opened on
## top takes the keys it uses and this sees none of them.

const TEXT := Color(0.85, 0.95, 1.0)
const DIM := Color(0.42, 0.45, 0.58)
const CURSOR := Color(1.0, 0.85, 0.35)
const WARN := Color(1.0, 0.45, 0.4)
const HERO := Color(0.45, 0.85, 1.0)
const DARK := Color(0.95, 0.42, 0.38)
const CONFIRM: Array[StringName] = [&"jump", &"fire", &"interact", &"ui_accept"]
const ROW_HEIGHT := 16.0
const FONT_SIZE := 8

var options: Array[String] = []
## Baseline of the first row.
var first_row_y := 136.0
var cursor := 0
## An option has been taken and the screen is on its way out.
var leaving := false
## The options screen, while it's open on top of this one.
var options_menu: OptionsMenu


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Left on its default, a full-screen Control takes every mouse event as GUI
	# input, and none would reach _unhandled_input below.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	queue_redraw()


## Opens the options screen over this one.
func open_options() -> void:
	if options_menu:
		return
	options_menu = OptionsMenu.new()
	options_menu.closed.connect(_close_options)
	add_child(options_menu)


func _close_options() -> void:
	options_menu.queue_free()
	options_menu = null
	_on_options_closed()
	queue_redraw()


## Override to refresh anything the options might have changed.
func _on_options_closed() -> void:
	pass


## Override: act on a row. Return true if it leaves the screen, which stops it
## taking any more input.
func _on_chosen(_index: int) -> bool:
	return false


## Override to react to the cursor landing on another row.
func _on_cursor_moved() -> void:
	pass


## Taking input. The router ignores a request made while it's still fading the
## last scene in, so a choice made then would leave the screen stuck.
func is_listening() -> bool:
	var router := get_node_or_null(^"/root/SceneRouter")
	return not (leaving or options.is_empty() or options_menu != null or (router and router.is_busy()))


func _unhandled_input(event: InputEvent) -> void:
	if not is_listening():
		return
	# The mouse: pointing moves the cursor, a click on a row chooses it. A click
	# anywhere else does nothing, even though the button is also `fire`.
	if event is InputEventMouse:
		var row := row_at((make_input_local(event) as InputEventMouse).position)
		if row >= 0 and row != cursor:
			move_cursor(row)
		var click := event as InputEventMouseButton
		if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and row >= 0:
			get_viewport().set_input_as_handled()
			choose(row)
		return
	if event.is_echo() or not event.is_pressed():
		return
	if _is(event, [&"move_up", &"ui_up"]):
		move_cursor(cursor - 1)
	elif _is(event, [&"move_down", &"ui_down"]):
		move_cursor(cursor + 1)
	elif _is(event, CONFIRM):
		choose(cursor)
	else:
		return
	get_viewport().set_input_as_handled()


func _is(event: InputEvent, actions: Array) -> bool:
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false


func move_cursor(to: int) -> void:
	cursor = wrapi(to, 0, options.size())
	_on_cursor_moved()
	queue_redraw()


func choose(index: int) -> void:
	if leaving:
		return
	leaving = _on_chosen(index)
	queue_redraw()


## The row under a point, or -1.
func row_at(point: Vector2) -> int:
	if absf(point.x - size.x * 0.5) > 90.0:
		return -1
	var row := floori((point.y - (first_row_y - 11.0)) / ROW_HEIGHT)
	return row if row >= 0 and row < options.size() else -1


func draw_centred(text: String, y: float, font_size: int, colour: Color) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, colour)


func draw_options(warn_row := -1) -> void:
	for i in options.size():
		var selected := i == cursor
		var colour := TEXT
		if selected:
			colour = WARN if i == warn_row else CURSOR
		draw_centred("> %s <" % options[i] if selected else options[i], first_row_y + i * ROW_HEIGHT, FONT_SIZE, colour)
