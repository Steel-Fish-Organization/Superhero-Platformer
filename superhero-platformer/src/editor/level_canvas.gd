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

const T := 8
const ZOOMS: Array[float] = [0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 4.0, 6.0]
const GRID := Color(1, 1, 1, 0.07)
const SCREEN_LINE := Color(0.35, 0.8, 1.0, 0.55)
const BOUNDS := Color(1.0, 1.0, 1.0, 0.7)
const ROOM_COLOURS := {"auto": Color(0.45, 0.95, 0.55), "shaft": Color(1.0, 0.65, 0.25), "boss": Color(1.0, 0.4, 0.4)}

var doc: EditorDocument
## The editor, read for what to show: hover_cell, tool, brush, selection...
var editor: Node
var zoom := 2.0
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
			ci.draw_line(Vector2(cell * T) + Vector2(1, 7.5), Vector2(cell * T) + Vector2(3, 7.5), Color(1, 1, 1, 0.8), 1.0)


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
	# The cell grid, when it's big enough to see.
	if show_grid and zoom >= 1.0:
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
	if show_rooms or tool == "rooms":
		for room in _rooms_cache:
			var colour: Color = ROOM_COLOURS.get(room["kind"], Color.WHITE)
			var rect := Rect2(Vector2(room["cell"] * EditorLevel.SCREEN * T), Vector2(room["screens"] * EditorLevel.SCREEN * T))
			ci.draw_rect(rect.grow(-2.0 * px), colour, false, 2.0 * px)
			var label: String = room["name"] + ("  (boss)" if room["kind"] == "boss" else "  (shaft)" if room["kind"] == "shaft" else "")
			_screen_text(ci, rect.position + Vector2(6, 6) * px, label, colour)
		for s: Vector2i in level.room_breaks:
			var x := s.x * EditorLevel.SCREEN.x * T
			var y0 := s.y * EditorLevel.SCREEN.y * T
			ci.draw_dashed_line(Vector2(x, y0), Vector2(x, y0 + EditorLevel.SCREEN.y * T), Color(1.0, 0.35, 0.35), 3.0 * px, 8.0 * px)
	if editor == null:
		return
	# The room tool's preview.
	if tool == "rooms":
		var preview: Variant = editor.get(&"room_preview")
		if preview is Rect2:
			ci.draw_rect(preview, Color(1.0, 0.65, 0.25, 0.15), true)
			ci.draw_rect(preview, Color(1.0, 0.65, 0.25), false, 2.0 * px)
		var edge: Variant = editor.get(&"room_edge")
		if edge is Vector2i:
			var x: int = edge.x * EditorLevel.SCREEN.x * T
			var y0: int = edge.y * EditorLevel.SCREEN.y * T
			ci.draw_line(Vector2(x, y0), Vector2(x, y0 + EditorLevel.SCREEN.y * T), Color(1, 1, 1, 0.8), 3.0 * px)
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
func _screen_text(ci: Node2D, at: Vector2, text: String, colour: Color) -> void:
	var s := 1.0 / zoom
	ci.draw_set_transform(at, 0.0, Vector2(s, s))
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	ci.draw_rect(Rect2(Vector2(-3, -1), Vector2(w + 6, 18)), Color(0, 0, 0, 0.55), true)
	ci.draw_string(font, Vector2(0, 13), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, colour)
	ci.draw_set_transform(Vector2.ZERO)
