class_name EditorIcons
extends RefCounted
## How the editor draws things: tiles from the real tileset, enemies and bosses
## from their own scene's sprite (first frame), and the things the game draws
## in code (pickups, caches, civilians, hooks, doors...) the way their scripts
## draw them. Hazard, water and current cells get a look of their own.
##
## Everything draws in level pixels around the object's anchor position, so
## the same calls serve the canvas and, scaled, the palette.

const OUTLINE := Color(0.08, 0.08, 0.14)
const THEME_SKY: Array[Color] = [
	Color(0.09, 0.1, 0.14), Color(0.07, 0.08, 0.2), Color(0.42, 0.66, 0.95),
	Color(0.28, 0.07, 0.06), Color(0.72, 0.84, 0.95), Color(0.06, 0.18, 0.38),
]

static var _sprites := {}


# ---------------------------------------------------------------------------
# sprites taken from scenes
# ---------------------------------------------------------------------------
## {"texture": Texture2D, "rect": Rect2 relative to the scene's origin,
## "modulate": Color, "flip": bool}, or {} when the scene has no sprite.
static func sprite_of(scene_path: String) -> Dictionary:
	if _sprites.has(scene_path):
		return _sprites[scene_path]
	var info := {}
	if ResourceLoader.exists(scene_path):
		var packed := load(scene_path) as PackedScene
		var inst := packed.instantiate() if packed else null
		if inst:
			var spr := _find_sprite(inst)
			if spr:
				info = _sprite_info(spr, inst)
			inst.free()
	_sprites[scene_path] = info
	return info


static func _find_sprite(node: Node) -> Node2D:
	for child in node.get_children():
		if (child is Sprite2D and (child as Sprite2D).texture) or (child is AnimatedSprite2D and (child as AnimatedSprite2D).sprite_frames):
			return child
	for child in node.get_children():
		var found := _find_sprite(child)
		if found:
			return found
	return null


static func _sprite_info(spr: Node2D, root: Node) -> Dictionary:
	var tex: Texture2D
	var centered := true
	var offset := Vector2.ZERO
	var flip := false
	if spr is Sprite2D:
		var s := spr as Sprite2D
		var region := Rect2(Vector2.ZERO, s.texture.get_size())
		if s.region_enabled:
			region = s.region_rect
		if s.hframes > 1 or s.vframes > 1:
			var frame_size := region.size / Vector2(s.hframes, s.vframes)
			var coords := Vector2(s.frame % s.hframes, s.frame / s.hframes)
			region = Rect2(region.position + coords * frame_size, frame_size)
		var atlas := AtlasTexture.new()
		atlas.atlas = s.texture
		atlas.region = region
		tex = atlas
		centered = s.centered
		offset = s.offset
		flip = s.flip_h
	else:
		var a := spr as AnimatedSprite2D
		var anim := a.animation
		if not a.sprite_frames.has_animation(anim) or a.sprite_frames.get_frame_count(anim) == 0:
			var names := a.sprite_frames.get_animation_names()
			if names.is_empty():
				return {}
			anim = names[0]
		tex = a.sprite_frames.get_frame_texture(anim, 0)
		centered = a.centered
		offset = a.offset
		flip = a.flip_h
	if tex == null:
		return {}
	# Where the sprite sits relative to the scene's root.
	var pos := Vector2.ZERO
	var scl := Vector2.ONE
	var node: Node = spr
	var modulate := Color.WHITE
	while node and node != root:
		if node is Node2D:
			pos = (node as Node2D).position + pos * (node as Node2D).scale
			scl *= (node as Node2D).scale
		if node is CanvasItem:
			modulate *= (node as CanvasItem).modulate
		node = node.get_parent()
	modulate *= (spr as CanvasItem).self_modulate
	var size := tex.get_size() * scl.abs()
	var top_left := pos + offset * scl.abs() - (size * 0.5 if centered else Vector2.ZERO)
	return {"texture": tex, "rect": Rect2(top_left, size), "modulate": modulate, "flip": flip}


# ---------------------------------------------------------------------------
# tiles
# ---------------------------------------------------------------------------
static func draw_tile(ci: CanvasItem, tile: Vector2i, rect: Rect2, modulate := Color.WHITE) -> void:
	var source := EditorCatalog.atlas()
	var real := EditorCatalog.resolve_tile(tile)
	if source == null or real.x < 0:
		draw_missing(ci, rect)
		return
	ci.draw_texture_rect_region(source.texture, rect, Rect2(source.get_tile_texture_region(real)), modulate)


