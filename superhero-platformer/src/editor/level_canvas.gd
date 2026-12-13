class_name LevelCanvas
extends Control
## The level editor's view of the level: the real tileset in two TileMapLayers,
## with hazards, water, currents and objects drawn over them, then the grid,
## screen edges, rooms, the cursor and the selection on top.
##
## Pans with the middle mouse button, Space + drag, or the arrow keys / WASD
## (the editor drives those); zooms with the wheel, about the mouse. Every
## other mouse event is handed to the editor as `pointer`, with the cell and
## level position under it.

signal pointer(event: InputEvent, cell: Vector2i, world: Vector2)
signal view_changed

const T := Grid.T
## Zoom 2 shows a 16 px tile as 32 screen pixels and a screen as 864 x 480,
## so the hero and the world are the size they always were in the editor.
const DEFAULT_ZOOM := 2.0
const ZOOMS: Array[float] = [0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 4.0, 6.0]
const GRID := Color(1, 1, 1, 0.07)
const SCREEN_LINE := Color(0.35, 0.8, 1.0, 0.55)
const BOUNDS := Color(1.0, 1.0, 1.0, 0.7)
## Drawn rooms solid green, automatic ones dashed blue-grey, boss rooms red.
const ROOM_COLOURS := {"drawn": Color(0.45, 0.95, 0.55), "auto": Color(0.62, 0.72, 0.9), "boss": Color(1.0, 0.4, 0.4)}

var doc: EditorDocument
## The editor, read for what to show: hover_cell, tool, brush, selection...
var editor: Node
var zoom := DEFAULT_ZOOM
var show_grid := true
var show_rooms := true

var world: Node2D
var sky: Node2D
var bg_layer: TileMapLayer
var tile_layer: TileMapLayer
var cells_layer: Node2D
var objects_layer: Node2D
var guides: Node2D

var _shown := {"tiles": {}, "background": {}}
var _panning := false
var _rooms_cache: Array[Dictionary] = []


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	mouse_filter = Control.MOUSE_FILTER_STOP
	world = Node2D.new()
	world.name = "World"
	# Above the canvas's own dark fill even for the layers drawn behind (the
	# sky at -20, the back wall at -10); the editor's dialogs sit higher still.
	world.z_index = 30
	add_child(world)
	sky = _layer("Sky", -20, _draw_sky)
	var tileset := EditorCatalog.tileset()
	bg_layer = TileMapLayer.new()
	bg_layer.name = "Background"
	bg_layer.tile_set = tileset
	bg_layer.z_index = -10
	bg_layer.collision_enabled = false
	world.add_child(bg_layer)
	tile_layer = TileMapLayer.new()
	tile_layer.name = "Tiles"
	tile_layer.tile_set = tileset
	tile_layer.collision_enabled = false
	world.add_child(tile_layer)
	cells_layer = _layer("Cells", 1, _draw_cells)
	objects_layer = _layer("Objects", 2, _draw_objects)
	guides = _layer("Guides", 3, _draw_guides)
	resized.connect(_apply_view)


func _layer(layer_name: String, z: int, painter: Callable) -> Node2D:
	var node := Node2D.new()
	node.name = layer_name
	node.z_index = z
	node.draw.connect(painter.bind(node))
	world.add_child(node)
	return node


# ---------------------------------------------------------------------------
# keeping up with the level
# ---------------------------------------------------------------------------
## Brings the tile layers in line with the level, cell by changed cell, and
## redraws the rest.
func sync() -> void:
	if doc == null:
		return
	_sync_layer(tile_layer, doc.level.tiles, _shown["tiles"])
	_sync_layer(bg_layer, doc.level.background, _shown["background"])
	_rooms_cache = doc.level.compute_rooms()
	sky.queue_redraw()
	cells_layer.queue_redraw()
	objects_layer.queue_redraw()
	guides.queue_redraw()


func _sync_layer(layer: TileMapLayer, cells: Dictionary, shown: Dictionary) -> void:
	for cell in shown.keys():
		if not cells.has(cell):
			layer.erase_cell(cell)
			shown.erase(cell)
	for cell in cells:
		var t: Vector2i = cells[cell]
		if shown.get(cell, Vector2i(-2, -2)) != t:
			var real := EditorCatalog.resolve_tile(t)
			if real.x >= 0:
				layer.set_cell(cell, 0, real)
			else:
				layer.erase_cell(cell)
			shown[cell] = t


