class_name LevelEditor
extends Control
## The level editor: a Mario Maker style editor inside the game. Paint terrain,
## drop in enemies, items, gizmos, hazards and bosses, put items inside
## enemies, press Play to test from the start or from where you are, come back
## with F5 / Tab, save, and open it again later. See docs/level-editor.md.
##
## Opened from the title screen (LEVEL EDITOR, debug builds) or by running
## src/editor/level_editor.tscn on its own.
##
## The game draws at 432x240 scaled up; that's too small for an editor, so while
## it's open the window draws at full size (an integer share of it on a big
## screen), and goes back to the game's own scaling on the way out, including
## into a playtest, which looks exactly like the game.
##
## The pieces: EditorDocument (the level and every edit, with undo),
## LevelCanvas (the view), EditorCatalog (what can be placed), LevelCompiler
## (level -> playable scene), EditorPlaytest (play and come back),
## EditorValidator (the CHECKS list), LevelFiles (where files live).

const TITLE_SCENE := "res://src/ui/title_screen.tscn"
const PLAYTEST_SCRIPT := "res://src/editor/playtest_level.gd"
## Where the editor remembers the last file and the playtest options. Tests
## point it elsewhere.
static var prefs_path := "user://level_editor.cfg"
const FONT_SIZE := 14
## The smallest the editor lays itself out at, in its own pixels.
const MIN_SIZE := Vector2i(1152, 648)
const BG := Color(0.06, 0.07, 0.12)
const PANEL := Color(0.08, 0.09, 0.15)
const BORDER := Color(0.22, 0.3, 0.48)
const ACCENT := Color(0.35, 0.75, 1.0)
const TEXT := Color(0.85, 0.95, 1.0)
const DIM := Color(0.55, 0.6, 0.72)
const GOLD := Color(1.0, 0.85, 0.35)
const WARN := Color(1.0, 0.55, 0.45)
const OK_COLOUR := Color(0.45, 0.95, 0.55)
const TOOLS := [
	["pencil", "Pencil", "Pencil (B): paint, or place the selected thing. Click a placed thing to pick it up and drag it."],
	["eraser", "Erase", "Eraser (E): erase what you drag over. The right mouse button erases with any tool."],
	["rect", "Rect", "Rectangle (R): drag out a box to fill. Right-drag erases a box."],
	["fill", "Fill", "Bucket fill (G): fill the connected area under the mouse."],
	["pick", "Pick", "Eyedropper (I, or Alt+click): pick up what's under the mouse as the brush."],
	["select", "Select", "Select (V): click a thing to edit it in the inspector, drag to move it, Delete to remove it. Click hazards to set their timing."],
	["rooms", "Rooms", "Rooms (M): drag across screens to draw a camera room (one screen tall or wide); click a room to select it; click an edge inside a room to split it, or between two rooms to join them; right-click deletes; the + tabs on the sides grow the level."],
]
const ARRIVE_OPTIONS := [["", "First visit"], ["H", "Hero arrival"], ["N", "Neutral arrival"], ["D", "Dark arrival"]]
const UPGRADE_MODES := [["save", "My save's"], ["none", "None"], ["all", "All of them"]]

var doc: EditorDocument
var canvas: LevelCanvas
## Where the level is saved, or "" for a level that never has been.
var file_path := ""

# Tools and brush, read by the canvas.
var tool := "pencil"
var brush := "ground"
## A tile from another theme, picked with the eyedropper; (-1, -1) for the brush's own.
var brush_tile := Vector2i(-1, -1)
var category := "Terrain"
var selected_uid := -1
var selected_cells: Array = []
var hover_cell := Vector2i(-9999, -9999)
var hover_world := Vector2.ZERO
var drag_uid := -1
var rect_preview: Variant = null
var rect_erasing := false
## The Rooms tool: the room being dragged out ({"rect": Rect2i in screens,
## "grows": bool} or null), the screen edge under the mouse ({"a", "b",
## "action": "split" / "join"} or null), the + tab under the mouse ("left"...
## or ""), and the selected room (a screen in it, or (-1, -1)).
var room_preview: Variant = null
var room_edge: Variant = null
var room_handle := ""
var selected_room := Vector2i(-1, -1)
var play_options := {"infinite_lives": true, "arrive_as": "", "upgrades": "save", "run_arrive": "N"}
## What the last check found.
var problems: Array[Dictionary] = []
## The last playtest's result, for the tests.
var last_result := {}

var _stroke := {}
var _last_paint_tool := "pencil"
var _inspector_lock := false
var _checks_queued := false
var _inspector_queued := false
var _scale_saved := {}

# UI
var _tool_buttons := {}
var _category_buttons := {}
var _slots: Array[PaletteSlot] = []
var _palette_grid: GridContainer
var _brush_label: Label
var _theme_option: OptionButton
var _inspector: VBoxContainer
var _checks: VBoxContainer
var _checks_title: Label
var _status: Label
## "Converted from 8 px" while a converted level hasn't been saved yet.
var _notice: Label
var _file_label: Label
var _zoom_label: Label
var _toast: PanelContainer
var _toast_label: Label
var _toast_tween: Tween
var _dialog_layer: Control
var _dialog_panel: PanelContainer
var _dialog_on_cancel: Callable
var _help: Control
var _undo_button: Button
var _redo_button: Button
var _file_menu: MenuButton
var _view_menu: MenuButton
var _music_preview: AudioStreamPlayer


# ---------------------------------------------------------------------------
# set-up
# ---------------------------------------------------------------------------
func _enter_tree() -> void:
	_apply_editor_scale()


func _exit_tree() -> void:
	_restore_scale()


## Closing the window doesn't wait for a save, so unsaved work goes to the
## backup folder (LevelFiles.BACKUP_DIR) on the way out.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and doc and doc.dirty:
		_store_view()
		LevelFiles.backup(doc.level, file_path.get_file().get_basename() if file_path != "" else "")


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	theme = _make_theme()
	doc = EditorDocument.new()
	doc.changed.connect(_on_doc_changed)
	_build_ui()
	_load_prefs()
	var last := String(_prefs.get_value("editor", "last_file", ""))
	if last != "" and FileAccess.file_exists(last) and open_file(last):
		pass
	else:
		new_level()
	_select_category("Terrain")
	set_brush("ground")
	set_tool("pencil")


## The window draws at full size (or a whole share of it on a big screen) while
## the editor's open, so its text is crisp and readable.
func _apply_editor_scale() -> void:
	var w := get_window()
	if w == null:
		return
	_scale_saved = {"mode": w.content_scale_mode, "aspect": w.content_scale_aspect,
		"size": w.content_scale_size, "factor": w.content_scale_factor}
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	w.content_scale_factor = 1.0
	_fit_window()
	if not w.size_changed.is_connected(_fit_window):
		w.size_changed.connect(_fit_window)


func _fit_window() -> void:
	var w := get_window()
	if w == null:
		return
	var px := w.size
	if px.y <= 0 or px.x <= 0:
		px = Vector2i(1296, 720)
	var k := maxi(1, floori(px.y / 700.0))
	# A small window draws the editor smaller rather than squeezing its layout.
	w.content_scale_size = Vector2i(maxi(px.x / k, MIN_SIZE.x), maxi(px.y / k, MIN_SIZE.y))


func _restore_scale() -> void:
	var w := get_window()
	if w == null or _scale_saved.is_empty():
		return
	if w.size_changed.is_connected(_fit_window):
		w.size_changed.disconnect(_fit_window)
	w.content_scale_mode = _scale_saved["mode"]
	w.content_scale_aspect = _scale_saved["aspect"]
	w.content_scale_size = _scale_saved["size"]
	w.content_scale_factor = _scale_saved["factor"]


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = ThemeDB.fallback_font
	t.default_font_size = FONT_SIZE
	var normal := _box(Color(0.12, 0.14, 0.22), BORDER)
	var hover := _box(Color(0.16, 0.19, 0.3), ACCENT)
	var pressed := _box(Color(0.24, 0.21, 0.1), GOLD)
	var disabled := _box(Color(0.09, 0.1, 0.15), Color(0.16, 0.18, 0.26))
	for cls in ["Button", "OptionButton", "MenuButton", "CheckBox"]:
		t.set_stylebox("normal", cls, normal if cls != "CheckBox" else StyleBoxEmpty.new())
		t.set_stylebox("hover", cls, hover if cls != "CheckBox" else StyleBoxEmpty.new())
		t.set_stylebox("pressed", cls, pressed if cls != "CheckBox" else StyleBoxEmpty.new())
		t.set_stylebox("hover_pressed", cls, pressed if cls != "CheckBox" else StyleBoxEmpty.new())
		t.set_stylebox("disabled", cls, disabled if cls != "CheckBox" else StyleBoxEmpty.new())
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, GOLD)
		t.set_color("font_hover_pressed_color", cls, GOLD)
		t.set_color("font_disabled_color", cls, Color(0.4, 0.43, 0.52))
	t.set_stylebox("panel", "PanelContainer", _box(PANEL, BORDER, 0))
	t.set_stylebox("panel", "Panel", _box(PANEL, BORDER, 0))
	t.set_color("font_color", "Label", TEXT)
	var field := _box(Color(0.04, 0.05, 0.09), BORDER)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", _box(Color(0.04, 0.05, 0.09), ACCENT))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("panel", "ItemList", field)
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_color("font_color", "ItemList", TEXT)
	t.set_color("font_selected_color", "ItemList", GOLD)
	t.set_stylebox("selected", "ItemList", _box(Color(0.2, 0.18, 0.1), GOLD))
	t.set_stylebox("selected_focus", "ItemList", _box(Color(0.2, 0.18, 0.1), GOLD))
	t.set_stylebox("panel", "PopupMenu", _box(Color(0.07, 0.08, 0.13), ACCENT))
	t.set_stylebox("hover", "PopupMenu", _box(Color(0.2, 0.18, 0.1), GOLD))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", GOLD)
	t.set_stylebox("panel", "TooltipPanel", _box(Color(0.04, 0.05, 0.09, 0.97), ACCENT))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 13)
	return t


func _box(fill: Color, edge: Color, margin := 6) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = edge
	b.set_border_width_all(1)
	b.set_content_margin_all(margin)
	b.content_margin_top = maxf(margin - 2, 0)
	b.content_margin_bottom = maxf(margin - 2, 0)
	return b


# ---------------------------------------------------------------------------
# building the screen
# ---------------------------------------------------------------------------
func _build_ui() -> void:
	var back := ColorRect.new()
	back.color = BG
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	var main := VBoxContainer.new()
	main.name = "Main"
	main.set_anchors_preset(Control.PRESET_FULL_RECT)
	main.add_theme_constant_override("separation", 0)
	add_child(main)
	main.add_child(_build_top_bar())
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 0)
	main.add_child(middle)
	middle.add_child(_build_palette())
	canvas = LevelCanvas.new()
	canvas.name = "Canvas"
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.doc = doc
	canvas.editor = self
	canvas.pointer.connect(_on_pointer)
	canvas.view_changed.connect(_update_status)
	canvas.mouse_exited.connect(func() -> void:
		hover_cell = Vector2i(-9999, -9999)
		canvas.redraw_guides())
	middle.add_child(canvas)
	middle.add_child(_build_side())
	main.add_child(_build_status_bar())
	_build_toast()
	_build_dialog_layer()
	_build_help()
	_music_preview = AudioStreamPlayer.new()
	_music_preview.bus = &"Music"
	add_child(_music_preview)


func _button(text: String, tip: String, action: Callable, toggle := false) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = toggle
	b.custom_minimum_size = Vector2(0, 30)
	if action.is_valid():
		b.pressed.connect(action)
	return b