static func draw_missing(ci: CanvasItem, rect: Rect2) -> void:
	ci.draw_rect(rect, Color(0.3, 0.1, 0.15), true)
	ci.draw_line(rect.position, rect.end, Color(1, 0.4, 0.4), 1.0)


# ---------------------------------------------------------------------------
# cells
# ---------------------------------------------------------------------------
static func hazard_colour(look: String) -> Color:
	match look:
		"spikes":
			return Color(0.78, 0.8, 0.88)
		"flame_jet":
			return Color(1.0, 0.55, 0.15)
		"electric":
			return Color(1.0, 0.95, 0.35)
		"lava":
			return Color(1.0, 0.35, 0.1)
		"ice_spikes":
			return Color(0.65, 0.9, 1.0)
		"thorns":
			return Color(0.4, 0.75, 0.3)
		"urchin":
			return Color(0.65, 0.4, 0.85)
	return Color.MAGENTA


## One hazard cell, a tile (Grid.T) square at `at` (top-left).
static func draw_hazard_cell(ci: CanvasItem, look: String, at: Vector2) -> void:
	var c := hazard_colour(look)
	var t := float(Grid.T)
	match look:
		"spikes", "ice_spikes":
			for i in 2:
				var x := at.x + i * t * 0.5
				ci.draw_colored_polygon(PackedVector2Array([Vector2(x, at.y + t), Vector2(x + t * 0.25, at.y + 1), Vector2(x + t * 0.5, at.y + t)]), c)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(x + t * 0.25, at.y + 1), Vector2(x + t * 0.5, at.y + t), Vector2(x + t * 0.25, at.y + t)]), c.darkened(0.3))
		"flame_jet":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(at.x + 2, at.y + t), Vector2(at.x + 3, at.y + 7),
				Vector2(at.x + 8, at.y), Vector2(at.x + 13, at.y + 7), Vector2(at.x + 14, at.y + t)]), c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(at.x + 5, at.y + t), Vector2(at.x + 8, at.y + 6),
				Vector2(at.x + 11, at.y + t)]), Color(1.0, 0.9, 0.4))
		"electric":
			ci.draw_rect(Rect2(at + Vector2(0, t - 4), Vector2(t, 4)), Color(0.4, 0.4, 0.5), true)
			ci.draw_polyline(PackedVector2Array([at + Vector2(0, 10), at + Vector2(4, 4), at + Vector2(8, 10),
				at + Vector2(12, 4), at + Vector2(16, 10)]), c, 1.5)
		"lava":
			ci.draw_rect(Rect2(at, Vector2(t, t)), c, true)
			ci.draw_rect(Rect2(at, Vector2(t, 3)), Color(1.0, 0.75, 0.25), true)
			ci.draw_rect(Rect2(at + Vector2(3, 7), Vector2(4, 1)), Color(1.0, 0.6, 0.2), true)
			ci.draw_rect(Rect2(at + Vector2(9, 11), Vector2(4, 1)), Color(1.0, 0.6, 0.2), true)
		"thorns":
			ci.draw_rect(Rect2(at + Vector2(0, 10), Vector2(t, 6)), c.darkened(0.3), true)
			for p in [Vector2(2, 10), Vector2(7, 9), Vector2(12, 10)]:
				ci.draw_line(at + p, at + p + Vector2(2, -6), c, 1.5)
		"urchin":
			ci.draw_circle(at + Vector2(8, 10), 4.5, c)
			for a in 8:
				var d := Vector2.from_angle(a * TAU / 8.0)
				ci.draw_line(at + Vector2(8, 10) + d * 4.0, at + Vector2(8, 10) + d * 7.0, c.lightened(0.3), 1.0)
		_:
			ci.draw_rect(Rect2(at, Vector2(t, t)), Color(1, 0, 1, 0.5), true)


static func draw_water_cell(ci: CanvasItem, at: Vector2, surface: bool) -> void:
	ci.draw_rect(Rect2(at, Vector2(Grid.T, Grid.T)), Color(0.25, 0.55, 1.0, 0.35), true)
	if surface:
		ci.draw_rect(Rect2(at, Vector2(Grid.T, 2)), Color(0.75, 0.9, 1.0, 0.85), true)