## Just these cells, while a stroke is being painted.
func sync_cells(cells: Array) -> void:
	if doc == null:
		return
	for cell in cells:
		for pair in [[tile_layer, doc.level.tiles, _shown["tiles"]], [bg_layer, doc.level.background, _shown["background"]]]:
			var layer: TileMapLayer = pair[0]
			var cells_now: Dictionary = pair[1]
			var shown: Dictionary = pair[2]
			if cells_now.has(cell):
				var real := EditorCatalog.resolve_tile(cells_now[cell])
				if real.x >= 0:
					layer.set_cell(cell, 0, real)
				shown[cell] = cells_now[cell]
			elif shown.has(cell):
				layer.erase_cell(cell)
				shown.erase(cell)
	cells_layer.queue_redraw()
	objects_layer.queue_redraw()
	guides.queue_redraw()


## Throws away what's shown and draws the level afresh (a new level, a load).
func rebuild() -> void:
	tile_layer.clear()
	bg_layer.clear()
	_shown = {"tiles": {}, "background": {}}
	sync()


func redraw_guides() -> void:
	guides.queue_redraw()


func rooms() -> Array[Dictionary]:
	return _rooms_cache


# ---------------------------------------------------------------------------
# view
# ---------------------------------------------------------------------------
## The level point at the middle of the view.
func centre_world() -> Vector2:
	return (size * 0.5 - world.position) / zoom


func look_at_point(point: Vector2) -> void:
	world.position = (size * 0.5 - point * zoom).round()
	_apply_view()


func set_zoom(z: float, about := Vector2(-1, -1)) -> void:
	var anchor := about if about.x >= 0 else size * 0.5
	var point := (anchor - world.position) / zoom
	zoom = clampf(z, ZOOMS[0], ZOOMS[-1])
	world.position = (anchor - point * zoom).round()
	_apply_view()


func zoom_step(step: int, about := Vector2(-1, -1)) -> void:
	var i := 0
	for j in ZOOMS.size():
		if ZOOMS[j] <= zoom + 0.001:
			i = j
	set_zoom(ZOOMS[clampi(i + step, 0, ZOOMS.size() - 1)], about)


func pan_by(pixels: Vector2) -> void:
	world.position = (world.position + pixels).round()
	_apply_view()


## Fits a level rectangle (pixels) in the view.
func frame_rect(rect: Rect2) -> void:
	var fit := minf(size.x / maxf(rect.size.x, 1.0), size.y / maxf(rect.size.y, 1.0)) * 0.95
	var best := ZOOMS[0]
	for z in ZOOMS:
		if z <= fit:
			best = z
	zoom = best
	look_at_point(rect.get_center())


func _apply_view() -> void:
	world.scale = Vector2(zoom, zoom)
	# Keep some of the level in view.
	if doc:
		var level_px := Vector2(doc.level.size_in_tiles() * T) * zoom
		var margin := 120.0
		world.position.x = clampf(world.position.x, -level_px.x + margin, size.x - margin)
		world.position.y = clampf(world.position.y, -level_px.y + margin, size.y - margin)
	queue_redraw()
	guides.queue_redraw()
	view_changed.emit()


func local_to_world(local: Vector2) -> Vector2:
	return (local - world.position) / zoom


func world_to_local(point: Vector2) -> Vector2:
	return point * zoom + world.position


static func world_to_cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / T), floori(point.y / T))


func cell_at(local: Vector2) -> Vector2i:
	return world_to_cell(local_to_world(local))


## The level cells in view, as a rectangle.
func visible_cells() -> Rect2i:
	var a := world_to_cell(local_to_world(Vector2.ZERO)) - Vector2i.ONE
	var b := world_to_cell(local_to_world(size)) + Vector2i.ONE
	return Rect2i(a, b - a)


