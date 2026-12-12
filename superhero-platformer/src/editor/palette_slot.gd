class_name PaletteSlot
extends Control
## One square in the level editor's palette: the entry's picture, drawn the way
## the canvas draws it. Click to pick it. Hover for its name and what it does.

signal picked(entry_id: String)

const SIZE := Vector2(50, 50)

var entry: Dictionary
var theme_row := 0
var selected := false:
	set(value):
		selected = value
		queue_redraw()
## Why it can't be used yet, or "".
var unavailable := ""

var _hover := false


func setup(e: Dictionary, row: int, why: String) -> void:
	entry = e
	theme_row = row
	unavailable = why
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	tooltip_text = "%s\n%s" % [e["name"], e.get("tip", "")]
	if why != "":
		tooltip_text += "\n\nUNAVAILABLE: " + why
	name = "Slot_" + String(e["id"])
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		picked.emit(entry["id"])
		accept_event()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_MOUSE_ENTER:
			_hover = true
			queue_redraw()
		NOTIFICATION_MOUSE_EXIT:
			_hover = false
			queue_redraw()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	var bg := Color(0.1, 0.12, 0.19)
	if _hover:
		bg = Color(0.15, 0.18, 0.29)
	draw_rect(box, bg, true)
	EditorIcons.draw_entry_icon(self, entry, box.grow(-7.0), theme_row, unavailable != "")
	if unavailable != "":
		draw_line(Vector2(6, size.y - 6), Vector2(size.x - 6, 6), Color(1, 0.4, 0.4, 0.7), 2.0)
	if selected:
		draw_rect(box.grow(-1.0), Color(1.0, 0.85, 0.35), false, 2.0)
	elif _hover:
		draw_rect(box.grow(-1.0), Color(0.35, 0.75, 1.0), false, 1.0)