static func draw_current_cell(ci: CanvasItem, at: Vector2, dir: String) -> void:
	ci.draw_rect(Rect2(at, Vector2(Grid.T, Grid.T)), Color(0.3, 0.95, 0.8, 0.18), true)
	draw_arrow(ci, at + Vector2(Grid.HALF, Grid.HALF), EditorCatalog.CURRENT_DIRS.get(dir, Vector2.RIGHT), 5.0, Color(0.55, 1.0, 0.9, 0.9), 1.5)


static func draw_arrow(ci: CanvasItem, centre: Vector2, dir: Vector2, half: float, colour: Color, width := 1.0) -> void:
	var tip := centre + dir * half
	var tail := centre - dir * half
	ci.draw_line(tail, tip, colour, width)
	var side := Vector2(-dir.y, dir.x)
	ci.draw_line(tip, tip - dir * half * 0.7 + side * half * 0.6, colour, width)
	ci.draw_line(tip, tip - dir * half * 0.7 - side * half * 0.6, colour, width)


# ---------------------------------------------------------------------------
# objects
# ---------------------------------------------------------------------------
## The object's look around `pos`, its anchor position. `props` is its full
## property set (EditorCatalog.full_props), or {} for a palette icon.
static func draw_object(ci: CanvasItem, type: String, pos: Vector2, props := {}, modulate := Color.WHITE) -> void:
	var e := EditorCatalog.entry(type)
	var group: String = e.get("group", "")
	if group in ["enemy", "boss"]:
		var info := sprite_of(e.get("scene", ""))
		if not info.is_empty():
			var r: Rect2 = info["rect"]
			var rect := Rect2(pos + r.position, r.size)
			if info["flip"]:
				rect = Rect2(rect.position + Vector2(rect.size.x, 0), Vector2(-rect.size.x, rect.size.y))
			ci.draw_texture_rect(info["texture"], rect, false, info["modulate"] * modulate)
			return
		ci.draw_rect(Rect2(pos + Vector2(-6, -12), Vector2(12, 12)), Color(0.9, 0.3, 0.3) * modulate, true)
		return
	match type:
		"health_small":
			_capsule(ci, pos, Vector2(6, 5), Color(1.0, 0.45, 0.5), Color(1.0, 0.85, 0.85))
		"health_large":
			_capsule(ci, pos, Vector2(10, 9), Color(1.0, 0.45, 0.5), Color(1.0, 0.85, 0.85))
		"energy_small":
			_capsule(ci, pos, Vector2(6, 5), Color(0.35, 0.75, 1.0), Color(1.0, 0.9, 0.45))
		"energy_large":
			_capsule(ci, pos, Vector2(10, 9), Color(0.35, 0.75, 1.0), Color(1.0, 0.9, 0.45))
		"extra_life":
			ci.draw_circle(pos + Vector2(0, -6), 5.0, Color(0.35, 0.45, 1.0))
			ci.draw_rect(Rect2(pos + Vector2(-3, -7), Vector2(6, 3)), Color(0.9, 0.95, 1.0), true)
			ci.draw_rect(Rect2(pos + Vector2(-1, -6), Vector2(1, 1)), Color(0.1, 0.1, 0.2), true)
			ci.draw_rect(Rect2(pos + Vector2(1, -6), Vector2(1, 1)), Color(0.1, 0.1, 0.2), true)
		"tank":
			ci.draw_rect(Rect2(pos + Vector2(-6, -13), Vector2(12, 13)), Color(0.1, 0.12, 0.2), true)
			ci.draw_rect(Rect2(pos + Vector2(-5, -12), Vector2(10, 11)), Color(0.35, 0.75, 1.0), true)
			ci.draw_rect(Rect2(pos + Vector2(-1, -10), Vector2(2, 7)), Color.WHITE, true)
			ci.draw_rect(Rect2(pos + Vector2(-3, -8), Vector2(6, 2)), Color.WHITE, true)
		"bomb", "ricochet":
			var tint := Color(1, 0.55, 0.3) if type == "bomb" else Color(0.55, 1, 0.6)
			ci.draw_rect(Rect2(pos + Vector2(-5, -15), Vector2(10, 15)), OUTLINE, true)
			ci.draw_rect(Rect2(pos + Vector2(-4, -14), Vector2(8, 13)), tint, true)
			ci.draw_rect(Rect2(pos + Vector2(-2, -17), Vector2(4, 3)), Color(0.75, 0.78, 0.85), true)
			ci.draw_rect(Rect2(pos + Vector2(-4, -9), Vector2(8, 5)), Color(0.1, 0.1, 0.18), true)
			ci.draw_string(ThemeDB.fallback_font, pos + Vector2(-3, -4.5), type.substr(0, 1).to_upper(),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color.WHITE)
		"upgrade_cache", "letter_cache":
			var gold := type == "upgrade_cache"
			var colour := Color(1.0, 0.8, 0.3) if gold else Color(0.9, 0.95, 1.0)
			var rect := Rect2(pos + Vector2(-6, -14), Vector2(12, 12))
			ci.draw_rect(rect.grow(1.0), OUTLINE, true)
			ci.draw_rect(rect, colour, true)
			ci.draw_rect(Rect2(rect.position + Vector2(2, 2), Vector2(8, 8)), colour.darkened(0.35), true)
			if not gold:
				ci.draw_string(ThemeDB.fallback_font, pos + Vector2(-3, -4), String(props.get("letter", "A")),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)
		"start":
			var hero := sprite_of("res://src/player.tscn")
			if not hero.is_empty():
				var r: Rect2 = hero["rect"]
				ci.draw_texture_rect(hero["texture"], Rect2(pos + r.position, r.size), false, modulate)
			else:
				ci.draw_rect(Rect2(pos + Vector2(-4, -24), Vector2(8, 24)), Color(0.35, 0.45, 1.0), true)
			_tag(ci, pos + Vector2(0, -27), "START", Color(0.45, 1.0, 0.55))
		"goal":
			ci.draw_rect(Rect2(pos + Vector2(-10, -34), Vector2(20, 34)), Color(0.35, 0.95, 1.0, 0.25), true)
			ci.draw_rect(Rect2(pos + Vector2(-11, -36), Vector2(22, 3)), Color(0.8, 0.9, 1.0), true)
			ci.draw_rect(Rect2(pos + Vector2(-11, -34), Vector2(3, 34)), Color(0.8, 0.9, 1.0), true)
			ci.draw_rect(Rect2(pos + Vector2(8, -34), Vector2(3, 34)), Color(0.8, 0.9, 1.0), true)
		"checkpoint":
			ci.draw_rect(Rect2(pos + Vector2(-1, -24), Vector2(2, 24)), Color(0.55, 0.58, 0.68), true)
			ci.draw_colored_polygon(PackedVector2Array([pos + Vector2(1, -24), pos + Vector2(11, -20), pos + Vector2(1, -16)]),
				Color(0.35, 0.95, 1.0))
		"civilian":
			var body := Color(0.95, 0.75, 0.3)
			ci.draw_rect(Rect2(pos + Vector2(-3, -10), Vector2(6, 7)), body, true)
			ci.draw_circle(pos + Vector2(0, -13), 3.0, body)
			ci.draw_rect(Rect2(pos + Vector2(-2, -3), Vector2(1.5, 3)), body.darkened(0.3), true)
			ci.draw_rect(Rect2(pos + Vector2(0.5, -3), Vector2(1.5, 3)), body.darkened(0.3), true)
			var who := String(props.get("display_name", ""))
			if who != "":
				ci.draw_rect(Rect2(pos + Vector2(-4, -11), Vector2(8, 1.5)), Color(0.4, 0.85, 1.0), true)
			var clock := float(props.get("danger_time", 0.0))
			var label := who
			if clock > 0.0:
				label += ("  " if who != "" else "") + "%ds" % int(clock)
			if label != "":
				_tag(ci, pos + Vector2(0, -18), label, Color(1.0, 0.45, 0.4) if clock > 0.0 else Color(0.85, 0.95, 1.0))
		"hook":
			ci.draw_line(pos + Vector2(0, -10), pos + Vector2(0, -4), Color(0.85, 0.72, 0.35).darkened(0.2), 2.0)
			ci.draw_arc(pos, 4.0, 0.0, TAU, 16, Color(0.85, 0.72, 0.35), 2.0)
		"switch":
			ci.draw_line(pos + Vector2(0, -10), pos, Color(0.5, 0.52, 0.6), 2.0)
			ci.draw_arc(pos, 5.0, 0.0, TAU, 16, Color(0.85, 0.72, 0.35), 2.0)
			ci.draw_rect(Rect2(pos + Vector2(-7, -2), Vector2(14, 4)), Color(0.85, 0.72, 0.35), true)
			_channel_tag(ci, pos + Vector2(0, 12), props)
		"platform":
			var rect := Rect2(pos + Vector2(-16, -3), Vector2(32, 6))
			ci.draw_rect(rect, Color(0.68, 0.62, 0.42) * modulate, true)
			var travel := Vector2(int(props.get("travel_x", 0)), int(props.get("travel_y", 0))) * Grid.T
			if travel != Vector2.ZERO:
				ci.draw_rect(Rect2(rect.position + travel, rect.size), Color(0.68, 0.62, 0.42, 0.6), false, 1.0)
				ci.draw_dashed_line(pos, pos + travel, Color(1.0, 0.9, 0.5, 0.8), 1.0, 3.0)
			_channel_tag(ci, pos + Vector2(0, 10), props)
		"gate":
			var h := int(props.get("height", 2)) * float(Grid.T)
			ci.draw_rect(Rect2(pos + Vector2(-6, -h), Vector2(12, h)), Color(0.46, 0.5, 0.62), true)
			ci.draw_rect(Rect2(pos + Vector2(-6, -h), Vector2(12, h)), Color(0.75, 0.8, 0.9), false, 1.0)
			draw_arrow(ci, pos + Vector2(0, -h * 0.5), Vector2.UP, 4.0, Color(1, 1, 1, 0.7))
			_channel_tag(ci, pos + Vector2(0, 8), props)
		"shutter":
			var h := int(props.get("height", 3)) * float(Grid.T)
			var rect := Rect2(pos + Vector2(-Grid.HALF, -h), Vector2(Grid.T, h))
			ci.draw_rect(rect, Color(0.62, 0.66, 0.78), true)
			for y in range(int(rect.position.y) + 3, int(rect.end.y), 4):
				ci.draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), Color(0.35, 0.38, 0.48), 1.0)
		"spring":
			# As src/hazards/spring.gd draws it.
			ci.draw_rect(Rect2(pos + Vector2(-7, -3), Vector2(14, 3)), Color(0.22, 0.22, 0.3), true)
			var prev := pos + Vector2(-5, -3)
			for i in range(1, 7):
				var next := pos + Vector2(5.0 if i % 2 == 1 else -5.0, -3.0 - 9.0 * i / 6.0)
				ci.draw_line(prev, next, Color(0.82, 0.84, 0.9), 2.0)
				prev = next
			ci.draw_rect(Rect2(pos + Vector2(-7, -15), Vector2(14, 3)), Color(0.92, 0.3, 0.26), true)
			ci.draw_rect(Rect2(pos + Vector2(-7, -15), Vector2(14, 1)), Color(1.0, 0.62, 0.5), true)
		"ferris":
			var radius := float(props.get("radius", 40))
			var cars := int(props.get("cars", 4))
			ci.draw_arc(pos, radius, 0.0, TAU, 48, Color(0.6, 0.62, 0.72, 0.7), 1.0)
			ci.draw_circle(pos, 3.0, Color(0.6, 0.62, 0.72))
			for i in cars:
				var at := pos + Vector2.from_angle(i * TAU / maxf(cars, 1)) * radius
				ci.draw_line(pos, at, Color(0.5, 0.52, 0.6, 0.6), 1.0)
				ci.draw_rect(Rect2(at + Vector2(-11, -2), Vector2(22, 4)), Color(0.68, 0.62, 0.42), true)
			_channel_tag(ci, pos + Vector2(0, radius + 10), props)
		"fire_bar":
			ci.draw_rect(Rect2(pos + Vector2(-6, -6), Vector2(12, 12)), Color(0.18, 0.16, 0.2), true)
			ci.draw_rect(Rect2(pos + Vector2(-5, -5), Vector2(10, 10)), Color(0.45, 0.4, 0.42), true)
			var length := int(props.get("length", 5))
			for i in length:
				var c := pos + Vector2(i * 8.0, 0)
				ci.draw_circle(c, 3.5, Color(0.95, 0.35, 0.08))
				ci.draw_circle(c, 2.0, Color(1.0, 0.7, 0.2))
			if not props.is_empty():
				ci.draw_arc(pos, (length - 1) * 8.0 + 3.5, 0.0, TAU, 32, Color(1.0, 0.5, 0.2, 0.25), 1.0)
		"icicle":
			ci.draw_colored_polygon(PackedVector2Array([pos + Vector2(-5, 0), pos + Vector2(5, 0), pos + Vector2(0, 14)]),
				Color(0.62, 0.86, 1.0))
			ci.draw_colored_polygon(PackedVector2Array([pos, pos + Vector2(5, 0), pos + Vector2(0, 14)]), Color(0.36, 0.62, 0.92))
		"rubble":
			ci.draw_rect(Rect2(pos + Vector2(-7, 0), Vector2(14, 8)), Color(0.55, 0.5, 0.47), true)
			ci.draw_rect(Rect2(pos + Vector2(-5, 8), Vector2(10, 6)), Color(0.55, 0.5, 0.47), true)
			ci.draw_rect(Rect2(pos + Vector2(-7, 0), Vector2(14, 2)), Color(0.75, 0.7, 0.64), true)
		"sign":
			var text := String(props.get("text", "SIGN"))
			ci.draw_string(ThemeDB.fallback_font, pos + Vector2(0, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 0.55))
		_:
			ci.draw_rect(Rect2(pos + Vector2(-4, -8), Vector2(8, 8)), Color.MAGENTA, true)