# ---------------------------------------------------------------------------
# input
# ---------------------------------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				if mb.shift_pressed:
					pan_by(Vector2(60 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -60, 0))
				else:
					zoom_step(1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1, mb.position)
			accept_event()
			return
		var pan_click := mb.button_index == MOUSE_BUTTON_MIDDLE or (mb.button_index == MOUSE_BUTTON_LEFT and _space_held())
		if pan_click and mb.pressed:
			_panning = true
			accept_event()
			return
		if _panning and not mb.pressed and (mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_LEFT):
			_panning = false
			accept_event()
			return
	var mm := event as InputEventMouseMotion
	if mm and _panning:
		pan_by(mm.relative)
		accept_event()
		return
	var me := event as InputEventMouse
	if me:
		if mb and mb.pressed:
			grab_focus()
		var point := local_to_world(me.position)
		pointer.emit(event, world_to_cell(point), point)
		accept_event()


func _space_held() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return Input.is_key_pressed(KEY_SPACE) and not (focus is LineEdit or focus is TextEdit)


func is_panning() -> bool:
	return _panning


# ---------------------------------------------------------------------------
# drawing
# ---------------------------------------------------------------------------
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.04, 0.06), true)


func _draw_sky(ci: Node2D) -> void:
	if doc == null:
		return
	var rect := Rect2(Vector2.ZERO, Vector2(doc.level.size_in_tiles() * T))
	ci.draw_rect(rect, EditorIcons.THEME_SKY[doc.level.theme_row()], true)


func _draw_cells(ci: Node2D) -> void:
	if doc == null:
		return
	var level := doc.level
	for cell in level.water:
		EditorIcons.draw_water_cell(ci, Vector2(cell * T), not level.water.has(cell + Vector2i.UP))
	for cell in level.currents:
		EditorIcons.draw_current_cell(ci, Vector2(cell * T), level.currents[cell])
	for cell in level.hazards:
		var h: Dictionary = level.hazards[cell]
		EditorIcons.draw_hazard_cell(ci, h["look"], Vector2(cell * T))
		if float(h.get("on", 0.0)) > 0.0 and float(h.get("off", 0.0)) > 0.0:
			# A cycling hazard gets a dotted underline.
			ci.draw_line(Vector2(cell * T) + Vector2(2, T - 1.5), Vector2(cell * T) + Vector2(6, T - 1.5), Color(1, 1, 1, 0.8), 2.0)


func _draw_objects(ci: Node2D) -> void:
	if doc == null:
		return
	var dragging: int = editor.get(&"drag_uid") if editor else -1
	for obj in doc.level.objects:
		var props := EditorCatalog.full_props(obj)
		var pos := EditorCatalog.object_position(obj)
		var tint := Color(1, 1, 1, 0.55) if obj["uid"] == dragging else Color.WHITE
		EditorIcons.draw_object(ci, obj["type"], pos, props, tint)
		var rect := EditorIcons.object_rect(obj["type"], props)
		if String(props.get("carries", "")) != "":
			EditorIcons.draw_carried(ci, String(props["carries"]), pos + Vector2(0, rect.position.y))
		var paths := String(props.get("paths", ""))
		if paths != "":
			var at := pos + rect.position + Vector2(rect.size.x, 0)
			EditorIcons._tag(ci, at + Vector2(2, 2), paths, Color(0.6, 0.85, 1.0))
		if EditorCatalog.is_boss(obj["type"]):
			EditorIcons._tag(ci, pos + Vector2(0, rect.position.y - 3), "BOSS", Color(1.0, 0.45, 0.4))