func _build_top_bar() -> Control:
	var bar := PanelContainer.new()
	bar.name = "TopBar"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	bar.add_child(row)
	_file_menu = MenuButton.new()
	_file_menu.name = "FileMenu"
	_file_menu.text = "File"
	_file_menu.flat = false
	_file_menu.focus_mode = Control.FOCUS_NONE
	_file_menu.custom_minimum_size = Vector2(56, 30)
	_file_menu.tooltip_text = "New, open, save, export, put on a route, import a stage, re-export all, exit"
	var fp := _file_menu.get_popup()
	fp.add_item("New level  (Ctrl+N)", 0)
	fp.add_item("Open...  (Ctrl+O)", 1)
	fp.add_item("Save  (Ctrl+S)", 2)
	fp.add_item("Save as...  (Ctrl+Shift+S)", 3)
	fp.add_separator()
	fp.add_item("Export to stage...", 4)
	fp.add_item("Stage: export & add to route...", 6)
	fp.add_separator()
	fp.add_item("Import stage...", 7)
	fp.add_item("Re-export all stages...", 8)
	fp.add_separator()
	fp.add_item("Exit to title  (Ctrl+Q)", 5)
	fp.id_pressed.connect(_on_file_menu)
	row.add_child(_file_menu)
	_undo_button = _button("Undo", "Undo (Ctrl+Z)", undo)
	_undo_button.name = "Undo"
	row.add_child(_undo_button)
	_redo_button = _button("Redo", "Redo (Ctrl+Y)", redo)
	_redo_button.name = "Redo"
	row.add_child(_redo_button)
	row.add_child(VSeparator.new())
	var group := ButtonGroup.new()
	for t in TOOLS:
		var b := _button(t[1], t[2], set_tool.bind(t[0]), true)
		b.name = "Tool_" + t[0]
		b.button_group = group
		b.custom_minimum_size.x = 58
		_tool_buttons[t[0]] = b
		row.add_child(b)
	row.add_child(VSeparator.new())
	_theme_option = OptionButton.new()
	_theme_option.name = "Theme"
	_theme_option.focus_mode = Control.FOCUS_NONE
	_theme_option.tooltip_text = "The level's theme: its terrain tiles and backdrop. Switching moves the level's tiles to the new theme."
	for i in EditorCatalog.THEMES.size():
		_theme_option.add_item(EditorCatalog.THEME_NAMES[i], i)
	_theme_option.item_selected.connect(func(i: int) -> void: set_level_theme(EditorCatalog.THEMES[i]))
	row.add_child(_theme_option)
	_view_menu = MenuButton.new()
	_view_menu.name = "ViewMenu"
	_view_menu.text = "View"
	_view_menu.flat = false
	_view_menu.focus_mode = Control.FOCUS_NONE
	_view_menu.custom_minimum_size = Vector2(56, 30)
	var vp := _view_menu.get_popup()
	vp.add_check_item("Grid  (Ctrl+G)", 0)
	vp.set_item_checked(0, true)
	vp.add_check_item("Room outlines", 1)
	vp.set_item_checked(1, true)
	vp.add_separator()
	vp.add_item("Go to start  (Home)", 2)
	vp.add_item("Fit whole level  (F)", 3)
	vp.add_item("Zoom in  (+)", 4)
	vp.add_item("Zoom out  (-)", 5)
	vp.id_pressed.connect(_on_view_menu)
	row.add_child(_view_menu)
	var settings := _button("Level", "Level settings: name, id, theme, music, size in screens, playtest options", open_settings)
	settings.name = "LevelSettings"
	row.add_child(settings)
	var stage := _button("Stage", "Put this level in the game: its place on the route, where each outcome leads, its outro; Export & add to route; Play in run", open_stage_panel)
	stage.name = "StagePanel"
	row.add_child(stage)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var play := _button("> Play", "Play from the start (F5). F5 or Tab comes back.", play_from_start)
	play.name = "Play"
	play.add_theme_color_override("font_color", OK_COLOUR)
	row.add_child(play)
	var here := _button("> From here", "Play from the cell under the mouse, or the middle of the view (F6). F5 or Tab comes back.", play_from_here)
	here.name = "PlayHere"
	here.add_theme_color_override("font_color", OK_COLOUR)
	row.add_child(here)
	var help := _button("?", "Controls and shortcuts (F1)", toggle_help)
	help.name = "Help"
	help.custom_minimum_size.x = 30
	row.add_child(help)
	return bar


func _build_palette() -> Control:
	var panel := PanelContainer.new()
	panel.name = "Palette"
	panel.custom_minimum_size = Vector2(238, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := Label.new()
	title.text = "PALETTE"
	title.add_theme_color_override("font_color", DIM)
	box.add_child(title)
	var cats := GridContainer.new()
	cats.columns = 2
	cats.add_theme_constant_override("h_separation", 4)
	cats.add_theme_constant_override("v_separation", 4)
	box.add_child(cats)
	var i := 1
	for cat in EditorCatalog.CATEGORIES:
		var b := _button(cat, "%s (%d)" % [cat, i], _select_category.bind(cat), true)
		b.name = "Cat_" + cat
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 28)
		_category_buttons[cat] = b
		cats.add_child(b)
		i += 1
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_palette_grid = GridContainer.new()
	_palette_grid.name = "Slots"
	_palette_grid.columns = 4
	_palette_grid.add_theme_constant_override("h_separation", 4)
	_palette_grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(_palette_grid)
	_brush_label = Label.new()
	_brush_label.name = "BrushInfo"
	_brush_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_brush_label.custom_minimum_size = Vector2(220, 96)
	_brush_label.add_theme_font_size_override("font_size", 13)
	box.add_child(_brush_label)
	return panel


func _build_side() -> Control:
	var panel := PanelContainer.new()
	panel.name = "Side"
	panel.custom_minimum_size = Vector2(262, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := Label.new()
	title.text = "INSPECTOR"
	title.add_theme_color_override("font_color", DIM)
	box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.4
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_inspector = VBoxContainer.new()
	_inspector.name = "Inspector"
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector.add_theme_constant_override("separation", 6)
	scroll.add_child(_inspector)
	box.add_child(HSeparator.new())
	_checks_title = Label.new()
	_checks_title.text = "CHECKS"
	_checks_title.add_theme_color_override("font_color", DIM)
	box.add_child(_checks_title)
	var cscroll := ScrollContainer.new()
	cscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(cscroll)
	_checks = VBoxContainer.new()
	_checks.name = "Checks"
	_checks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cscroll.add_child(_checks)
	return panel


func _build_status_bar() -> Control:
	var bar := PanelContainer.new()
	bar.name = "StatusBar"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	bar.add_child(row)
	_status = Label.new()
	_status.name = "Status"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.add_theme_font_size_override("font_size", 13)
	_status.clip_text = true
	row.add_child(_status)
	_notice = Label.new()
	_notice.name = "Notice"
	_notice.add_theme_font_size_override("font_size", 13)
	_notice.add_theme_color_override("font_color", GOLD)
	_notice.text = "Converted from the old 8 px grid: check it over, then save"
	_notice.visible = false
	row.add_child(_notice)
	_zoom_label = Label.new()
	_zoom_label.add_theme_font_size_override("font_size", 13)
	_zoom_label.add_theme_color_override("font_color", DIM)
	row.add_child(_zoom_label)
	_file_label = Label.new()
	_file_label.name = "FileLabel"
	_file_label.add_theme_font_size_override("font_size", 13)
	row.add_child(_file_label)
	return bar


func _build_toast() -> void:
	_toast = PanelContainer.new()
	_toast.name = "Toast"
	_toast.add_theme_stylebox_override("panel", _box(Color(0.04, 0.05, 0.09, 0.95), GOLD, 10))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label = Label.new()
	_toast_label.add_theme_color_override("font_color", GOLD)
	_toast.add_child(_toast_label)
	_toast.modulate.a = 0.0
	_toast.z_index = 90
	add_child(_toast)


func _build_dialog_layer() -> void:
	_dialog_layer = Control.new()
	_dialog_layer.name = "Dialogs"
	_dialog_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog_layer.visible = false
	_dialog_layer.z_index = 100
	add_child(_dialog_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialog_layer.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog_layer.add_child(centre)
	_dialog_panel = PanelContainer.new()
	_dialog_panel.add_theme_stylebox_override("panel", _box(Color(0.07, 0.08, 0.13), ACCENT, 16))
	centre.add_child(_dialog_panel)


func _build_help() -> void:
	_help = Control.new()
	_help.name = "HelpOverlay"
	_help.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help.visible = false
	_help.z_index = 100
	add_child(_help)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			toggle_help())
	_help.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0.06, 0.07, 0.12), ACCENT, 18))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "LEVEL EDITOR  -  CONTROLS"
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_font_size_override("font_size", 18)
	box.add_child(title)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	box.add_child(cols)
	for text in [HELP_LEFT, HELP_RIGHT]:
		var label := Label.new()
		label.text = text
		label.add_theme_font_size_override("font_size", 13)
		cols.add_child(label)
	var foot := Label.new()
	foot.text = "Hover anything in the palette or the top bar for what it does.   F1, Escape or a click closes this."
	foot.add_theme_color_override("font_color", DIM)
	foot.add_theme_font_size_override("font_size", 12)
	box.add_child(foot)


const HELP_LEFT := """MOUSE
  Left click / drag      use the tool
  Right click / drag     erase (any tool)
  Alt + click            eyedropper
  Middle drag            pan
  Space + drag           pan
  Wheel                  zoom about the mouse
  Shift + wheel          pan sideways

TOOLS
  B  Pencil      paint, place, drag things to move
  E  Eraser
  R  Rectangle   drag a box (right-drag erases one)
  G  Bucket fill
  I  Eyedropper
  V  Select      edit a thing / a hazard's timing
  M  Rooms       draw camera rooms, split, join,
                grow the level with the + tabs

ITEMS INTO ENEMIES
  Pick an item, click an enemy: it carries it and
  drops it when it dies. Click again to swap it;
  clear it in the inspector."""

const HELP_RIGHT := """KEYS
  Arrows / WASD          pan
  + / -                  zoom          F  fit level
  Home / H               go to the start
  1 - 7                  palette category
  [  ]                   previous / next in palette
  Delete                 remove the selected thing
  Ctrl+D                 duplicate it one cell over
  Escape                 drop the selection
  Ctrl+Z / Ctrl+Y        undo / redo
  Ctrl+S                 save   (Ctrl+Shift+S save as)
  Ctrl+O / Ctrl+N        open / new
  Ctrl+G                 grid on / off
  Ctrl+Q                 exit to the title screen

PLAYTEST
  F5                     play from the start
  F6                     play from the mouse
  F5 / Tab               (while playing) back here
  Pause menu             BACK TO EDITOR
  The goal, or running out of lives, comes back too.
  A playtest never changes your save."""


# ---------------------------------------------------------------------------
# the level
# ---------------------------------------------------------------------------
## A fresh level, Mario Maker style: some ground, the start and a goal.
func new_level() -> void:
	var level := EditorLevel.new()
	var d := EditorDocument.new(level)
	# Two screens of ground, two tiles deep, along the bottom.
	var w := EditorLevel.SCREEN.x * 2
	var floor_y := EditorLevel.SCREEN.y - 2
	d.fill_rect("ground", Rect2i(0, floor_y, w, 2))
	d.place("start", Vector2i(2, floor_y - 1))
	d.place("goal", Vector2i(w - 4, floor_y - 1))
	_take_level(level, "")
	toast("New level")


func _take_level(level: EditorLevel, path: String) -> void:
	doc.replace_level(level)
	file_path = path
	selected_uid = -1
	selected_cells = []
	_theme_option.select(level.theme_row())
	canvas.rebuild()
	_restore_view()
	_rebuild_palette()
	_refresh_inspector()
	_run_checks()
	_update_status()
	if level.converted_from_8px:
		toast("Converted from the old 8 px grid -- check it over")


func _on_doc_changed() -> void:
	canvas.sync()
	doc.take_touched()
	if doc.level.object_by_uid(selected_uid).is_empty():
		selected_uid = -1
	selected_cells = selected_cells.filter(func(c: Vector2i) -> bool: return doc.level.hazards.has(c))
	if not _inspector_lock:
		_refresh_inspector()
	_queue_checks()
	_update_status()


func _sync_stroke() -> void:
	canvas.sync_cells(doc.take_touched())


func undo() -> void:
	if _stroke.is_empty() and doc.undo():
		toast("Undo")


func redo() -> void:
	if _stroke.is_empty() and doc.redo():
		toast("Redo")


func set_level_theme(theme_name: String) -> void:
	if theme_name == doc.level.theme:
		return
	doc.set_theme(theme_name)
	_theme_option.select(doc.level.theme_row())
	_rebuild_palette()
	if not EditorCatalog.theme_available(theme_name):
		toast("The %s tiles aren't in the tileset yet; drawn with greybox ones." % theme_name)


# ---------------------------------------------------------------------------
# palette and tools
# ---------------------------------------------------------------------------
func _select_category(cat: String) -> void:
	category = cat
	for c in _category_buttons:
		_category_buttons[c].set_pressed_no_signal(c == cat)
	_rebuild_palette()


func _rebuild_palette() -> void:
	for slot in _slots:
		slot.queue_free()
	_slots.clear()
	for e in EditorCatalog.in_category(category):
		var slot := PaletteSlot.new()
		slot.setup(e, doc.level.theme_row(), EditorCatalog.unavailable_reason(e, doc.level.theme))
		slot.selected = e["id"] == brush
		slot.picked.connect(_on_slot_picked)
		_palette_grid.add_child(slot)
		_slots.append(slot)
	_update_brush_label()


func _on_slot_picked(id: String) -> void:
	set_brush(id)
	if tool in ["eraser", "pick", "select", "rooms"]:
		set_tool(_last_paint_tool)


func slot_for(id: String) -> PaletteSlot:
	for slot in _slots:
		if slot.entry["id"] == id:
			return slot
	return null


func set_brush(id: String, tile := Vector2i(-1, -1)) -> void:
	var e := EditorCatalog.entry(id)
	if e.is_empty():
		return
	brush = id
	brush_tile = tile
	if e["cat"] != category:
		_select_category(e["cat"])
	for slot in _slots:
		slot.selected = slot.entry["id"] == id
	_update_brush_label()
	if selected_uid < 0 and selected_cells.is_empty():
		_refresh_inspector()
	canvas.redraw_guides()


func _update_brush_label() -> void:
	if _brush_label == null:
		return
	var e := EditorCatalog.entry(brush)
	if e.is_empty():
		return
	var why := EditorCatalog.unavailable_reason(e, doc.level.theme)
	var text: String = e["name"].to_upper()
	if brush_tile.x >= 0:
		text += "  (from the %s theme)" % EditorCatalog.THEMES[clampi(brush_tile.y, 0, 5)]
	text += "\n" + String(e.get("tip", ""))
	if why != "":
		text += "\nUnavailable: " + why
	_brush_label.text = text


func set_tool(id: String) -> void:
	if not _tool_buttons.has(id):
		return
	tool = id
	if id in ["pencil", "rect", "fill"]:
		_last_paint_tool = id
	for t in _tool_buttons:
		_tool_buttons[t].set_pressed_no_signal(t == id)
	room_preview = null
	room_edge = null
	room_handle = ""
	if id != "rooms":
		selected_room = Vector2i(-1, -1)
	_refresh_inspector()
	if canvas:
		canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW if id in ["select", "rooms"] else Control.CURSOR_CROSS
		canvas.redraw_guides()
	_update_status()


func _cycle_brush(step: int) -> void:
	var list := EditorCatalog.in_category(category)
	if list.is_empty():
		return
	var i := 0
	for j in list.size():
		if list[j]["id"] == brush:
			i = j
	set_brush(list[wrapi(i + step, 0, list.size())]["id"])