## The box an object covers, around its anchor position: for picking it with
## the mouse and outlining it when selected.
static func object_rect(type: String, props := {}) -> Rect2:
	var e := EditorCatalog.entry(type)
	if e.get("group", "") in ["enemy", "boss"]:
		var info := sprite_of(e.get("scene", ""))
		if not info.is_empty():
			return info["rect"]
		return Rect2(-6, -12, 12, 12)
	match type:
		"health_small", "energy_small":
			return Rect2(-4, -7, 8, 7)
		"health_large", "energy_large", "extra_life":
			return Rect2(-6, -11, 12, 11)
		"tank", "upgrade_cache", "letter_cache":
			return Rect2(-7, -15, 14, 15)
		"bomb", "ricochet":
			return Rect2(-5, -17, 10, 17)
		"start":
			var hero := sprite_of("res://src/player.tscn")
			return hero["rect"] if not hero.is_empty() else Rect2(-4, -24, 8, 24)
		"goal":
			return Rect2(-11, -36, 22, 36)
		"checkpoint":
			return Rect2(-2, -24, 13, 24)
		"civilian":
			return Rect2(-4, -16, 8, 16)
		"hook":
			return Rect2(-5, -10, 10, 15)
		"switch":
			return Rect2(-7, -10, 14, 16)
		"platform":
			return Rect2(-16, -3, 32, 6)
		"gate":
			var h := int(props.get("height", 2)) * float(Grid.T)
			return Rect2(-6, -h, 12, h)
		"shutter":
			var h := int(props.get("height", 3)) * float(Grid.T)
			return Rect2(-Grid.HALF, -h, Grid.T, h)
		"spring":
			return Rect2(-7, -15, 14, 15)
		"ferris":
			return Rect2(-6, -6, 12, 12)
		"fire_bar":
			return Rect2(-6, -6, 12, 12)
		"icicle", "rubble":
			return Rect2(-7, 0, 14, 14)
		"sign":
			var text := String(props.get("text", "SIGN"))
			return Rect2(0, 0, maxf(ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x, 8.0), 10)
	return Rect2(-4, -8, 8, 8)