func _draw_guides(ci: Node2D) -> void:
	if doc == null:
		return
	var level := doc.level
	var px := 1.0 / zoom
	var full := Rect2(Vector2.ZERO, Vector2(level.size_in_tiles() * T))
	var view := visible_cells().intersection(Rect2i(Vector2i.ZERO, level.size_in_tiles()))
	# The cell grid, when it's big enough to see (cells 8 screen px or more).
	if show_grid and zoom * T >= 8.0:
		for x in range(view.position.x, view.end.x + 1):
			ci.draw_line(Vector2(x * T, view.position.y * T), Vector2(x * T, view.end.y * T), GRID, -1.0)
		for y in range(view.position.y, view.end.y + 1):
			ci.draw_line(Vector2(view.position.x * T, y * T), Vector2(view.end.x * T, y * T), GRID, -1.0)
	# Screen edges.
	for sx in range(1, level.size.x):
		var x := sx * EditorLevel.SCREEN.x * T
		ci.draw_line(Vector2(x, 0), Vector2(x, full.size.y), SCREEN_LINE, -1.0)
	for sy in range(1, level.size.y):
		var y := sy * EditorLevel.SCREEN.y * T
		ci.draw_line(Vector2(0, y), Vector2(full.size.x, y), SCREEN_LINE, -1.0)
	ci.draw_rect(full, BOUNDS, false, -1.0)
	var tool: String = editor.get(&"tool") if editor else ""
	# Rooms.
	if tool == "rooms":
		_draw_rooms_tool(ci, px)
	elif show_rooms:
		for room in _rooms_cache:
			var colour: Color = ROOM_COLOURS.get(room["kind"], Color.WHITE)
			var rect := Rect2(Vector2(room["cell"] * EditorLevel.SCREEN * T), Vector2(room["screens"] * EditorLevel.SCREEN * T))
			if room["kind"] == "auto":
				_dashed_rect(ci, rect.grow(-2.0 * px), colour, 2.0 * px)
			else:
				ci.draw_rect(rect.grow(-2.0 * px), colour, false, 2.0 * px)
			var label: String = room["name"] + ("  (boss)" if room["kind"] == "boss" else "  (auto)" if room["kind"] == "auto" else "")
			_screen_text(ci, rect.position + Vector2(6, 6) * px, label, colour)
	if editor == null:
		return
	# Selection.
	var sel: Dictionary = doc.level.object_by_uid(editor.get(&"selected_uid"))
	if not sel.is_empty():
		var r := EditorIcons.object_rect(sel["type"], EditorCatalog.full_props(sel))
		var box := Rect2(EditorCatalog.object_position(sel) + r.position, r.size).grow(2.0 * px)
		ci.draw_rect(box, Color(1.0, 0.85, 0.35), false, 1.5 * px)
	var cells: Array = editor.get(&"selected_cells")
	for cell in cells:
		ci.draw_rect(Rect2(Vector2(cell * T), Vector2(T, T)), Color(1.0, 0.85, 0.35), false, 1.5 * px)
	# The rectangle being dragged out.
	var rect_drag: Variant = editor.get(&"rect_preview")
	if rect_drag is Rect2i:
		var rr := Rect2(Vector2((rect_drag as Rect2i).position * T), Vector2((rect_drag as Rect2i).size * T))
		var erase: bool = editor.get(&"rect_erasing")
		ci.draw_rect(rr, Color(1, 0.3, 0.3, 0.2) if erase else Color(1, 1, 1, 0.15), true)
		ci.draw_rect(rr, Color(1, 0.4, 0.4) if erase else Color(1, 1, 1, 0.9), false, 1.0 * px)
		_screen_text(ci, rr.end + Vector2(4, 4) * px, "%d x %d" % [(rect_drag as Rect2i).size.x, (rect_drag as Rect2i).size.y], Color.WHITE)
	# The cell under the mouse, with a ghost of what would go there.
	var hover: Vector2i = editor.get(&"hover_cell")
	if level.in_bounds(hover) and not is_panning() and tool != "rooms":
		var brush: String = editor.get(&"brush")
		var e := EditorCatalog.entry(brush)
		if tool in ["pencil", "rect", "fill"] and e.get("kind", "") == "object" and rect_drag == null:
			EditorIcons.draw_object(ci, brush, EditorCatalog.anchor_position(e.get("anchor", "floor"), hover),
				EditorCatalog.full_props({"type": brush, "props": {}}), Color(1, 1, 1, 0.45))
		elif tool in ["pencil", "rect", "fill"] and e.get("kind", "") in ["tile", "bg"] and rect_drag == null:
			var tile: Vector2i = editor.get(&"brush_tile")
			if tile.x < 0:
				tile = Vector2i(e["col"], level.theme_row())
			EditorIcons.draw_tile(ci, tile, Rect2(Vector2(hover * T), Vector2(T, T)), Color(1, 1, 1, 0.55))
		elif e.get("kind", "") == "bg_fill" and tool == "pencil":
			var s := EditorLevel.screen_of(hover)
			ci.draw_rect(Rect2(Vector2(s * EditorLevel.SCREEN * T), Vector2(EditorLevel.SCREEN * T)), Color(1, 1, 1, 0.08), true)
		var colour := Color(1, 0.4, 0.4) if tool == "eraser" else Color(1, 1, 1, 0.9)
		ci.draw_rect(Rect2(Vector2(hover * T), Vector2(T, T)), colour, false, 1.0 * px)