# ---------------------------------------------------------------------------
# the mouse on the canvas
# ---------------------------------------------------------------------------
func _on_pointer(event: InputEvent, cell: Vector2i, world: Vector2) -> void:
	hover_cell = cell
	hover_world = world
	var mb := event as InputEventMouseButton
	if mb:
		if mb.pressed and _stroke.is_empty():
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_press(cell, world, mb.alt_pressed)
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_press_erase(cell, world)
		elif not mb.pressed and not _stroke.is_empty() and mb.button_index == _stroke.get("button", -1):
			_release(cell, world)
	elif event is InputEventMouseMotion:
		_drag(cell, world)
		if tool == "rooms" and _stroke.is_empty():
			room_handle = canvas.handle_at(world)
			room_edge = null if room_handle != "" else _room_edge_at(world)
	_update_status()
	canvas.redraw_guides()


func _press(cell: Vector2i, world: Vector2, alt: bool) -> void:
	if tool == "rooms":
		_room_press(cell, world)
		return
	if alt or tool == "pick":
		pick_at(cell, world)
		if tool == "pick":
			set_tool(_last_paint_tool)
		return
	if tool == "select":
		_select_at(cell, world)
		return
	if tool == "eraser":
		_begin_erase(cell, world, MOUSE_BUTTON_LEFT)
		return
	var e := EditorCatalog.entry(brush)
	var why := EditorCatalog.unavailable_reason(e, doc.level.theme)
	if e["kind"] == "object":
		_place_or_grab(cell, world, why)
		return
	if why != "":
		toast(why)
		return
	if not doc.level.in_bounds(cell):
		return
	match tool:
		"fill":
			var n := doc.bucket_fill(brush, cell, brush_tile)
			toast("Filled %d cells" % n)
		"rect":
			_stroke = {"kind": "rect", "start": cell, "button": MOUSE_BUTTON_LEFT}
			rect_preview = Rect2i(cell, Vector2i.ONE)
			rect_erasing = false
		_:
			if e["kind"] == "bg_fill":
				doc.fill_screen_background(EditorLevel.screen_of(cell), Vector2i(e["col"], doc.level.theme_row()))
				return
			doc.begin()
			doc.paint(brush, cell, brush_tile)
			_sync_stroke()
			_stroke = {"kind": "paint", "last": cell, "button": MOUSE_BUTTON_LEFT}


## Placing a thing: on an enemy with an item, the item goes inside; on any
## other thing, it's picked up to drag; on nothing, the thing goes down (and
## can be dragged into place before letting go).
func _place_or_grab(cell: Vector2i, world: Vector2, why: String) -> void:
	var hit := object_at(world)
	if not hit.is_empty():
		if EditorCatalog.carriable(brush) and EditorCatalog.is_enemy(hit["type"]):
			doc.put_item_in(hit["uid"], brush)
			_select(hit["uid"])
			toast("%s now carries: %s" % [EditorCatalog.entry(hit["type"])["name"], EditorCatalog.entry(brush)["name"]])
			return
		_select(hit["uid"])
		_begin_move(hit, cell)
		return
	if why != "":
		toast(why)
		return
	if not doc.level.in_bounds(cell):
		return
	doc.begin()
	var placed_boss_room := EditorCatalog.is_boss(brush) and doc.level.boss_in_screen(EditorLevel.screen_of(cell)).is_empty()
	var obj := doc.place(brush, cell)
	if obj.is_empty():
		doc.commit()
		return
	_select(obj["uid"])
	_stroke = {"kind": "move", "uid": obj["uid"], "grab": Vector2i.ZERO, "button": MOUSE_BUTTON_LEFT, "open": true}
	drag_uid = obj["uid"]
	canvas.sync()
	if placed_boss_room:
		toast("This screen is now a boss room")


func _begin_move(obj: Dictionary, cell: Vector2i) -> void:
	doc.begin()
	_stroke = {"kind": "move", "uid": obj["uid"], "grab": cell - (obj["cell"] as Vector2i), "button": MOUSE_BUTTON_LEFT}
	drag_uid = obj["uid"]


func _press_erase(cell: Vector2i, world: Vector2) -> void:
	if tool == "rooms":
		_room_delete_at(world)
		return
	if tool == "rect":
		_stroke = {"kind": "rect", "start": cell, "button": MOUSE_BUTTON_RIGHT}
		rect_preview = Rect2i(cell, Vector2i.ONE)
		rect_erasing = true
		return
	_begin_erase(cell, world, MOUSE_BUTTON_RIGHT)


func _begin_erase(cell: Vector2i, world: Vector2, button: int) -> void:
	var e := EditorCatalog.entry(brush)
	if e.get("kind", "") == "bg_fill" and tool != "eraser" or (tool == "eraser" and e.get("kind", "") == "bg_fill"):
		doc.clear_screen_background(EditorLevel.screen_of(cell))
		toast("Screen background cleared")
		return
	# What the stroke erases is settled by what's under the first click, so a
	# drag doesn't take the back wall in one place and the floor in the next.
	var mode := "bg"
	if not object_at(world).is_empty():
		mode = "objects"
	elif _front_at(cell):
		mode = "front"
	elif e.get("cat", "") != "Background" and not doc.level.background.has(cell):
		mode = "front"
	doc.begin()
	_stroke = {"kind": "erase", "mode": mode, "last": cell, "button": button}
	_erase_at(cell, world, mode)


func _front_at(cell: Vector2i) -> bool:
	for layer in ["tiles", "hazards", "water", "currents"]:
		if (doc.level.get(layer) as Dictionary).has(cell):
			return true
	return false


func _erase_at(cell: Vector2i, world: Vector2, mode: String) -> void:
	match mode:
		"objects":
			var hit := object_at(world)
			if not hit.is_empty():
				doc.remove_object(hit["uid"])
				canvas.sync()
		"front":
			doc.erase_cell(cell, "front")
		"bg":
			doc.erase_cell(cell, "bg")
	_sync_stroke()


func _drag(cell: Vector2i, world: Vector2) -> void:
	if _stroke.is_empty():
		return
	match _stroke["kind"]:
		"paint":
			for c in _line(_stroke["last"], cell):
				doc.paint(brush, c, brush_tile)
			_stroke["last"] = cell
			_sync_stroke()
		"erase":
			if _stroke["mode"] == "objects":
				_erase_at(cell, world, "objects")
			else:
				for c in _line(_stroke["last"], cell):
					_erase_at(c, world, _stroke["mode"])
			_stroke["last"] = cell
		"move":
			if doc.move_object(_stroke["uid"], cell - (_stroke["grab"] as Vector2i)):
				canvas.sync()
				_refresh_inspector()
		"rect":
			var start: Vector2i = _stroke["start"]
			rect_preview = Rect2i(Vector2i(mini(start.x, cell.x), mini(start.y, cell.y)),
				(start - cell).abs() + Vector2i.ONE)
		"room":
			if not _stroke["moved"] and (world - (_stroke["from"] as Vector2)).length() * canvas.zoom > 6.0:
				_stroke["moved"] = true
			if _stroke["moved"]:
				room_preview = _room_drag_rect(_stroke["start"], screen_at(world))


func _release(cell: Vector2i, world: Vector2) -> void:
	var stroke := _stroke
	_stroke = {}
	drag_uid = -1
	match stroke["kind"]:
		"paint", "erase", "move":
			doc.commit()
		"rect":
			var r: Rect2i = rect_preview
			rect_preview = null
			if stroke["button"] == MOUSE_BUTTON_RIGHT:
				doc.begin()
				var bg_only: bool = EditorCatalog.entry(brush).get("cat", "") == "Background"
				if not bg_only:
					for obj in doc.level.objects.duplicate():
						if r.has_point(obj["cell"]):
							doc.remove_object(obj["uid"])
				doc.erase_rect(r, "bg" if bg_only else "front")
				doc.commit()
			else:
				doc.fill_rect(brush, r, brush_tile)
		"room":
			_room_release(stroke, world)
	canvas.sync()


## The cells on a line between two cells, the second included.
static func _line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var d := b - a
	var n := maxi(absi(d.x), absi(d.y))
	if n == 0:
		return [b]
	for i in range(1, n + 1):
		out.append(a + Vector2i(roundi(d.x * float(i) / n), roundi(d.y * float(i) / n)))
	return out


## The thing drawn under a level point, topmost first, or {}.
func object_at(world: Vector2) -> Dictionary:
	var objs := doc.level.objects
	for i in range(objs.size() - 1, -1, -1):
		var obj: Dictionary = objs[i]
		var r := EditorIcons.object_rect(obj["type"], EditorCatalog.full_props(obj))
		var box := Rect2(EditorCatalog.object_position(obj) + r.position, r.size).grow(1.0)
		if box.has_point(world):
			return obj
	return {}


func _select(uid: int) -> void:
	selected_uid = uid
	selected_cells = []
	_refresh_inspector()
	canvas.redraw_guides()


func _select_at(cell: Vector2i, world: Vector2) -> void:
	var hit := object_at(world)
	if not hit.is_empty():
		_select(hit["uid"])
		_begin_move(hit, cell)
		return
	selected_uid = -1
	selected_cells = doc.hazard_strip_cells(cell)
	_refresh_inspector()
	canvas.redraw_guides()


func delete_selection() -> void:
	if tool == "rooms":
		var room := selected_room_info()
		if not room.is_empty():
			_delete_room(room)
		return
	if selected_uid >= 0:
		doc.remove_object(selected_uid)
		selected_uid = -1
		_refresh_inspector()
	elif not selected_cells.is_empty():
		doc.begin()
		for c in selected_cells:
			doc.set_cell("hazards", c, null)
		doc.commit()
		selected_cells = []
		_refresh_inspector()


func duplicate_selection() -> void:
	var obj := doc.level.object_by_uid(selected_uid)
	if obj.is_empty() or EditorCatalog.entry(obj["type"]).get("unique", false) or EditorCatalog.is_boss(obj["type"]):
		return
	var props: Dictionary = (obj["props"] as Dictionary).duplicate(true)
	props.erase("node_name")
	var copy := doc.place(obj["type"], obj["cell"] + Vector2i(1, 0), props)
	if not copy.is_empty():
		_select(copy["uid"])


## The eyedropper: whatever is under the mouse becomes the brush.
func pick_at(cell: Vector2i, world: Vector2) -> void:
	var hit := object_at(world)
	if not hit.is_empty():
		set_brush(hit["type"])
		return
	var level := doc.level
	if level.tiles.has(cell):
		var t: Vector2i = level.tiles[cell]
		var ids := {0: "ground", 1: "ground", 2: "ladder", 3: "ladder", 4: "oneway", 6: "breakable", 7: "solid_alt", 9: "decor"}
		set_brush(ids.get(t.x, "solid"), Vector2i(-1, -1) if t.y == level.theme_row() else t)
	elif level.hazards.has(cell):
		set_brush(level.hazards[cell]["look"])
	elif level.water.has(cell):
		set_brush("water")
	elif level.currents.has(cell):
		set_brush("current_" + String(level.currents[cell]))
	elif level.background.has(cell):
		var t: Vector2i = level.background[cell]
		set_brush("bg_alt" if t.x == EditorCatalog.BG_ALT else "bg", Vector2i(-1, -1) if t.y == level.theme_row() else t)
	else:
		return
	toast("Picked: " + EditorCatalog.entry(brush)["name"])


# rooms ----------------------------------------------------------------------
## The status bar's line for the Rooms tool.
const ROOMS_HINT := "Rooms: drag across screens to draw a room  -  click a room to select it  -  click an edge to split or join  -  right-click deletes  -  + tabs grow the level"
const SCREEN_PX := Vector2(EditorLevel.SCREEN * Grid.T)


## The screen under a level point, inside the level or not.
static func screen_at(world: Vector2) -> Vector2i:
	return Vector2i(floori(world.x / SCREEN_PX.x), floori(world.y / SCREEN_PX.y))


## The room selected with the Rooms tool (one of compute_rooms()), or {}.
func selected_room_info() -> Dictionary:
	if selected_room.x < 0:
		return {}
	return EditorLevel.room_of_screen(canvas.rooms(), selected_room)


func _select_room(screen: Vector2i) -> void:
	selected_room = screen
	_refresh_inspector()
	canvas.redraw_guides()


## The screen edge near a level point, and what clicking it would do: split
## the room it runs through, or join the two rooms either side. Null if
## neither.
func _room_edge_at(world: Vector2) -> Variant:
	var tol := maxf(10.0 / canvas.zoom, 2.0)
	var best: Variant = null
	var best_d := tol
	var sx := roundi(world.x / SCREEN_PX.x)
	var dx := absf(world.x - sx * SCREEN_PX.x)
	if dx < best_d:
		var y := floori(world.y / SCREEN_PX.y)
		best = {"a": Vector2i(sx - 1, y), "b": Vector2i(sx, y)}
		best_d = dx
	var sy := roundi(world.y / SCREEN_PX.y)
	var dy := absf(world.y - sy * SCREEN_PX.y)
	if dy < best_d:
		var x := floori(world.x / SCREEN_PX.x)
		best = {"a": Vector2i(x, sy - 1), "b": Vector2i(x, sy)}
	if best == null:
		return null
	var a: Vector2i = best["a"]
	var b: Vector2i = best["b"]
	if not doc.level.screen_in_bounds(a) or not doc.level.screen_in_bounds(b):
		return null
	var ra := EditorLevel.room_of_screen(canvas.rooms(), a)
	var rb := EditorLevel.room_of_screen(canvas.rooms(), b)
	if not ra.is_empty() and not rb.is_empty() and ra["cell"] == rb["cell"]:
		if ra["kind"] == "boss":
			return null
		best["action"] = "split"
		best["room"] = ra
	elif EditorDocument.can_merge(ra, rb):
		best["action"] = "join"
		best["room"] = ra
		best["other"] = rb
	else:
		return null
	return best