## The palette's picture of an entry, fitted into `rect`.
static func draw_entry_icon(ci: CanvasItem, e: Dictionary, rect: Rect2, theme_row: int, dim := false) -> void:
	var modulate := Color(1, 1, 1, 0.3) if dim else Color.WHITE
	match e.get("kind", ""):
		"tile", "bg":
			var col: int = e["col"]
			var tiles: Array[Vector2i] = [Vector2i(col, theme_row)]
			if e.get("auto", "") == "ground":
				tiles = [Vector2i(EditorCatalog.SOLID_TOP, theme_row), Vector2i(EditorCatalog.SOLID, theme_row)]
			elif e.get("auto", "") == "ladder":
				tiles = [Vector2i(EditorCatalog.LADDER_TOP, theme_row), Vector2i(EditorCatalog.LADDER, theme_row)]
			var cell := floorf(minf(rect.size.x, rect.size.y) / 2.0)
			var origin := rect.position + (rect.size - Vector2(cell, cell) * 2.0) * 0.5
			for y in 2:
				for x in 2:
					var t: Vector2i = tiles[0] if y == 0 or tiles.size() == 1 else tiles[1]
					draw_tile(ci, t, Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell)), modulate)
		"bg_fill":
			var cell := floorf(minf(rect.size.x, rect.size.y) / 3.0)
			var origin := rect.position + (rect.size - Vector2(cell, cell) * 3.0) * 0.5
			for y in 3:
				for x in 3:
					draw_tile(ci, Vector2i(EditorCatalog.BG, theme_row), Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell)), modulate)
			ci.draw_rect(Rect2(origin, Vector2(cell, cell) * 3.0), Color(1, 1, 1, 0.8), false, 2.0)
		"hazard", "water", "current":
			# Two cells by two, scaled to fit.
			var s := maxf(floorf(minf(rect.size.x, rect.size.y) / (2.0 * Grid.T) * 2.0) / 2.0, 0.5)
			ci.draw_set_transform(rect.get_center() - Vector2(Grid.T, Grid.T) * s, 0.0, Vector2(s, s))
			for y in 2:
				for x in 2:
					var at := Vector2(x, y) * Grid.T
					match e["kind"]:
						"hazard":
							if y == 1:
								draw_hazard_cell(ci, e["look"], at)
						"water":
							draw_water_cell(ci, at, y == 0)
						"current":
							draw_current_cell(ci, at, e["dir"])
			ci.draw_set_transform(Vector2.ZERO)
		"object":
			var type: String = e["id"]
			var props := {}
			if type == "letter_cache":
				props = {"letter": "G"}
			var box := object_rect(type, props)
			if type == "fire_bar":
				box = Rect2(-6, -6, 46, 12)
			elif type == "ferris":
				box = Rect2(-52, -44, 104, 88)
			elif type == "sign":
				box = Rect2(0, 0, 26, 10)
				props = {"text": "SIGN"}
			var fit := minf(rect.size.x / maxf(box.size.x, 1.0), rect.size.y / maxf(box.size.y, 1.0))
			var s := clampf(floorf(fit * 4.0) / 4.0, 0.25, 3.0)
			if fit >= 1.0:
				s = floorf(minf(fit, 3.0))
			var pos := rect.get_center() - (box.position + box.size * 0.5) * s
			ci.draw_set_transform(pos, 0.0, Vector2(s, s))
			draw_object(ci, type, Vector2.ZERO, props, modulate)
			ci.draw_set_transform(Vector2.ZERO)