## Text that stays the same size on screen whatever the zoom.
func _screen_text(ci: Node2D, at: Vector2, text: String, colour: Color, font_size := 13) -> void:
	var s := 1.0 / zoom
	ci.draw_set_transform(at, 0.0, Vector2(s, s))
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	ci.draw_rect(Rect2(Vector2(-3, -1), Vector2(w + 6, font_size + 5)), Color(0, 0, 0, 0.55), true)
	ci.draw_string(font, Vector2(0, font_size), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
	ci.draw_set_transform(Vector2.ZERO)


func _dashed_rect(ci: Node2D, r: Rect2, colour: Color, width: float) -> void:
	var dash := 10.0 / zoom
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		ci.draw_dashed_line(corners[i], corners[(i + 1) % 4], colour, width, dash)


# ---------------------------------------------------------------------------
# the Rooms tool
# ---------------------------------------------------------------------------
const HANDLE_PX := 30.0
const HANDLE_GAP_PX := 12.0
const HANDLE_TIPS := {
	"left": "Add a column of screens on the left", "right": "Add a column of screens on the right",
	"top": "Add a row of screens on top", "bottom": "Add a row of screens at the bottom",
}


## The + tabs round the level, side -> Rect2 in level pixels. Each sits in the
## middle of the part of its edge that's in view, so there's always one to hand.
func room_handles() -> Dictionary:
	if doc == null:
		return {}
	var level_px := Vector2(doc.level.size_in_tiles() * T)
	var h := HANDLE_PX / zoom
	var gap := HANDLE_GAP_PX / zoom
	var view := Rect2(local_to_world(Vector2.ZERO), size / zoom)
	var cy := clampf(view.get_center().y, h, maxf(level_px.y - h, h))
	var cx := clampf(view.get_center().x, h, maxf(level_px.x - h, h))
	return {
		"left": Rect2(Vector2(-gap - h, cy - h * 0.5), Vector2(h, h)),
		"right": Rect2(Vector2(level_px.x + gap, cy - h * 0.5), Vector2(h, h)),
		"top": Rect2(Vector2(cx - h * 0.5, -gap - h), Vector2(h, h)),
		"bottom": Rect2(Vector2(cx - h * 0.5, level_px.y + gap), Vector2(h, h)),
	}


## The + tab under a level point: "left", "right", "top", "bottom" or "".
func handle_at(point: Vector2) -> String:
	var handles := room_handles()
	for side in handles:
		if (handles[side] as Rect2).grow(2.0 / zoom).has_point(point):
			return side
	return ""


func _draw_rooms_tool(ci: Node2D, px: float) -> void:
	var level := doc.level
	var screen := Vector2(EditorLevel.SCREEN * T)
	# Every screen: those no room covers are faint.
	var covered := {}
	for room in _rooms_cache:
		var r := EditorLevel.room_rect(room)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				covered[Vector2i(x, y)] = true
	for sy in level.size.y:
		for sx in level.size.x:
			if covered.has(Vector2i(sx, sy)):
				continue
			var rect := Rect2(Vector2(sx, sy) * screen, screen)
			ci.draw_rect(rect, Color(0.0, 0.0, 0.0, 0.35), true)
			_dashed_rect(ci, rect.grow(-3.0 * px), Color(1, 1, 1, 0.18), 1.0 * px)
			_screen_text(ci, rect.position + Vector2(8, 8) * px, "no room", Color(1, 1, 1, 0.4), 12)
	var selected: Dictionary = editor.call(&"selected_room_info")
	for room in _rooms_cache:
		var kind: String = room["kind"]
		var colour: Color = ROOM_COLOURS.get(kind, Color.WHITE)
		var r := EditorLevel.room_rect(room)
		var rect := Rect2(Vector2(r.position) * screen, Vector2(r.size) * screen)
		ci.draw_rect(rect, Color(colour, 0.06 if kind == "auto" else 0.12), true)
		for x in range(1, r.size.x):
			ci.draw_line(rect.position + Vector2(x * screen.x, 0), rect.position + Vector2(x * screen.x, rect.size.y), Color(colour, 0.3), 1.0 * px)
		for y in range(1, r.size.y):
			ci.draw_line(rect.position + Vector2(0, y * screen.y), rect.position + Vector2(rect.size.x, y * screen.y), Color(colour, 0.3), 1.0 * px)
		if kind == "auto":
			_dashed_rect(ci, rect.grow(-3.0 * px), colour, 2.0 * px)
		else:
			ci.draw_rect(rect.grow(-3.0 * px), colour, false, 3.0 * px)
		var label := "%s   %d x %d" % [room["name"], r.size.x, r.size.y]
		label += {"auto": "   auto", "boss": "   boss", "drawn": ""}[kind]
		_screen_text(ci, rect.position + Vector2(10, 10) * px, label, colour, 15)
		if not selected.is_empty() and selected["cell"] == room["cell"]:
			ci.draw_rect(rect.grow(-7.0 * px), Color(1.0, 0.85, 0.35), false, 3.0 * px)
	# The edge under the mouse.
	var edge: Variant = editor.get(&"room_edge")
	if edge is Dictionary:
		var a: Vector2i = edge["a"]
		var b: Vector2i = edge["b"]
		var from: Vector2
		var to: Vector2
		if a.y == b.y:
			from = Vector2(b.x * screen.x, b.y * screen.y)
			to = from + Vector2(0, screen.y)
		else:
			from = Vector2(b.x * screen.x, b.y * screen.y)
			to = from + Vector2(screen.x, 0)
		var colour := Color(1.0, 0.45, 0.4) if edge["action"] == "split" else Color(0.45, 0.95, 0.55)
		ci.draw_line(from, to, colour, 5.0 * px)
		var mid := (from + to) * 0.5
		_screen_text(ci, mid + Vector2(10, -10) * px, "click: split the room here" if edge["action"] == "split" else "click: join these rooms", colour)
	# The room being dragged out.
	var preview: Variant = editor.get(&"room_preview")
	if preview is Dictionary:
		var r: Rect2i = preview["rect"]
		var rect := Rect2(Vector2(r.position) * screen, Vector2(r.size) * screen)
		ci.draw_rect(rect, Color(1.0, 0.65, 0.25, 0.18), true)
		ci.draw_rect(rect, Color(1.0, 0.65, 0.25), false, 3.0 * px)
		var text := "%d x %d screen%s  -  %s" % [r.size.x, r.size.y, "" if r.get_area() == 1 else "s",
			"one screen" if r.get_area() == 1 else ("scrolls sideways" if r.size.y == 1 else "scrolls up and down")]
		if preview["grows"]:
			text += "  -  grows the level"
		_screen_text(ci, rect.position + Vector2(10, 34) * px, text, Color(1.0, 0.75, 0.4), 15)
	# The + tabs.
	var hovered: String = editor.get(&"room_handle")
	var handles := room_handles()
	for side in handles:
		var hr: Rect2 = handles[side]
		var on: bool = side == hovered
		ci.draw_rect(hr, Color(0.24, 0.21, 0.1) if on else Color(0.12, 0.14, 0.22), true)
		ci.draw_rect(hr, Color(1.0, 0.85, 0.35) if on else Color(0.35, 0.75, 1.0), false, 1.5 * px)
		var c := hr.get_center()
		var arm := hr.size.x * 0.28
		var lc := Color(1.0, 0.85, 0.35) if on else Color.WHITE
		ci.draw_line(c - Vector2(arm, 0), c + Vector2(arm, 0), lc, 3.0 * px)
		ci.draw_line(c - Vector2(0, arm), c + Vector2(0, arm), lc, 3.0 * px)
		if on:
			var at := hr.position + Vector2(hr.size.x + 6.0 * px, 6.0 * px)
			if side == "right":
				at = hr.position + Vector2(-260.0 * px, hr.size.y + 6.0 * px)
			elif side in ["top", "bottom"]:
				at = hr.position + Vector2(hr.size.x + 6.0 * px, 6.0 * px)
			_screen_text(ci, at, HANDLE_TIPS[side], lc)
