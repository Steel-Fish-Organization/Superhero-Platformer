class_name RouteDiagram
extends Control
## The Stage panel's picture of a route: each stage a box, columns by how far
## along the run it is, arrows for where each outcome leads (H gold, N grey,
## D red), and the stage being placed highlighted. Outcomes that end the run
## get a short END stub. Links that placing the stage would cut are drawn dashed.

const BOX := Vector2(112, 34)
const GAP := Vector2(32, 14)
const CODE_COLOURS := {"H": Color(1.0, 0.85, 0.35), "N": Color(0.7, 0.75, 0.85), "D": Color(1.0, 0.45, 0.4)}

var stages := {}
var first: StringName = &""
var highlight: StringName = &""
## [[stage, code]] that will end the run once the stage is placed.
var cut: Array = []

var _boxes := {}
## Drawn smaller to fit the control when the route is wide.
var _scale := 1.0
var _needed := Vector2.ONE


func show_route(the_stages: Dictionary, the_first: StringName, the_highlight: StringName, the_cut := []) -> void:
	stages = the_stages
	first = the_first
	highlight = the_highlight
	cut = the_cut
	_layout()
	queue_redraw()


func _layout() -> void:
	_boxes.clear()
	var cols := EditorRoute.columns(stages, first)
	var per_col := {}
	for id in stages:
		var c: int = cols[id]
		if not per_col.has(c):
			per_col[c] = []
		per_col[c].append(id)
	var tallest := 0
	var last := 0
	for c in per_col:
		tallest = maxi(tallest, per_col[c].size())
		last = maxi(last, c)
	var height := tallest * (BOX.y + GAP.y)
	for c in per_col:
		var list: Array = per_col[c]
		var top := (height - list.size() * (BOX.y + GAP.y)) * 0.5 + 18.0
		for i in list.size():
			_boxes[list[i]] = Rect2(Vector2(8 + c * (BOX.x + GAP.x), top + i * (BOX.y + GAP.y)), BOX)
	# Outcomes that end the run get a short stub and END beside their box,
	# rather than a column of their own.
	_needed = Vector2(8 + (last + 1) * (BOX.x + GAP.x), height + 36)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.05, 0.09), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.22, 0.3, 0.48), false, 1.0)
	if stages.is_empty():
		draw_string(font, Vector2(10, 24), "No route", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.55, 0.6, 0.72))
		return
	_scale = clampf(minf(size.x / _needed.x, size.y / _needed.y), 0.4, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_scale, _scale))
	draw_string(font, Vector2(8, 13), "H hero   N neutral   D dark      outlined: this stage", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.55, 0.6, 0.72))
	var cut_keys := {}
	for link in cut:
		cut_keys["%s:%s" % [link[0], link[1]]] = true
	# Arrows first, under the boxes. Outcomes going the same way share one
	# arrow, labelled with all their codes.
	for id in stages:
		if not _boxes.has(id):
			continue
		var targets := {}
		for code in EditorRoute.CODES:
			var to := StringName(stages[id].get(code, &""))
			if to == &"" or not stages.has(to):
				to = &"@end"
			if not targets.has(to):
				targets[to] = ""
			targets[to] += code
		var i := 0
		for to in targets:
			var codes: String = targets[to]
			var from_r: Rect2 = _boxes[id]
			var off := (i - (targets.size() - 1) * 0.5) * 8.0
			if to == &"@end":
				var colour_end: Color = CODE_COLOURS[codes[0]] if codes.length() == 1 else Color(0.8, 0.85, 0.95)
				# Down from the box's bottom edge, clear of the arrows on its right.
				var s0 := Vector2(from_r.end.x - 10, from_r.end.y)
				var s1 := s0 + Vector2(0, 7)
				draw_line(s0, s1, Color(colour_end, 0.8), 1.5)
				draw_rect(Rect2(s1 + Vector2(-3, 0), Vector2(6, 2)), colour_end, true)
				draw_string(font, s1 + Vector2(-34 if codes.length() < 3 else -20, 0), "END" if codes.length() == 3 else codes + " END",
					HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(colour_end, 0.9))
				i += 1
				continue
			var to_r: Rect2 = _boxes[to]
			var a := Vector2(from_r.end.x, from_r.get_center().y + off)
			var b := Vector2(to_r.position.x, to_r.get_center().y + off * 0.5)
			if to_r.position.x <= from_r.position.x:
				# Back along the route (or to itself): round the bottom.
				a = Vector2(from_r.get_center().x, from_r.end.y)
				b = Vector2(to_r.get_center().x + 6, to_r.end.y)
			var colour: Color = CODE_COLOURS[codes[0]] if codes.length() == 1 else Color(0.8, 0.85, 0.95)
			var was_cut := cut_keys.has("%s:%s" % [id, codes[0]])
			if was_cut:
				draw_dashed_line(a, b, Color(colour, 0.5), 1.5, 4.0)
			else:
				draw_line(a, b, colour, 1.5, true)
			var dir := (b - a).normalized()
			var side := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([b, b - dir * 7 + side * 3.5, b - dir * 7 - side * 3.5]), colour)
			var mid := a.lerp(b, 0.45) + Vector2(-6, -3)
			draw_string(font, mid, codes, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, colour)
			i += 1
	for id: StringName in _boxes:
		var r: Rect2 = _boxes[id]
		var on: bool = id == highlight
		draw_rect(r, Color(0.24, 0.21, 0.1) if on else Color(0.12, 0.14, 0.22), true)
		draw_rect(r, Color(1.0, 0.85, 0.35) if on else Color(0.35, 0.75, 1.0, 0.7), false, 2.0 if on else 1.0)
		var name := String(stages[id].get("name", id))
		draw_string(font, r.position + Vector2(5, 14), name, HORIZONTAL_ALIGNMENT_LEFT, BOX.x - 8, 10,
			Color(1.0, 0.85, 0.35) if on else Color(0.85, 0.95, 1.0))
		draw_string(font, r.position + Vector2(5, 28), String(id) + ("  (start)" if id == first else ""),
			HORIZONTAL_ALIGNMENT_LEFT, BOX.x - 8, 10, Color(0.55, 0.6, 0.72))