static func _capsule(ci: CanvasItem, pos: Vector2, size: Vector2, body: Color, cap: Color) -> void:
	var rect := Rect2(pos + Vector2(-size.x * 0.5, -size.y), size)
	ci.draw_rect(rect.grow(1.0), OUTLINE, true)
	ci.draw_rect(rect, body, true)
	ci.draw_rect(Rect2(rect.position, Vector2(size.x, size.y * 0.4)), cap, true)


## A little label centred over a point, readable over anything.
static func _tag(ci: CanvasItem, centre: Vector2, text: String, colour: Color) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x
	ci.draw_rect(Rect2(centre + Vector2(-w * 0.5 - 1, -6), Vector2(w + 2, 7)), Color(0, 0, 0, 0.6), true)
	ci.draw_string(font, centre + Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, colour)


static func _channel_tag(ci: CanvasItem, centre: Vector2, props: Dictionary) -> void:
	var channel := String(props.get("channel", ""))
	if channel != "":
		_tag(ci, centre, channel, Color(1.0, 0.9, 0.5))


## The item an enemy carries, Mario Maker style: in a bubble over its head.
static func draw_carried(ci: CanvasItem, item: String, over: Vector2) -> void:
	var centre := over + Vector2(0, -9)
	ci.draw_circle(centre, 8.0, Color(0.05, 0.06, 0.12, 0.85))
	ci.draw_arc(centre, 8.0, 0.0, TAU, 24, Color(1.0, 0.85, 0.35), 1.0)
	ci.draw_colored_polygon(PackedVector2Array([centre + Vector2(-2, 7.5), centre + Vector2(2, 7.5), centre + Vector2(0, 10)]),
		Color(1.0, 0.85, 0.35))
	var box := object_rect(item)
	var s := minf(1.0, 11.0 / maxf(box.size.x, box.size.y))
	ci.draw_set_transform(centre - (box.position + box.size * 0.5) * s, 0.0, Vector2(s, s))
	draw_object(ci, item, Vector2.ZERO)
	ci.draw_set_transform(Vector2.ZERO)


static func path_badge(paths: String) -> String:
	return paths