## The rectangle a drag from screen `a` to screen `b` draws: one screen tall
## or one screen wide, whichever way the drag went further.
func _room_drag_rect(a: Vector2i, b: Vector2i) -> Dictionary:
	var d := b - a
	var r: Rect2i
	if absi(d.x) >= absi(d.y):
		r = Rect2i(Vector2i(mini(a.x, b.x), a.y), Vector2i(absi(d.x) + 1, 1))
	else:
		r = Rect2i(Vector2i(a.x, mini(a.y, b.y)), Vector2i(1, absi(d.y) + 1))
	return {"rect": r, "grows": not Rect2i(Vector2i.ZERO, doc.level.size).encloses(r)}


func _room_press(_cell: Vector2i, world: Vector2) -> void:
	var handle := canvas.handle_at(world)
	if handle != "":
		grow_level(handle)
		return
	_stroke = {"kind": "room", "start": screen_at(world), "from": world, "edge": _room_edge_at(world),
		"moved": false, "button": MOUSE_BUTTON_LEFT}
	room_preview = null


func _room_release(stroke: Dictionary, world: Vector2) -> void:
	var preview: Variant = room_preview
	room_preview = null
	if stroke["moved"] and preview is Dictionary:
		_draw_room((preview as Dictionary)["rect"])
		return
	var edge: Variant = stroke["edge"]
	if edge is Dictionary:
		_edge_action(edge)
		return
	var s: Vector2i = stroke["start"]
	var room := EditorLevel.room_of_screen(canvas.rooms(), s)
	if not room.is_empty():
		_select_room(s)
		var kind: String = {"drawn": "drawn room", "auto": "automatic room", "boss": "boss room"}[room["kind"]]
		toast("%s selected: %d x %d screens, %s" % [room["name"], room["screens"].x, room["screens"].y, kind])
		return
	_draw_room(Rect2i(s, Vector2i.ONE))


## Draws a room and says what happened.
func _draw_room(r: Rect2i) -> void:
	var result := doc.draw_room(r)
	if result.is_empty():
		toast("No room there: the level is as big as it gets (%d x %d screens)." % [EditorLevel.MAX_SCREENS.x, EditorLevel.MAX_SCREENS.y])
		return
	var grew: Dictionary = result["grew"]
	_pan_for_growth(int(grew.get("left", 0)), int(grew.get("top", 0)))
	canvas.rebuild()
	var rect: Rect2i = result["rect"]
	_select_room(rect.position)
	var room := selected_room_info()
	var text := "%s: %d x %d screen%s" % [room.get("name", "Room"), rect.size.x, rect.size.y, "" if rect.get_area() == 1 else "s"]
	if not grew.is_empty():
		text += "  -  the level grew to %d x %d" % [doc.level.size.x, doc.level.size.y]
	if room.get("kind", "") == "boss":
		text += "  (a boss screen is always its own room)"
	toast(text)


func _edge_action(edge: Dictionary) -> void:
	var room: Dictionary = edge["room"]
	if edge["action"] == "split":
		var old_name: String = room["name"]
		if doc.split_room(room, edge["b"]):
			canvas.sync()
			_select_room(edge["b"])
			toast("%s split in two" % old_name)
	elif doc.merge_rooms(room, edge["other"]):
		canvas.sync()
		_select_room(edge["a"])
		var joined := selected_room_info()
		toast("Joined into %s: %d x %d screens" % [joined.get("name", "one room"), joined["screens"].x, joined["screens"].y])


func _room_delete_at(world: Vector2) -> void:
	var room := EditorLevel.room_of_screen(canvas.rooms(), screen_at(world))
	if room.is_empty():
		toast("No room here.")
		return
	_delete_room(room)


func _delete_room(room: Dictionary) -> void:
	match room["kind"]:
		"drawn":
			var room_name: String = room["name"]
			doc.delete_room(room["index"])
			canvas.sync()
			var now := EditorLevel.room_of_screen(canvas.rooms(), room["cell"])
			if EditorLevel.room_of_screen(canvas.rooms(), selected_room).is_empty():
				selected_room = Vector2i(-1, -1)
			_refresh_inspector()
			toast("%s deleted%s" % [room_name, "; what's in it gets an automatic room" if not now.is_empty() else ""])
		"auto":
			toast("%s is automatic: it covers screens with something in them. Draw a room over it to change it." % room["name"])
		"boss":
			toast("A boss room goes with its boss: delete the boss to remove it.")


## Adds a column or row of screens on one side (a + tab).
func grow_level(side: String) -> bool:
	if not doc.resize(side, 1):
		toast("Can't: a level is at most %d screens across and %d down." % [EditorLevel.MAX_SCREENS.x, EditorLevel.MAX_SCREENS.y])
		return false
	_pan_for_growth(1 if side == "left" else 0, 1 if side == "top" else 0)
	if selected_room.x >= 0:
		selected_room += Vector2i(1 if side == "left" else 0, 1 if side == "top" else 0)
	canvas.rebuild()
	room_handle = ""
	toast("Added a %s of screens on the %s: now %d x %d" % ["column" if side in ["left", "right"] else "row", side,
		doc.level.size.x, doc.level.size.y])
	return true


## Growing left or up shifts the level; move the view with it, so what you
## were looking at stays put.
func _pan_for_growth(left: int, top: int) -> void:
	if left != 0 or top != 0:
		canvas.pan_by(-Vector2(left, top) * SCREEN_PX * canvas.zoom)


# ---------------------------------------------------------------------------
# keys
# ---------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	# Function keys are the editor's here. GameState's dev keys (F1 grants
	# upgrades, F2 wipes the save, F6-F8 load stages) mustn't fire in the editor.
	match key.keycode:
		KEY_F1:
			toggle_help()
		KEY_F5:
			if _dialog_layer.visible:
				pass
			elif key.shift_pressed:
				play_from_here()
			else:
				play_from_start()
		KEY_F6:
			if not _dialog_layer.visible:
				play_from_here()
		KEY_F2, KEY_F3, KEY_F4, KEY_F7, KEY_F8:
			pass
		_:
			return
	get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if _help.visible:
		toggle_help()
		get_viewport().set_input_as_handled()
		return
	if _dialog_layer.visible:
		if key.keycode == KEY_ESCAPE:
			close_dialog(true)
			get_viewport().set_input_as_handled()
		return
	var ctrl := key.ctrl_pressed or key.meta_pressed
	var handled := true
	if ctrl:
		match key.keycode:
			KEY_Z:
				if key.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y:
				redo()
			KEY_S:
				if key.shift_pressed:
					open_browser("save")
				else:
					save()
			KEY_O:
				_guard_unsaved(open_browser.bind("open"))
			KEY_N:
				_guard_unsaved(new_level)
			KEY_G:
				_on_view_menu(0)
			KEY_D:
				duplicate_selection()
			KEY_Q:
				exit_to_title()
			_:
				handled = false
	elif key.echo:
		handled = false
	else:
		match key.keycode:
			KEY_B, KEY_P:
				set_tool("pencil")
			KEY_E:
				set_tool("eraser")
			KEY_R:
				set_tool("rect")
			KEY_G:
				set_tool("fill")
			KEY_I:
				set_tool("pick")
			KEY_V:
				set_tool("select")
			KEY_M:
				set_tool("rooms")
			KEY_F:
				fit_level()
			KEY_DELETE, KEY_BACKSPACE:
				delete_selection()
			KEY_HOME, KEY_H:
				go_to_start()
			KEY_ESCAPE:
				selected_uid = -1
				selected_cells = []
				selected_room = Vector2i(-1, -1)
				_refresh_inspector()
				canvas.redraw_guides()
			KEY_BRACKETLEFT:
				_cycle_brush(-1)
			KEY_BRACKETRIGHT:
				_cycle_brush(1)
			KEY_EQUAL, KEY_KP_ADD:
				canvas.zoom_step(1)
			KEY_MINUS, KEY_KP_SUBTRACT:
				canvas.zoom_step(-1)
			KEY_SLASH, KEY_QUESTION:
				toggle_help()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7:
				_select_category(EditorCatalog.CATEGORIES[key.keycode - KEY_1])
			_:
				handled = false
	if handled:
		get_viewport().set_input_as_handled()


## Arrow keys and WASD pan, held.
func _process(delta: float) -> void:
	if _dialog_layer.visible or _help.visible:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit or focus is SpinBox:
		return
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META) or Input.is_key_pressed(KEY_ALT):
		return
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A):
		dir.x += 1
	if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D):
		dir.x -= 1
	if Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W):
		dir.y += 1
	if Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S):
		dir.y -= 1
	if dir != Vector2.ZERO:
		var speed := 700.0 if Input.is_key_pressed(KEY_SHIFT) else 420.0
		canvas.pan_by(dir * speed * delta)


func go_to_start() -> void:
	var start := doc.level.start_object()
	if start.is_empty():
		canvas.look_at_point(SCREEN_PX * 0.5)
	else:
		canvas.look_at_point(EditorCatalog.object_position(start) + Vector2(120, -40))


func fit_level() -> void:
	canvas.frame_rect(Rect2(Vector2.ZERO, Vector2(doc.level.size_in_tiles() * Grid.T)))


func toggle_help() -> void:
	_help.visible = not _help.visible


func _on_view_menu(id: int) -> void:
	var vp := _view_menu.get_popup()
	match id:
		0:
			canvas.show_grid = not canvas.show_grid
			vp.set_item_checked(vp.get_item_index(0), canvas.show_grid)
		1:
			canvas.show_rooms = not canvas.show_rooms
			vp.set_item_checked(vp.get_item_index(1), canvas.show_rooms)
		2:
			go_to_start()
		3:
			fit_level()
		4:
			canvas.zoom_step(1)
		5:
			canvas.zoom_step(-1)
	canvas.redraw_guides()


func _on_file_menu(id: int) -> void:
	match id:
		0:
			_guard_unsaved(new_level)
		1:
			_guard_unsaved(open_browser.bind("open"))
		2:
			save()
		3:
			open_browser("save")
		4:
			export_dialog()
		5:
			exit_to_title()
		6:
			open_stage_panel()
		7:
			open_import_dialog()
		8:
			reexport_all_dialog()


# ---------------------------------------------------------------------------
# inspector
# ---------------------------------------------------------------------------
## Rebuilds the inspector at the end of the frame, once however many times
## it's asked: often the ask comes from one of its own buttons, which mustn't
## be freed while it's still handling its click.
func _refresh_inspector() -> void:
	if _inspector_queued:
		return
	_inspector_queued = true
	_rebuild_inspector.call_deferred()


func _rebuild_inspector() -> void:
	_inspector_queued = false
	if _inspector == null:
		return
	for child in _inspector.get_children():
		_inspector.remove_child(child)
		child.queue_free()
	var obj := doc.level.object_by_uid(selected_uid)
	if tool == "rooms":
		_inspect_room(selected_room_info())
	elif not obj.is_empty():
		_inspect_object(obj)
	elif not selected_cells.is_empty() and doc.level.hazards.has(selected_cells[0]):
		_inspect_hazard()
	else:
		_inspect_nothing()


func _heading(text: String, colour := GOLD) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector.add_child(label)
	return label


