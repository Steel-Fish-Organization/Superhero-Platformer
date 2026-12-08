class_name MenuScreen
extends Control
## A full-screen list of options: the title screen and game over. Up and down
## move, jump / fire / interact / Enter choose, and the mouse can point at a row
## and click it.
##
## A screen fills `options`, draws itself, and implements `_on_chosen(index)`.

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


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	queue_redraw()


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
	return not (leaving or options.is_empty() or (router and router.is_busy()))


func _process(_delta: float) -> void:
	if not is_listening():
		return
	if Input.is_action_just_pressed(&"move_up") or Input.is_action_just_pressed(&"ui_up"):
		move_cursor(cursor - 1)
	elif Input.is_action_just_pressed(&"move_down") or Input.is_action_just_pressed(&"ui_down"):
		move_cursor(cursor + 1)
	elif _confirmed():
		choose(cursor)


func _confirmed() -> bool:
	for action in CONFIRM:
		if InputMap.has_action(action) and Input.is_action_just_pressed(action):
			# The mouse button is also `fire`, but a click has to land on a row:
			# _input sees to those.
			if action == &"fire" and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				continue
			return true
	return false


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouse) or not is_listening():
		return
	var row := row_at((make_input_local(event) as InputEventMouse).position)
	if row < 0:
		return
	if row != cursor:
		move_cursor(row)
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		choose(row)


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