func _note(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", DIM)
	label.add_theme_font_size_override("font_size", 12)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector.add_child(label)
	return label


func _inspect_object(obj: Dictionary) -> void:
	var e := EditorCatalog.entry(obj["type"])
	_heading(String(e.get("name", obj["type"])).to_upper())
	var cell: Vector2i = obj["cell"]
	var s := EditorLevel.screen_of(cell)
	_note("Cell %d, %d  -  screen %d, %d" % [cell.x, cell.y, s.x, s.y])
	var props := EditorCatalog.full_props(obj)
	for field in EditorCatalog.props_for(obj["type"]):
		_inspector.add_child(_field(obj["uid"], field, props[field["key"]]))
	var kept: Array[String] = []
	var own: Dictionary = obj["props"]
	if own.has("node_name"):
		kept.append("named %s in the stage" % own["node_name"])
	if own.has("offset"):
		kept.append("%s px off its cell" % str(own["offset"]))
	if own.has("raw"):
		kept.append("keeps " + ", ".join((own["raw"] as Dictionary).keys()))
	if own.has("door"):
		kept.append("its room's door is where the stage had it")
	if not kept.is_empty():
		_note("Imported: " + "; ".join(kept) + ".")
	if EditorCatalog.is_enemy(obj["type"]):
		_note("Pick an item in the palette and click this enemy to put it inside. It drops on death, once per visit.")
	if EditorCatalog.is_boss(obj["type"]):
		_note("This screen is a boss room: a shutter goes in its left doorway, and a goal in this screen becomes the exit, hidden until the boss is beaten.")
	var del := _button("Delete  (Del)", "Remove it", delete_selection)
	del.name = "DeleteObject"
	_inspector.add_child(del)


func _field(uid: int, field: Dictionary, value: Variant) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var label := Label.new()
	label.text = field["label"]
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", DIM)
	row.add_child(label)
	var key: String = field["key"]
	var editor_control: Control
	match field["type"]:
		"text":
			var line := LineEdit.new()
			line.text = String(value)
			line.placeholder_text = String(field.get("hint", ""))
			var commit := func(_t := "") -> void:
				if line.text != String(EditorCatalog.prop(doc.level.object_by_uid(uid), key)):
					_set_prop(uid, key, line.text)
			line.text_submitted.connect(commit)
			line.focus_exited.connect(commit)
			editor_control = line
		"int", "float":
			var spin := SpinBox.new()
			spin.min_value = field.get("min", -9999)
			spin.max_value = field.get("max", 9999)
			spin.step = field.get("step", 1.0)
			spin.rounded = field["type"] == "int"
			spin.value = float(value)
			spin.allow_greater = false
			spin.value_changed.connect(func(v: float) -> void:
				_set_prop(uid, key, int(v) if field["type"] == "int" else v))
			editor_control = spin
		"bool":
			var box := CheckBox.new()
			box.text = "Yes"
			box.button_pressed = bool(value)
			box.focus_mode = Control.FOCUS_NONE
			box.toggled.connect(func(on: bool) -> void: _set_prop(uid, key, on))
			editor_control = box
		"enum":
			var opt := OptionButton.new()
			opt.focus_mode = Control.FOCUS_NONE
			var options: Array = field["options"]
			for i in options.size():
				opt.add_item(String(options[i][1]), i)
				if options[i][0] == value or (typeof(value) == TYPE_FLOAT and typeof(options[i][0]) == TYPE_INT and int(value) == options[i][0]):
					opt.select(i)
			opt.item_selected.connect(func(i: int) -> void: _set_prop(uid, key, options[i][0]))
			editor_control = opt
	editor_control.name = "Field_" + key
	editor_control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(editor_control)
	if field.has("hint") and field["type"] != "text":
		var hint := Label.new()
		hint.text = String(field["hint"])
		hint.add_theme_font_size_override("font_size", 11)
		hint.add_theme_color_override("font_color", DIM)
		row.add_child(hint)
	return row


func _set_prop(uid: int, key: String, value: Variant) -> void:
	_inspector_lock = true
	doc.set_prop(uid, key, value)
	_inspector_lock = false
	canvas.sync()


func _inspect_hazard() -> void:
	var h: Dictionary = doc.level.hazards[selected_cells[0]]
	var e := EditorCatalog.entry(h["look"])
	_heading("%s  x%d" % [String(e.get("name", h["look"])).to_upper(), selected_cells.size()])
	_note("A strip of %d cells. These settings apply to the whole strip." % selected_cells.size())
	var fields := [
		{"key": "damage", "label": "Damage", "type": "int", "min": -1, "max": 28, "step": 1, "default": -1, "hint": "-1 = the look's own, 0 = kills"},
		{"key": "on", "label": "On for (s)", "type": "float", "min": 0.0, "max": 20.0, "step": 0.1, "default": 0.0, "hint": "on and off both 0 = always on"},
		{"key": "off", "label": "Off for (s)", "type": "float", "min": 0.0, "max": 20.0, "step": 0.1, "default": 0.0},
		{"key": "phase", "label": "Phase", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.0, "hint": "where in its cycle it starts"},
	]
	for field in fields:
		var row := VBoxContainer.new()
		var label := Label.new()
		label.text = field["label"]
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", DIM)
		row.add_child(label)
		var spin := SpinBox.new()
		spin.name = "Field_" + field["key"]
		spin.min_value = field["min"]
		spin.max_value = field["max"]
		spin.step = field["step"]
		spin.rounded = field["type"] == "int"
		spin.value = float(h.get(field["key"], field["default"]))
		var key: String = field["key"]
		var is_int: bool = field["type"] == "int"
		var default: float = field["default"]
		spin.value_changed.connect(func(v: float) -> void:
			var value: Variant = null if is_equal_approx(v, default) else (int(v) if is_int else v)
			var cells := selected_cells.duplicate()
			_inspector_lock = true
			doc.set_hazard_props(cells, {key: value})
			_inspector_lock = false
			selected_cells = doc.hazard_strip_cells(cells[0])
			canvas.sync())
		row.add_child(spin)
		if field.has("hint"):
			var hint := Label.new()
			hint.text = field["hint"]
			hint.add_theme_font_size_override("font_size", 11)
			hint.add_theme_color_override("font_color", DIM)
			row.add_child(hint)
		_inspector.add_child(row)
	_inspector.add_child(_button("Delete strip  (Del)", "Remove these hazard cells", delete_selection))


func _inspect_nothing() -> void:
	var level := doc.level
	_heading(level.name)
	_note("%s  -  %s  -  %d x %d screens  -  %d things" % [level.id, EditorCatalog.THEME_NAMES[level.theme_row()],
		level.size.x, level.size.y, level.objects.size()])
	_note("Nothing selected. Click a thing with the Select tool (V), or pick one up with the Pencil, to edit it here.")
	var e := EditorCatalog.entry(brush)
	if EditorCatalog.carriable(brush):
		_heading("Tip", ACCENT)
		_note("With %s picked, click an enemy to put it inside: it drops when the enemy dies." % e["name"])
	elif EditorCatalog.is_boss(brush):
		_heading("Tip", ACCENT)
		_note("Placing a boss makes its screen a boss room. Leave a doorway in the screen's left edge (2-3 tiles high, with wall above) for the shutter, and put the goal in the room.")


## The Rooms tool's side of the inspector: the selected room, or how the tool
## works when there isn't one.
func _inspect_room(room: Dictionary) -> void:
	var level := doc.level
	if room.is_empty():
		_heading("ROOMS")
		_note("The camera works in Mega Man rooms: it scrolls inside a room, and slides to the next one when you reach its edge.")
		_note("Drag across screens to draw a room. It snaps to whole screens and goes one way only: one screen tall (scrolls sideways) or one screen wide (scrolls up and down). Click an empty screen for a one-screen room.")
		_note("Drawing over rooms replaces the part you drew over. Click an edge inside a room to split it there, or the edge between two rooms to join them. Right-click a room to delete it.")
		_note("Screens with something in them and no drawn room get automatic rooms (dashed), so a quick level works without any.")
		_note("The + tabs round the level add a column or row of screens on that side; a drag past the edge grows the level too. Now %d x %d screens (max %d x %d)." % [
			level.size.x, level.size.y, EditorLevel.MAX_SCREENS.x, EditorLevel.MAX_SCREENS.y])
		return
	var r := EditorLevel.room_rect(room)
	_heading(String(room["name"]).to_upper())
	var kinds := {"drawn": "Drawn room", "auto": "Automatic room", "boss": "Boss room"}
	_note("%s  -  %d x %d screen%s from screen %d, %d" % [kinds[room["kind"]], r.size.x, r.size.y,
		"" if r.get_area() == 1 else "s", r.position.x, r.position.y])
	var scrolls := "One screen: the camera doesn't scroll." if r.get_area() == 1 else \
		("Scrolls sideways." if r.size.y == 1 else "Scrolls up and down.")
	_note(scrolls)
	var screens: Array[String] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			screens.append("%d,%d" % [x, y])
	_note("Screens: " + "   ".join(screens))
	match room["kind"]:
		"auto":
			_note("It covers screens with something in them that no drawn room covers, and changes as you paint. Keep it to fix it in place, or draw over it.")
			var keep := _button("Keep as a drawn room", "Fix this room as it is, so it stays put whatever you paint round it", func() -> void:
				doc.keep_room(room)
				canvas.sync()
				toast("%s is a drawn room now" % room["name"]))
			keep.name = "Room_Keep"
			_inspector.add_child(keep)
		"boss":
			_note("A boss's screen is always a room of its own, with a shutter in its left doorway. Delete the boss to remove it.")
		"drawn":
			var row := VBoxContainer.new()
			var label := Label.new()
			label.text = "Name (blank: lettered automatically)"
			label.add_theme_font_size_override("font_size", 12)
			label.add_theme_color_override("font_color", DIM)
			row.add_child(label)
			var line := LineEdit.new()
			line.name = "Field_room_name"
			line.text = String(level.rooms[room["index"]].get("name", ""))
			line.placeholder_text = room["name"]
			line.tooltip_text = "The room's node name in the stage (Rooms/<name>). Stages from the generators keep theirs, which the tests look for."
			var index: int = room["index"]
			var commit := func(_t := "") -> void:
				if index < level.rooms.size() and line.text.strip_edges() != String(level.rooms[index].get("name", "")):
					doc.set_room_name(index, line.text)
					canvas.sync()
			line.text_submitted.connect(commit)
			line.focus_exited.connect(commit)
			row.add_child(line)
			_inspector.add_child(row)
	if room["kind"] != "boss" and r.get_area() > 1:
		var split := _button("Split into single screens", "Make every screen of this room a one-screen room", func() -> void:
			doc.split_room_into_screens(room)
			canvas.sync()
			_select_room(r.position)
			toast("Split into %d one-screen rooms" % r.get_area()))
		split.name = "Room_SplitAll"
		_inspector.add_child(split)
	if room["kind"] != "boss":
		var sides := {"left": r.position + Vector2i.LEFT, "right": Vector2i(r.end.x, r.position.y),
			"up": r.position + Vector2i.UP, "down": Vector2i(r.position.x, r.end.y)}
		for side in sides:
			var other := EditorLevel.room_of_screen(canvas.rooms(), sides[side])
			if not EditorDocument.can_merge(room, other):
				continue
			var join := _button("Join with %s (%s)" % [other["name"], side], "Make this room and %s one room" % other["name"], func() -> void:
				doc.merge_rooms(room, other)
				canvas.sync()
				_select_room(r.position)
				toast("Joined with %s" % other["name"]))
			join.name = "Room_Join_" + side
			_inspector.add_child(join)
	if room["kind"] == "drawn":
		var del := _button("Delete room  (Del)", "Remove this room. Screens with something in them go back to automatic rooms. Right-click a room does the same.",
			func() -> void: _delete_room(room))
		del.name = "Room_Delete"
		_inspector.add_child(del)


# ---------------------------------------------------------------------------
# checks
# ---------------------------------------------------------------------------
func _queue_checks() -> void:
	if _checks_queued:
		return
	_checks_queued = true
	_run_checks.call_deferred()


func _run_checks() -> void:
	_checks_queued = false
	problems = EditorValidator.check(doc.level)
	if _checks == null:
		return
	for child in _checks.get_children():
		_checks.remove_child(child)
		child.queue_free()
	_checks_title.text = "CHECKS" if problems.is_empty() else "CHECKS  (%d)" % problems.size()
	if problems.is_empty():
		var ok := Label.new()
		ok.text = "All good. Press Play (F5)."
		ok.add_theme_color_override("font_color", OK_COLOUR)
		ok.add_theme_font_size_override("font_size", 13)
		_checks.add_child(ok)
		return
	for p in problems:
		var b := Button.new()
		b.text = ("! " if p["level"] == "error" else "- ") + p["text"]
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", WARN if p["level"] == "error" else GOLD.darkened(0.1))
		b.custom_minimum_size = Vector2(230, 0)
		if p["cell"] != null:
			var cell: Vector2i = p["cell"]
			b.tooltip_text = "Click to go there"
			b.pressed.connect(func() -> void: canvas.look_at_point(Grid.centre(cell)))
		_checks.add_child(b)


# ---------------------------------------------------------------------------
# status and messages
# ---------------------------------------------------------------------------
func _update_status() -> void:
	if _status == null or doc == null:
		return
	var parts: Array[String] = []
	if doc.level.in_bounds(hover_cell):
		var s := EditorLevel.screen_of(hover_cell)
		parts.append("Cell %d, %d" % [hover_cell.x, hover_cell.y])
		parts.append("screen %d, %d" % [s.x, s.y])
		var room := EditorLevel.room_at(canvas.rooms(), Grid.centre(hover_cell))
		parts.append(String(room["name"]) if not room.is_empty() else "no room")
	var tool_name := ""
	for t in TOOLS:
		if t[0] == tool:
			tool_name = t[1]
	if tool in ["pencil", "rect", "fill"]:
		parts.append(tool_name + ": " + String(EditorCatalog.entry(brush).get("name", "")))
	elif tool == "rooms":
		parts.append(ROOMS_HINT)
	else:
		parts.append(tool_name)
	_status.text = "   |   ".join(parts)
	_notice.visible = doc.level.converted_from_8px
	_zoom_label.text = "%d%%" % roundi(canvas.zoom * 100.0)
	var file := file_path.get_file() if file_path != "" else "(not saved)"
	_file_label.text = "%s%s" % [file, "  *" if doc.dirty else ""]
	_file_label.add_theme_color_override("font_color", GOLD if doc.dirty else DIM)
	_undo_button.disabled = not doc.can_undo()
	_redo_button.disabled = not doc.can_redo()


func toast(text: String) -> void:
	if _toast == null:
		return
	_toast_label.text = text
	_place_toast()
	_place_toast.call_deferred()
	_toast.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.2)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)


func _place_toast() -> void:
	_toast.reset_size()
	var area := canvas.get_global_rect() if canvas and canvas.size.x > 0 else get_viewport_rect()
	_toast.position = Vector2(area.position.x + (area.size.x - _toast.size.x) * 0.5, area.position.y + 14)


# ---------------------------------------------------------------------------
# dialogs
# ---------------------------------------------------------------------------
## Shows a modal box. `buttons`: [[label, Callable]]; an invalid Callable just
## closes. Escape runs `on_cancel`.
func show_dialog(title: String, body: Control, buttons: Array, on_cancel := Callable()) -> void:
	for child in _dialog_panel.get_children():
		_dialog_panel.remove_child(child)
		child.queue_free()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_dialog_panel.add_child(box)
	var heading := Label.new()
	heading.text = title
	heading.add_theme_color_override("font_color", GOLD)
	heading.add_theme_font_size_override("font_size", 17)
	box.add_child(heading)
	if body:
		box.add_child(body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for b in buttons:
		var action: Callable = b[1]
		var button := _button(b[0], "", func() -> void:
			close_dialog(false)
			if action.is_valid():
				action.call())
		button.name = "Dialog_" + String(b[0]).replace(" ", "_").replace(".", "")
		button.custom_minimum_size.x = 90
		row.add_child(button)
	_dialog_on_cancel = on_cancel
	_dialog_layer.visible = true


func close_dialog(cancelled: bool) -> void:
	_dialog_layer.visible = false
	_music_preview.stop()
	var cancel := _dialog_on_cancel
	_dialog_on_cancel = Callable()
	if cancelled and cancel.is_valid():
		cancel.call()


func dialog_open() -> bool:
	return _dialog_layer.visible


func _message(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(440, 0)
	return label


## Runs `then` once any unsaved changes are saved or let go.
func _guard_unsaved(then: Callable) -> void:
	if not doc.dirty:
		then.call()
		return
	show_dialog("Unsaved changes", _message("%s has changes that aren't saved." % doc.level.name), [
		["Save", func() -> void: save(then)],
		["Don't save", then],
		["Cancel", Callable()],
	])


# ---------------------------------------------------------------------------
# files
# ---------------------------------------------------------------------------
## Saves to the level's file, asking for a name the first time. `then` runs
## once it's saved.
func save(then := Callable()) -> bool:
	if file_path == "":
		open_browser("save", then)
		return false
	return _write(file_path, then)


func _write(path: String, then := Callable()) -> bool:
	_store_view()
	var err := doc.level.save(path)
	if err != OK:
		toast("Couldn't save %s: %s" % [path, error_string(err)])
		return false
	file_path = path
	doc.dirty = false
	# Saved on the 16 px grid now; it's the level's own from here.
	if doc.level.converted_from_8px:
		doc.level.converted_from_8px = false
		_run_checks()
	_prefs.set_value("editor", "last_file", path)
	_save_prefs()
	toast("Saved " + path.get_file())
	_update_status()
	if then.is_valid():
		then.call()
	return true


func open_file(path: String) -> bool:
	var errors := []
	var level := EditorLevel.load_file(path, errors)
	if level == null:
		toast("Couldn't open %s: %s" % [path.get_file(), " ".join(errors)])
		return false
	_take_level(level, path)
	_prefs.set_value("editor", "last_file", path)
	_save_prefs()
	toast("Opened " + path.get_file())
	return true


## The level browser: open, save as, rename, delete, new. `mode` is "open" or
## "save"; `then` runs after a save.
func open_browser(mode := "open", then := Callable()) -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	var where := Label.new()
	where.text = "Levels in %s" % LevelFiles.levels_dir()
	where.add_theme_color_override("font_color", DIM)
	where.add_theme_font_size_override("font_size", 12)
	body.add_child(where)
	var list := ItemList.new()
	list.name = "LevelList"
	list.custom_minimum_size = Vector2(560, 300)
	body.add_child(list)
	var files := LevelFiles.list_levels()
	for f in files:
		var when := Time.get_datetime_string_from_unix_time(int(f["modified"]), true)
		list.add_item("%s      %s.json      %s" % [f["name"], f["file"], when])
	var name_row := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = "Name"
	name_row.add_child(name_label)
	var name_edit := LineEdit.new()
	name_edit.name = "FileName"
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text = doc.level.name if mode == "save" else ""
	name_edit.placeholder_text = "level name"
	name_row.add_child(name_edit)
	body.add_child(name_row)
	var status := Label.new()
	status.add_theme_color_override("font_color", WARN)
	status.add_theme_font_size_override("font_size", 12)
	body.add_child(status)
	list.item_selected.connect(func(i: int) -> void: name_edit.text = files[i]["name"])
	var do_open := func() -> void:
		var sel := list.get_selected_items()
		if sel.is_empty():
			status.text = "Pick a level in the list."
			return
		close_dialog(false)
		open_file(files[sel[0]]["path"])
	list.item_activated.connect(func(_i: int) -> void:
		if mode == "open":
			do_open.call())
	var do_save := func() -> void:
		var wanted := name_edit.text.strip_edges()
		if wanted == "":
			status.text = "Type a name to save as."
			return
		var path := LevelFiles.path_for(wanted)
		var finish := func() -> void:
			close_dialog(false)
			doc.level.name = wanted
			if doc.level.id == "untitled" or file_path == "":
				doc.level.id = EditorLevel.sanitize_id(wanted)
			_write(path, then)
			_refresh_inspector()
		if FileAccess.file_exists(path) and path != file_path:
			if status.text.begins_with("Press SAVE AS again"):
				finish.call()
			else:
				status.text = "Press SAVE AS again to replace %s." % path.get_file()
			return
		finish.call()
	var do_rename := func() -> void:
		var sel := list.get_selected_items()
		var wanted := name_edit.text.strip_edges()
		if sel.is_empty() or wanted == "":
			status.text = "Pick a level and type its new name."
			return
		var old_path: String = files[sel[0]]["path"]
		var new_path := LevelFiles.rename(old_path, wanted)
		if new_path == "":
			status.text = "Couldn't rename: a level called that already exists?"
			return
		var lvl := EditorLevel.load_file(new_path)
		if lvl:
			lvl.name = wanted
			lvl.save(new_path)
		if old_path == file_path:
			file_path = new_path
			doc.level.name = wanted
		close_dialog(false)
		open_browser(mode, then)
		toast("Renamed to " + new_path.get_file())
	var do_delete := func() -> void:
		var sel := list.get_selected_items()
		if sel.is_empty():
			status.text = "Pick a level to delete."
			return
		var victim: Dictionary = files[sel[0]]
		close_dialog(false)
		show_dialog("Delete level?", _message("Delete %s (%s.json)? This can't be undone." % [victim["name"], victim["file"]]), [
			["Delete", func() -> void:
				LevelFiles.delete(victim["path"])
				if victim["path"] == file_path:
					file_path = ""
					doc.dirty = true
				toast("Deleted " + String(victim["file"]))
				open_browser(mode, then)],
			["Cancel", open_browser.bind(mode, then)],
		], open_browser.bind(mode, then))
	var buttons := []
	if mode == "open":
		buttons.append(["Open", Callable()])
	buttons.append(["Save as", Callable()])
	buttons.append_array([["Rename", Callable()], ["Delete", Callable()], ["New level", Callable()], ["Close", Callable()]])
	show_dialog("Open level" if mode == "open" else "Save level as", body, buttons)
	# Wire the buttons by hand: they mustn't all close the box.
	var actions := {"Dialog_Open": do_open, "Dialog_Save_as": do_save, "Dialog_Rename": do_rename,
		"Dialog_Delete": do_delete, "Dialog_New_level": func() -> void:
			close_dialog(false)
			_guard_unsaved(new_level)}
	for button in _dialog_panel.find_children("Dialog_*", "Button", true, false):
		if actions.has(String(button.name)):
			for c in button.pressed.get_connections():
				button.pressed.disconnect(c["callable"])
			button.pressed.connect(actions[String(button.name)])
	if mode == "save":
		name_edit.grab_focus.call_deferred()
		name_edit.text_submitted.connect(func(_t: String) -> void: do_save.call())


# ---------------------------------------------------------------------------
# level settings
# ---------------------------------------------------------------------------
func open_settings() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	var add_row := func(label_text: String, control: Control) -> void:
		var label := Label.new()
		label.text = label_text
		label.add_theme_color_override("font_color", DIM)
		grid.add_child(label)
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(control)
	var name_edit := LineEdit.new()
	name_edit.name = "LevelName"
	name_edit.text = doc.level.name
	name_edit.custom_minimum_size.x = 300
	var commit_name := func(_t := "") -> void:
		if name_edit.text != doc.level.name:
			doc.set_meta_value("name", name_edit.text)
	name_edit.text_submitted.connect(commit_name)
	name_edit.focus_exited.connect(commit_name)
	add_row.call("Name", name_edit)
	var id_edit := LineEdit.new()
	id_edit.name = "LevelId"
	id_edit.text = doc.level.id
	id_edit.tooltip_text = "The stage id: the scene's file name when exported (res://levels/<id>.tscn) and its name in a stage graph."
	var commit_id := func(_t := "") -> void:
		var clean := EditorLevel.sanitize_id(id_edit.text)
		id_edit.text = clean
		if clean != doc.level.id:
			doc.set_meta_value("id", clean)
	id_edit.text_submitted.connect(commit_id)
	id_edit.focus_exited.connect(commit_id)
	add_row.call("Stage id", id_edit)
	var theme_opt := OptionButton.new()
	for i in EditorCatalog.THEMES.size():
		theme_opt.add_item(EditorCatalog.THEME_NAMES[i] + ("" if EditorCatalog.theme_available(EditorCatalog.THEMES[i]) else "  (not built)"), i)
	theme_opt.select(doc.level.theme_row())
	theme_opt.item_selected.connect(func(i: int) -> void: set_level_theme(EditorCatalog.THEMES[i]))
	add_row.call("Theme", theme_opt)
	var music_row := HBoxContainer.new()
	var music_opt := OptionButton.new()
	music_opt.name = "Music"
	music_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tracks := EditorCatalog.music_options()
	for i in tracks.size():
		music_opt.add_item(String(tracks[i][1]), i)
		if tracks[i][0] == doc.level.music:
			music_opt.select(i)
	music_opt.item_selected.connect(func(i: int) -> void:
		doc.set_meta_value("music", tracks[i][0])
		_music_preview.stop())
	music_row.add_child(music_opt)
	var listen := _button("Listen", "Play / stop the track", func() -> void:
		if _music_preview.playing:
			_music_preview.stop()
		elif doc.level.music != "" and ResourceLoader.exists(doc.level.music):
			_music_preview.stream = load(doc.level.music)
			_music_preview.play())
	music_row.add_child(listen)
	add_row.call("Music", music_row)
	var speed := SpinBox.new()
	speed.min_value = 10
	speed.max_value = 300
	speed.step = 10
	speed.value = float(doc.level.settings.get("current_speed", 60.0))
	speed.suffix = "px/s"
	speed.value_changed.connect(func(v: float) -> void: doc.set_meta_value("current_speed", v))
	add_row.call("Current strength", speed)
	var auto := CheckBox.new()
	auto.name = "AutoRooms"
	auto.text = "Screens no room covers get automatic rooms"
	auto.tooltip_text = "On: screens with something in them get rooms by themselves. Off: only the rooms you draw (imported stages are like this)."
	auto.button_pressed = bool(doc.level.settings.get("auto_rooms", true))
	auto.toggled.connect(func(on: bool) -> void: doc.set_meta_value("auto_rooms", on))
	add_row.call("Rooms", auto)
	var far := CheckBox.new()
	far.name = "Backdrop"
	far.text = "The theme's far background, in play"
	far.tooltip_text = "Off leaves the far background out of the stage (the greybox stages have none)."
	far.button_pressed = bool(doc.level.settings.get("backdrop", true))
	far.toggled.connect(func(on: bool) -> void: doc.set_meta_value("backdrop", on))
	add_row.call("Backdrop", far)
	var size_label := Label.new()
	size_label.text = "%d x %d screens (max %d x %d)" % [doc.level.size.x, doc.level.size.y, EditorLevel.MAX_SCREENS.x, EditorLevel.MAX_SCREENS.y]
	add_row.call("Size", size_label)
	var sizes := GridContainer.new()
	sizes.columns = 4
	for side in ["left", "right", "top", "bottom"]:
		var add := _button("+ " + side, "Add a screen %s on the %s" % ["column" if side in ["left", "right"] else "row", side],
			_resize.bind(side, 1, size_label))
		add.name = "Grow_" + side
		sizes.add_child(add)
	for side in ["left", "right", "top", "bottom"]:
		var remove := _button("- " + side, "Remove the %s screen %s (what's on it goes)" % [side, "column" if side in ["left", "right"] else "row"],
			_resize.bind(side, -1, size_label))
		remove.name = "Shrink_" + side
		sizes.add_child(remove)
	add_row.call("", sizes)
	var sep := Label.new()
	sep.text = "PLAYTEST"
	sep.add_theme_color_override("font_color", GOLD)
	grid.add_child(sep)
	grid.add_child(Control.new())
	var lives := CheckBox.new()
	lives.name = "InfiniteLives"
	lives.text = "Never run out (off: out of lives ends the test)"
	lives.button_pressed = play_options["infinite_lives"]
	lives.toggled.connect(func(on: bool) -> void:
		play_options["infinite_lives"] = on
		_save_prefs())
	add_row.call("Lives", lives)
	var arrive := OptionButton.new()
	for i in ARRIVE_OPTIONS.size():
		arrive.add_item(ARRIVE_OPTIONS[i][1], i)
		if ARRIVE_OPTIONS[i][0] == play_options["arrive_as"]:
			arrive.select(i)
	arrive.tooltip_text = "Which populations show up: things marked for hero / neutral / dark arrivals."
	arrive.item_selected.connect(func(i: int) -> void:
		play_options["arrive_as"] = ARRIVE_OPTIONS[i][0]
		_save_prefs())
	add_row.call("Arrive as", arrive)
	var ups := OptionButton.new()
	for i in UPGRADE_MODES.size():
		ups.add_item(UPGRADE_MODES[i][1], i)
		if UPGRADE_MODES[i][0] == play_options["upgrades"]:
			ups.select(i)
	ups.item_selected.connect(func(i: int) -> void:
		play_options["upgrades"] = UPGRADE_MODES[i][0]
		_save_prefs())
	add_row.call("Upgrades", ups)
	show_dialog("Level settings", grid, [["Close", Callable()]])


func _resize(side: String, amount: int, label: Label) -> void:
	if not doc.resize(side, amount):
		toast("Can't: a level is 1 to %d screens across and 1 to %d down." % [EditorLevel.MAX_SCREENS.x, EditorLevel.MAX_SCREENS.y])
		return
	label.text = "%d x %d screens (max %d x %d)" % [doc.level.size.x, doc.level.size.y, EditorLevel.MAX_SCREENS.x, EditorLevel.MAX_SCREENS.y]
	if side in ["left", "top"]:
		canvas.pan_by(Vector2(-amount * SCREEN_PX.x, 0) * canvas.zoom if side == "left" else Vector2(0, -amount * SCREEN_PX.y) * canvas.zoom)
	canvas.rebuild()


# ---------------------------------------------------------------------------
# playtest
# ---------------------------------------------------------------------------
func play_from_start() -> void:
	if not is_inside_tree() or dialog_open():
		return
	problems = EditorValidator.check(doc.level)
	var block := EditorValidator.blocks_play(problems)
	if block != "":
		toast(block)
		_run_checks()
		return
	_start_playtest.call_deferred({})


## Plays from the cell under the mouse, or the middle of the view.
func play_from_here() -> void:
	if not is_inside_tree() or dialog_open():
		return
	var cell := hover_cell
	if not doc.level.in_bounds(cell):
		cell = LevelCanvas.world_to_cell(canvas.centre_world())
	if not doc.level.in_bounds(cell):
		toast("The view isn't over the level.")
		return
	var spot := LevelCompiler.standing_spot(doc.level, cell)
	if EditorLevel.room_at(doc.level.compute_rooms(), spot - Vector2(0, 4)).is_empty():
		toast("That spot isn't inside a room.")
		return
	_start_playtest.call_deferred({"spawn": spot})


func _start_playtest(extra: Dictionary) -> void:
	if not is_inside_tree():
		return
	_stroke = {}
	drag_uid = -1
	_store_view()
	LevelFiles.backup(doc.level, file_path.get_file().get_basename() if file_path != "" else "")
	var options := {"playtest": true, "stage_id": &"editor_playtest", "script": load(PLAYTEST_SCRIPT)}
	options.merge(extra)
	var compiler := LevelCompiler.new()
	var level_root := compiler.compile(doc.level, options)
	_music_preview.stop()
	var pt := EditorPlaytest.new()
	get_tree().root.add_child(pt)
	pt.begin(self, level_root, play_options)


## Called by EditorPlaytest once we're back in the tree.
func on_playtest_returned(result: Dictionary) -> void:
	last_result = result
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hover_cell = Vector2i(-9999, -9999)
	canvas.sync()
	match String(result.get("reason", "")):
		"goal":
			var text := "Finished: %s" % String(result.get("outcome_name", ""))
			if int(result.get("total", 0)) > 0:
				text += "  -  %d of %d saved" % [int(result["saved"]), int(result["total"])]
			toast(text)
		"out_of_lives":
			toast("Out of lives")
		_:
			toast("Back from the playtest")


# ---------------------------------------------------------------------------
# the stage panel: where the level goes in the game
# ---------------------------------------------------------------------------
## The route settings being edited, while the panel's open.
var _stage_edit := {}
var _stage_diagram: RouteDiagram
var _stage_checks: VBoxContainer
var _stage_id_status: Label


## Opens the Stage panel: route, stage id and name, what leads in, where each
## outcome goes, the outro, a picture of the route, Export & add to route and
## Play in run.
func open_stage_panel() -> void:
	if dialog_open():
		close_dialog(false)
	_stage_edit = EditorRoute.settings_for(doc.level)
	_build_stage_panel()


func _stage_graph() -> StageGraph:
	return EditorRoute.load_graph(String(_stage_edit.get("graph", "prototype")))


## The stages a picker offers: the graph's, plus this one.
func _stage_choices(graph: StageGraph) -> Array[String]:
	var out: Array[String] = []
	if graph:
		for id in graph.stages:
			out.append(String(id))
	if not out.has(doc.level.id):
		out.append(doc.level.id)
	return out


func _stage_label(graph: StageGraph, id: String) -> String:
	if id == doc.level.id:
		return "%s  (this one)" % String(_stage_edit.get("name", id))
	return "%s  (%s)" % [graph.display_name(StringName(id)) if graph else id.to_upper(), id]


func _build_stage_panel() -> void:
	var s := _stage_edit
	var graph := _stage_graph()
	var choices := _stage_choices(graph)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 7)
	grid.custom_minimum_size.x = 400
	body.add_child(grid)
	var add_row := func(label_text: String, control: Control, tip := "") -> void:
		var label := Label.new()
		label.text = label_text
		label.add_theme_color_override("font_color", DIM)
		label.tooltip_text = tip
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(label)
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if tip != "" and control.tooltip_text == "":
			control.tooltip_text = tip
		grid.add_child(control)
	# The route.
	var route := OptionButton.new()
	route.name = "StageRoute"
	var keys := EditorRoute.GRAPHS.keys()
	for i in keys.size():
		route.add_item(EditorRoute.GRAPH_NAMES[keys[i]], i)
		if keys[i] == s["graph"]:
			route.select(i)
	route.item_selected.connect(func(i: int) -> void:
		var level_stage := doc.level.stage.duplicate(true)
		level_stage["graph"] = keys[i]
		for k in ["from", "next", "first", "name"]:
			level_stage.erase(k)
		var keep_outro: String = _stage_edit.get("outro", "")
		var probe := doc.level.duplicate_level()
		probe.stage = level_stage
		_stage_edit = EditorRoute.settings_for(probe)
		_stage_edit["outro"] = keep_outro
		_stage_changed(true))
	add_row.call("Route", route, "Which stage graph: the prototype's (prototype_graph.tres, what NEW GAME plays now) or the full game's (stage_graph.tres).")
	# Id and name.
	var id_box := VBoxContainer.new()
	var id_edit := LineEdit.new()
	id_edit.name = "StageId"
	id_edit.text = doc.level.id
	id_edit.tooltip_text = "The stage id: lower case letters, digits and underscores. The scene is res://levels/<id>.tscn, and the graph knows the stage by it."
	var commit_id := func(_t := "") -> void:
		var clean := EditorLevel.sanitize_id(id_edit.text)
		id_edit.text = clean
		if clean != doc.level.id:
			doc.set_meta_value("id", clean)
			_stage_edit = EditorRoute.settings_for(_probe_with(_stage_edit))
			_stage_changed(true)
	id_edit.text_submitted.connect(commit_id)
	id_edit.focus_exited.connect(commit_id)
	id_box.add_child(id_edit)
	_stage_id_status = Label.new()
	_stage_id_status.name = "StageIdStatus"
	_stage_id_status.add_theme_font_size_override("font_size", 11)
	_stage_id_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stage_id_status.custom_minimum_size.x = 300
	id_box.add_child(_stage_id_status)
	add_row.call("Stage id", id_box)
	var name_edit := LineEdit.new()
	name_edit.name = "StageName"
	name_edit.text = String(s["name"])
	name_edit.tooltip_text = "The name the game shows for the stage (the HUD's route panel, the stage graph)."
	var commit_name := func(_t := "") -> void:
		if name_edit.text.strip_edges() != String(_stage_edit["name"]):
			_stage_edit["name"] = name_edit.text.strip_edges().to_upper()
			name_edit.text = _stage_edit["name"]
			_stage_changed(false)
	name_edit.text_submitted.connect(commit_name)
	name_edit.focus_exited.connect(commit_name)
	add_row.call("Display name", name_edit)
	var first := CheckBox.new()
	first.name = "StageFirst"
	first.text = "A run starts here"
	first.button_pressed = bool(s["first"])
	first.focus_mode = Control.FOCUS_NONE
	first.tooltip_text = "Make this the route's first stage: NEW GAME starts on it."
	first.toggled.connect(func(on: bool) -> void:
		_stage_edit["first"] = on
		_stage_changed(false))
	add_row.call("Start", first)
	# The ways in.
	var from_box := VBoxContainer.new()
	from_box.name = "StageFrom"
	var from_list: Array = s["from"]
	for i in from_list.size():
		var link: Array = from_list[i]
		var row := HBoxContainer.new()
		row.add_child(_label_small("after"))
		var pick := OptionButton.new()
		pick.name = "StageFromStage%d" % i
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.focus_mode = Control.FOCUS_NONE
		pick.tooltip_text = "The stage whose outcome leads here"
		var from_ids := choices.filter(func(id: String) -> bool: return id != doc.level.id)
		for j in from_ids.size():
			pick.add_item(_stage_label(graph, from_ids[j]), j)
			if from_ids[j] == link[0]:
				pick.select(j)
		pick.item_selected.connect(func(j: int) -> void:
			_stage_edit["from"][i][0] = from_ids[j]
			_stage_changed(false))
		row.add_child(pick)
		row.add_child(_label_small("on"))
		var code := OptionButton.new()
		code.name = "StageFromCode%d" % i
		code.focus_mode = Control.FOCUS_NONE
		code.tooltip_text = "Which of that stage's outcomes"
		for j in EditorRoute.CODES.size():
			code.add_item(EditorRoute.CODE_NAMES[EditorRoute.CODES[j]], j)
			if EditorRoute.CODES[j] == link[1]:
				code.select(j)
		code.item_selected.connect(func(j: int) -> void:
			_stage_edit["from"][i][1] = EditorRoute.CODES[j]
			_stage_changed(false))
		row.add_child(code)
		var remove := _button("x", "Take this way in off the list. That outcome then ends the run, unless you point it somewhere else.", func() -> void:
			_stage_edit["from"].remove_at(i)
			_stage_changed(true))
		remove.name = "StageFromRemove%d" % i
		row.add_child(remove)
		from_box.add_child(row)
	var add_from := _button("+ Add a way in", "Pick a stage and an outcome that leads to this stage", func() -> void:
		var from_ids := choices.filter(func(id: String) -> bool: return id != doc.level.id)
		if from_ids.is_empty():
			toast("There's no other stage on this route yet.")
			return
		_stage_edit["from"].append([from_ids[0], "N"])
		_stage_changed(true))
	add_from.name = "StageAddFrom"
	from_box.add_child(add_from)
	add_row.call("Comes after", from_box, "The stages, and which of their outcomes, lead into this one.")
	# Where it leads.
	for code in EditorRoute.CODES:
		var next := OptionButton.new()
		next.name = "StageNext_" + code
		next.focus_mode = Control.FOCUS_NONE
		var options: Array[String] = [""]
		options.append_array(choices)
		for j in options.size():
			next.add_item("(ends the run)" if options[j] == "" else _stage_label(graph, options[j]), j)
			if options[j] == String(s["next"].get(code, "")):
				next.select(j)
		next.item_selected.connect(func(j: int) -> void:
			_stage_edit["next"][code] = options[j]
			_stage_changed(false))
		add_row.call("%s leads to" % EditorRoute.CODE_NAMES[code], next,
			"Where a %s finish of this stage goes next. Ending the run plays the ending." % EditorRoute.CODE_NAMES[code].to_lower())
	var outro := OptionButton.new()
	outro.name = "StageOutro"
	outro.focus_mode = Control.FOCUS_NONE
	var outros := EditorRoute.outro_options()
	for j in outros.size():
		outro.add_item(String(outros[j][1]), j)
		if outros[j][0] == String(s.get("outro", "")):
			outro.select(j)
	outro.item_selected.connect(func(j: int) -> void:
		_stage_edit["outro"] = outros[j][0]
		_stage_changed(false))
	add_row.call("Outro", outro, "A comic page played after the stage's goal, before the next stage. It tells the hero, neutral or dark script by how the stage went. Outros are the *_outro.tscn scenes in src/cutscenes/.")
	var arrive := OptionButton.new()
	arrive.name = "StageArrive"
	arrive.focus_mode = Control.FOCUS_NONE
	for j in EditorRoute.CODES.size():
		arrive.add_item("on the %s path" % EditorRoute.CODE_NAMES[EditorRoute.CODES[j]].to_lower(), j)
		if EditorRoute.CODES[j] == String(play_options.get("run_arrive", "N")):
			arrive.select(j)
	arrive.item_selected.connect(func(j: int) -> void:
		play_options["run_arrive"] = EditorRoute.CODES[j]
		_save_prefs())
	add_row.call("Play in run arrives", arrive, "Play in run starts a real run at this stage as if you'd come along this path: who's there, and the ending, follow from it.")
	# The picture and the checks.
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.custom_minimum_size.x = 610
	body.add_child(right)
	var title := Label.new()
	title.text = "THE ROUTE, WITH THIS STAGE IN IT"
	title.add_theme_color_override("font_color", DIM)
	title.add_theme_font_size_override("font_size", 12)
	right.add_child(title)
	_stage_diagram = RouteDiagram.new()
	_stage_diagram.name = "RouteDiagram"
	_stage_diagram.custom_minimum_size = Vector2(610, 250)
	right.add_child(_stage_diagram)
	_stage_checks = VBoxContainer.new()
	_stage_checks.name = "StageChecks"
	right.add_child(_stage_checks)
	show_dialog("Stage: put %s in the game" % doc.level.name, body, [
		["Export & add to route", Callable()], ["Play in run", Callable()], ["Close", Callable()]])
	for button in _dialog_panel.find_children("Dialog_*", "Button", true, false):
		match String(button.name):
			"Dialog_Export_&_add_to_route":
				button.tooltip_text = "Write res://levels/%s.tscn and put the stage on the route as shown (Godot-editor runs only)." % doc.level.id
				_rewire(button, func() -> void: export_and_add_to_route())
			"Dialog_Play_in_run":
				button.tooltip_text = "Start a real run at this stage, arriving on the path picked above, with its neighbours on the route. Your save isn't touched."
				_rewire(button, func() -> void: play_in_run())
			"Dialog_Close":
				button.tooltip_text = "Close (the settings are kept in the level file)"
	_refresh_stage_view()


## This level put itself on this route under this id before, so exporting
## again updates its own entry rather than replacing someone else's.
func _placed_here() -> bool:
	return String(doc.level.stage.get("placed", "")) == "%s:%s" % [_stage_edit.get("graph", ""), doc.level.id]


func _rewire(button: Button, action: Callable) -> void:
	for c in button.pressed.get_connections():
		button.pressed.disconnect(c["callable"])
	button.pressed.connect(action)


func _label_small(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", DIM)
	return label


func _probe_with(settings: Dictionary) -> EditorLevel:
	var probe := doc.level.duplicate_level()
	probe.stage = settings.duplicate(true)
	return probe


## The panel's settings changed: keep them in the level (one undo step) and
## redraw the route. `rebuild` for changes the form's own shape follows.
func _stage_changed(rebuild: bool) -> void:
	doc.set_stage(_stage_edit)
	if rebuild:
		_build_stage_panel()
	else:
		_refresh_stage_view()


## The route as it would be, and what's wrong with it.
func stage_preview() -> Dictionary:
	var graph := _stage_graph()
	if graph == null:
		return {"stages": {}, "first": &"", "cut": [], "problems": [{"level": "error", "text": "No stage graph at %s." % EditorRoute.graph_path(_stage_edit["graph"])}]}
	var id := StringName(doc.level.id)
	var placed := EditorRoute.apply(graph.stages, graph.first_stage, id, _stage_edit)
	var problems: Array[Dictionary] = []
	var why := EditorRoute.id_problem(doc.level.id)
	if why != "":
		problems.append({"level": "error", "text": why})
	problems.append_array(EditorRoute.check(placed["stages"], placed["first"], id))
	for link in placed["cut"]:
		problems.append({"level": "warning", "text": "%s's %s outcome won't lead here any more: it will end the run." % [
			graph.display_name(StringName(link[0])), EditorRoute.CODE_NAMES[link[1]].to_lower()]})
	if (_stage_edit["from"] as Array).is_empty() and not bool(_stage_edit["first"]):
		problems.append({"level": "warning", "text": "Nothing leads here yet: add a way in, or make it the start."})
	placed["problems"] = problems
	return placed


func _refresh_stage_view() -> void:
	if _stage_diagram == null or not is_instance_valid(_stage_diagram):
		return
	var preview := stage_preview()
	_stage_diagram.show_route(preview["stages"], preview["first"], StringName(doc.level.id), preview["cut"])
	var graph := _stage_graph()
	var id := StringName(doc.level.id)
	if is_instance_valid(_stage_id_status):
		var why := EditorRoute.id_problem(doc.level.id)
		if why != "":
			_stage_id_status.text = why
			_stage_id_status.add_theme_color_override("font_color", WARN)
		elif graph and graph.has_stage(id) and not _placed_here():
			_stage_id_status.text = "Already on this route as %s: exporting replaces it." % graph.display_name(id)
			_stage_id_status.add_theme_color_override("font_color", GOLD)
		elif graph and graph.has_stage(id):
			_stage_id_status.text = "On this route. Exporting updates it (levels/%s.tscn)." % id
			_stage_id_status.add_theme_color_override("font_color", OK_COLOUR)
		else:
			_stage_id_status.text = "A new stage: levels/%s.tscn" % id
			_stage_id_status.add_theme_color_override("font_color", OK_COLOUR)
	if not is_instance_valid(_stage_checks):
		return
	for child in _stage_checks.get_children():
		child.queue_free()
	var problems: Array = preview["problems"]
	if problems.is_empty():
		var ok := _label_small("The route is sound.")
		ok.add_theme_color_override("font_color", OK_COLOUR)
		_stage_checks.add_child(ok)
	for p in problems:
		var label := _label_small(("! " if p["level"] == "error" else "- ") + String(p["text"]))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 600
		label.add_theme_color_override("font_color", WARN if p["level"] == "error" else GOLD.darkened(0.1))
		_stage_checks.add_child(label)


## Writes the stage scene and puts the stage on the route. Asks before
## replacing a stage that's already there (unless `confirmed`), and refuses
## when the route would be left broken. Returns the problems that stopped it,
## or [] when it's done.
func export_and_add_to_route(confirmed := false) -> Array[Dictionary]:
	if _stage_edit.is_empty():
		_stage_edit = EditorRoute.settings_for(doc.level)
	var stop: Array[Dictionary] = []
	if not LevelFiles.can_export():
		stop.append({"level": "error", "text": "Export only works when the game is run from the Godot editor."})
	var preview := stage_preview()
	for p in preview["problems"]:
		if p["level"] == "error":
			stop.append(p)
	if not stop.is_empty():
		toast("Not exported: " + String(stop[0]["text"]))
		return stop
	var graph := _stage_graph()
	var id := StringName(doc.level.id)
	var key: String = _stage_edit["graph"]
	if graph.has_stage(id) and not confirmed and not _placed_here():
		var text := "%s (%s) is already on the %s. Replace its entry, and levels/%s.tscn, with this level?" % [
			graph.display_name(id), id, String(EditorRoute.GRAPH_NAMES[key]).to_lower(), id]
		show_dialog("Replace a stage?", _message(text), [
			["Replace", func() -> void: export_and_add_to_route(true)],
			["Cancel", open_stage_panel]], open_stage_panel)
		return [{"level": "confirm", "text": text}]
	doc.set_stage(_stage_edit)
	if export_stage() != OK:
		return [{"level": "error", "text": "The scene couldn't be written."}]
	var errors := EditorRoute.save(doc.level, _stage_edit)
	if not errors.is_empty():
		toast("Exported, but the route wasn't changed: " + String(errors[0]["text"]))
		return errors
	_stage_edit["placed"] = "%s:%s" % [key, id]
	doc.set_stage(_stage_edit)
	var saved := ""
	if file_path != "" and _write(file_path):
		saved = " (level saved)"
	open_stage_panel()
	toast("%s is on the %s%s" % [String(_stage_edit["name"]), String(EditorRoute.GRAPH_NAMES[key]).to_lower(), saved])
	return []


## Play in run: a real run starting at this level, arriving on `code` ("H",
## "N", "D"; by default the panel's choice), on the route as the Stage panel
## has it. See EditorRun.
func play_in_run(code := "") -> String:
	if not is_inside_tree():
		return "The editor isn't open."
	if _stage_edit.is_empty():
		_stage_edit = EditorRoute.settings_for(doc.level)
	if code == "":
		code = String(play_options.get("run_arrive", "N"))
	var why := EditorRoute.id_problem(doc.level.id)
	if why == "":
		problems = EditorValidator.check(doc.level)
		why = EditorValidator.blocks_play(problems)
	if why != "":
		toast("Can't play in a run: " + why)
		return why
	if dialog_open():
		close_dialog(false)
	_stroke = {}
	drag_uid = -1
	_store_view()
	LevelFiles.backup(doc.level, file_path.get_file().get_basename() if file_path != "" else "")
	doc.set_stage(_stage_edit)
	_music_preview.stop()
	var run := EditorRun.new()
	get_tree().root.add_child(run)
	why = run.begin(self, doc.level, _stage_edit, code)
	if why != "":
		run.queue_free()
		toast("Can't play in a run: " + why)
	return why


## Called by EditorRun once we're back in the tree.
func on_run_returned(result: Dictionary) -> void:
	last_result = result
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hover_cell = Vector2i(-9999, -9999)
	canvas.sync()
	var played: Array = result.get("finished", [])
	if played.is_empty():
		toast("Back from the run")
	else:
		var steps: Array[String] = []
		for p in played:
			steps.append("%s (%s)" % [String(p[0]).to_upper(), p[1]])
		toast("Back from the run: " + "  >  ".join(steps))


# ---------------------------------------------------------------------------
# importing stages, re-exporting them
# ---------------------------------------------------------------------------
## File > Import stage...: lists the stage scenes in res://levels/ and turns
## the one you pick into an editor level (EditorImporter), with a report of
## anything that needed care or was left out.
func open_import_dialog() -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.add_child(_message("Pick a stage scene to turn into an editor level. Its tiles, rooms, things, hazards, machines, signs and paths come across; anything that can't is listed afterwards. Save it into levels/editor/ to make it the stage's master copy."))
	var list := ItemList.new()
	list.name = "StageList"
	list.custom_minimum_size = Vector2(560, 280)
	var scenes := EditorImporter.stage_scenes()
	for path in scenes:
		var id := path.get_file().get_basename()
		var has_json := FileAccess.file_exists(LevelFiles.path_for(id))
		list.add_item("%s%s" % [path, "      (already in the editor: %s.json)" % id if has_json else ""])
	body.add_child(list)
	var status := Label.new()
	status.add_theme_color_override("font_color", WARN)
	status.add_theme_font_size_override("font_size", 12)
	body.add_child(status)
	var do_import := func() -> void:
		var sel := list.get_selected_items()
		if sel.is_empty():
			status.text = "Pick a stage in the list."
			return
		close_dialog(false)
		_guard_unsaved(import_stage.bind(scenes[sel[0]]))
	list.item_activated.connect(func(_i: int) -> void: do_import.call())
	show_dialog("Import stage", body, [["Import", Callable()], ["Cancel", Callable()]])
	for button in _dialog_panel.find_children("Dialog_Import", "Button", true, false):
		button.tooltip_text = "Open the stage as a new, unsaved editor level"
		_rewire(button, do_import)


## Imports a stage scene as a new, unsaved level. Returns the report.
func import_stage(path: String) -> Array[String]:
	var result := EditorImporter.import_scene(path)
	var report: Array[String] = result["report"]
	if result["level"] == null:
		toast("Couldn't import %s: %s" % [path.get_file(), " ".join(report)])
		return report
	var level: EditorLevel = result["level"]
	_take_level(level, "")
	doc.dirty = true
	fit_level()
	_update_status()
	var text := "%s is open as an editor level (not saved yet). Save it as %s.json in %s to keep it." % [
		path.get_file(), level.id, LevelFiles.levels_dir()]
	if FileAccess.file_exists(LevelFiles.path_for(level.id)):
		text += "\n\n%s.json already exists: that's this stage's master copy. Open it instead unless you mean to replace it." % level.id
	text += "\n\n" + ("Everything came across." if report.is_empty() else "Notes:\n- " + "\n- ".join(report))
	var note := _message(text)
	note.name = "ImportReport"
	show_dialog("Imported %s" % path.get_file(), note, [["Save as...", func() -> void: open_browser("save")], ["OK", Callable()]])
	return report


## File > Re-export all stages: compiles every editor level that's a stage
## (LevelFiles.stage_levels()) to its scene, as tools/export_editor_levels.gd does.
func reexport_all_dialog() -> void:
	if not LevelFiles.can_export():
		toast("Exporting only works when the game is run from the Godot editor.")
		return
	var levels := LevelFiles.stage_levels()
	if levels.is_empty():
		toast("No editor level in %s has been exported yet." % LevelFiles.PROJECT_DIR)
		return
	var names: Array[String] = []
	for entry in levels:
		names.append("%s -> %s" % [String(entry["path"]).get_file(), entry["scene"]])
	var text := "Compiles every editor level that's a stage to its scene again, overwriting:\n\n  " + "\n  ".join(names)
	if doc.dirty:
		text += "\n\nThe level you have open has unsaved changes; the saved file is what's exported."
	show_dialog("Re-export all stages", _message(text), [["Re-export", func() -> void:
		var lines := LevelFiles.export_all()
		show_dialog("Re-exported", _message("\n".join(lines)), [["OK", Callable()]])], ["Cancel", Callable()]])


# ---------------------------------------------------------------------------
# export
# ---------------------------------------------------------------------------
func export_dialog() -> void:
	if not LevelFiles.can_export():
		toast("Export to a stage only works when the game is run from the Godot editor.")
		return
	var path := LevelFiles.stage_path(doc.level.id)
	var lines := "Writes %s, a stage scene built like the generated ones.\n\nTo play it in a run, add &\"%s\" to a stage graph (src/core/stage_graph.tres or prototype_graph.tres) with its name and the stage each outcome leads to, and point another stage's outcome at it." % [path, doc.level.id]
	if FileAccess.file_exists(path):
		lines += "\n\n%s ALREADY EXISTS and will be replaced." % path.get_file()
	var errs := problems.filter(func(p: Dictionary) -> bool: return p["level"] == "error")
	if not errs.is_empty():
		lines += "\n\nIt has problems: " + String(errs[0]["text"])
	show_dialog("Export to stage", _message(lines), [["Export", export_stage], ["Cancel", Callable()]])


func export_stage() -> Error:
	var path := LevelFiles.stage_path(doc.level.id)
	var compiler := LevelCompiler.new()
	var err := compiler.export_scene(doc.level, path)
	if err == OK:
		toast("Exported %s" % path)
	else:
		toast("Export failed: %s" % error_string(err))
	return err


# ---------------------------------------------------------------------------
# leaving
# ---------------------------------------------------------------------------
func exit_to_title() -> void:
	_guard_unsaved(_leave)


func _leave() -> void:
	_store_view()
	_save_prefs()
	var router := get_node_or_null(^"/root/SceneRouter")
	if router:
		router.goto_title()
	else:
		get_tree().change_scene_to_file(TITLE_SCENE)


# ---------------------------------------------------------------------------
# view memory and preferences
# ---------------------------------------------------------------------------
func _store_view() -> void:
	var c := canvas.centre_world()
	doc.level.view = {"camera": [roundi(c.x), roundi(c.y)], "zoom": canvas.zoom}


func _restore_view() -> void:
	var v := doc.level.view
	if v.has("zoom") and v.has("camera"):
		canvas.zoom = clampf(float(v["zoom"]), LevelCanvas.ZOOMS[0], LevelCanvas.ZOOMS[-1])
		var cam: Array = v["camera"]
		canvas.look_at_point.call_deferred(Vector2(float(cam[0]), float(cam[1])))
	else:
		canvas.zoom = LevelCanvas.DEFAULT_ZOOM
		go_to_start.call_deferred()


var _prefs := ConfigFile.new()


func _load_prefs() -> void:
	_prefs.load(prefs_path)
	for key in play_options:
		play_options[key] = _prefs.get_value("playtest", key, play_options[key])


func _save_prefs() -> void:
	for key in play_options:
		_prefs.set_value("playtest", key, play_options[key])
	_prefs.save(prefs_path)
