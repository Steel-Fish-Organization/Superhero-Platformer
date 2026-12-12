class_name EditorImporter
extends RefCounted
## Turns a stage scene (levels/<id>.tscn) back into an editor level, so the
## stages the generators built can be edited in the level editor and exported
## again (docs/level-editor.md, "Importing a stage").
##
## What it reads: the Tiles and Background layers; the rooms (as drawn rooms,
## keeping their names); every object the catalog knows, with its properties,
## its node name (prop "node_name", which the compiler honours, since the
## test suites look nodes up by name) and, where it isn't on its cell's anchor,
## its offset in pixels (prop "offset"); populations (Pop_* groups) as each
## object's "Exists for"; hazard strips, water and current zones as cells;
## boss arenas as a boss and its exit (with the arena's door, if it isn't where
## the compiler would put it); machines; signs; the music and the backdrop.
##
## Properties a node has that the editor has no field for are kept as raw
## overrides (prop "raw": {property: value as text}), which the compiler sets
## again. Anything it can't represent at all is listed in the report, never
## dropped without a word.
##
##     var result := EditorImporter.import_scene("res://levels/foundry.tscn")
##     result["level"]    # EditorLevel, or null
##     result["report"]   # Array[String]: what needed care, and what was left out

const T := 8
const SCREEN_PX := Vector2(432, 240)
## Root children the compiler makes for itself.
const BUILT := ["Background", "Tiles", "Rooms", "PlayerSpawn", "Ladders", "Breakables", "RescueTracker", "Alert", "Backdrop"]
## Properties never worth keeping as raw overrides: set by the compiler, or
## by the node itself.
const SKIP_PROPS := ["position", "script", "name", "owner", "scene_file_path", "unique_name_in_owner"]

var level: EditorLevel
var report: Array[String] = []

var _root: Node
var _fresh := {}
var _gates: Array[Dictionary] = []


static func import_scene(path: String) -> Dictionary:
	var importer := EditorImporter.new()
	var lvl := importer.run(path)
	return {"level": lvl, "report": importer.report}


## The stage scenes there are to import: res://levels/*.tscn.
static func stage_scenes() -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at(LevelFiles.STAGE_DIR):
		var name := file.trim_suffix(".remap")
		if name.ends_with(".tscn") and not out.has(name):
			out.append("%s/%s" % [LevelFiles.STAGE_DIR, name])
	out.sort()
	return out


func run(path: String) -> EditorLevel:
	report.clear()
	if not ResourceLoader.exists(path):
		report.append("There's no scene at %s." % path)
		return null
	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null:
		report.append("%s isn't a scene." % path)
		return null
	_root = packed.instantiate()
	level = EditorLevel.new()
	level.id = EditorLevel.sanitize_id(path.get_file().get_basename())
	var sid: Variant = _root.get(&"stage_id")
	if sid != null and String(sid) != "" and String(sid) != level.id:
		report.append("The scene's stage_id is '%s', but it's saved as %s; the id is the file name." % [sid, path.get_file()])
	level.name = level.id.capitalize()
	var music: Variant = _root.get(&"music")
	if music is Resource:
		level.music = (music as Resource).resource_path
	if _root.get_script() == null or (_root.get_script() as Script).resource_path != LevelCompiler.LEVEL_SCRIPT:
		report.append("The root isn't a Level (level.gd); it's rebuilt as one.")
	_tiles()
	_rooms()
	_backdrop()
	for child in _root.get_children():
		_node(child, "")
	_finish_gates()
	_check_doors()
	_size()
	_route_settings()
	_root.free()
	for key in _fresh:
		(_fresh[key] as Node).free()
	_fresh.clear()
	return level


# ---------------------------------------------------------------------------
# tiles, rooms, backdrop, size
# ---------------------------------------------------------------------------
func _tiles() -> void:
	var rows := {}
	for layer_name in ["Tiles", "Background"]:
		var layer := _root.get_node_or_null(NodePath(layer_name)) as TileMapLayer
		if layer == null:
			report.append("No %s layer." % layer_name)
			continue
		var cells: Dictionary = level.tiles if layer_name == "Tiles" else level.background
		for cell in layer.get_used_cells():
			if layer.get_cell_source_id(cell) != 0:
				report.append("A %s tile at %s isn't from the shared tileset; left out." % [layer_name, cell])
				continue
			var t := layer.get_cell_atlas_coords(cell)
			cells[cell] = t
			rows[t.y] = rows.get(t.y, 0) + 1
	var best := 0
	for r in rows:
		if rows[r] > rows.get(best, 0):
			best = r
	level.theme = EditorCatalog.THEMES[clampi(best, 0, EditorCatalog.THEMES.size() - 1)]


func _rooms() -> void:
	var rooms := _root.get_node_or_null(^"Rooms")
	if rooms == null:
		report.append("No Rooms: the level gets automatic rooms.")
		return
	# The stage's rooms are all it has: no automatic ones round them.
	level.settings["auto_rooms"] = false
	for room in rooms.get_children():
		var pos: Vector2 = (room as Node2D).position
		var cell := Vector2i((pos / SCREEN_PX).round())
		var screens: Vector2i = room.get(&"screens") if room.get(&"screens") != null else Vector2i.ONE
		if not (pos / SCREEN_PX).is_equal_approx(Vector2(cell)):
			report.append("%s isn't on the screen grid; snapped to screen %s." % [room.name, cell])
		var r := Rect2i(cell, screens)
		if not EditorLevel.is_line(r):
			report.append("%s is %d x %d screens, which scrolls both ways; kept one screen tall." % [room.name, screens.x, screens.y])
			r.size.y = 1
		if level.rooms.any(func(o: Dictionary) -> bool: return EditorLevel.room_rect(o).intersects(r)):
			report.append("%s overlaps another room; left out." % room.name)
			continue
		level.rooms.append({"cell": r.position, "screens": r.size, "name": String(room.name)})


func _backdrop() -> void:
	var backdrop := _root.get_node_or_null(^"Backdrop")
	if backdrop == null:
		level.settings["backdrop"] = false
		return
	var theme: Variant = backdrop.get(&"theme")
	if theme != null and int(theme) != level.theme_row():
		report.append("The backdrop's scenery (%d) isn't the tiles' theme; the theme's is used." % int(theme))


func _size() -> void:
	var most := Vector2i.ZERO
	for layer in [level.tiles, level.background, level.hazards, level.water, level.currents]:
		for cell in layer:
			most = Vector2i(maxi(most.x, cell.x), maxi(most.y, cell.y))
	for obj in level.objects:
		most = Vector2i(maxi(most.x, obj["cell"].x), maxi(most.y, obj["cell"].y))
	var screens := Vector2i(floori(most.x / float(EditorLevel.SCREEN.x)) + 1, floori(most.y / float(EditorLevel.SCREEN.y)) + 1)
	for room in level.rooms:
		var r := EditorLevel.room_rect(room)
		screens = Vector2i(maxi(screens.x, r.end.x), maxi(screens.y, r.end.y))
	level.size = Vector2i(clampi(screens.x, 1, EditorLevel.MAX_SCREENS.x), clampi(screens.y, 1, EditorLevel.MAX_SCREENS.y))
	if screens != level.size:
		report.append("The stage is bigger than %d x %d screens; what's past that is lost." % [EditorLevel.MAX_SCREENS.x, EditorLevel.MAX_SCREENS.y])


## The stage's place on the routes, from the graphs, so exporting it again
## keeps it where it is.
func _route_settings() -> void:
	for key in ["prototype", "full"]:
		var graph := EditorRoute.load_graph(key)
		if graph and graph.has_stage(StringName(level.id)):
			level.name = graph.display_name(StringName(level.id)).capitalize()
			var probe := EditorLevel.new()
			probe.id = level.id
			probe.stage = {"graph": key}
			var s := EditorRoute.settings_for(probe)
			s["outro"] = String(level.stage.get("outro", ""))
			s["placed"] = "%s:%s" % [key, level.id]
			level.stage = s
			return


# ---------------------------------------------------------------------------
# nodes
# ---------------------------------------------------------------------------
func _node(node: Node, paths: String) -> void:
	if node.get_parent() == _root and String(node.name) in BUILT:
		if node.name == &"PlayerSpawn":
			_add("start", (node as Node2D).position, {}, node, ["position"])
		return
	var script_path := (node.get_script() as Script).resource_path if node.get_script() else ""
	if script_path == "res://src/level/population.gd":
		_population(node, paths)
		return
	if script_path == "res://src/bosses/boss_arena.gd":
		_arena(node, paths)
		return
	if node is Label:
		_sign(node as Label, paths)
		return
	var scene := node.scene_file_path
	if scene == "":
		report.append("%s (%s) isn't something the editor knows; left out." % [_path(node), node.get_class()])
		return
	_instance(node, scene, paths)


func _path(node: Node) -> String:
	return String(_root.get_path_to(node))


func _population(group: Node, outer: String) -> void:
	var on: Array = group.get(&"on_paths")
	var paths := ""
	for code in ["H", "N", "D"]:
		if on.has(code):
			paths += code
	if outer != "":
		report.append("%s is inside another population; it uses its own paths." % group.name)
	if not [ "H", "N", "D", "HN", "ND", "HD"].has(paths):
		report.append("%s is for %s, which the editor can't say; it's kept for every path." % [group.name, str(on)])
		paths = ""
	elif bool(group.get(&"on_first_visit")) != paths.contains("N"):
		report.append("%s shows on a first visit %s; the editor shows a group on a first visit only when it includes neutral." % [
			group.name, "too" if group.get(&"on_first_visit") else "not"])
	var names := {"H": "Hero", "N": "Neutral", "D": "Dark"}
	var want := "Pop_"
	for ch in paths:
		want += names[ch]
	if paths != "" and String(group.name) != want:
		report.append("%s comes out as %s." % [group.name, want])
	for child in group.get_children():
		_node(child, paths)


func _arena(arena: Node2D, paths: String) -> void:
	var origin := arena.position
	var screen := Vector2i((origin / SCREEN_PX).round())
	var boss: Node2D = null
	var exit_goal: Node2D = null
	var door: Node2D = null
	for child in arena.get_children():
		var scene := child.scene_file_path
		if scene.begins_with("res://src/bosses/") and EditorCatalog.is_boss(scene.get_file().get_basename()):
			boss = child
		elif scene == "res://src/level/stage_goal.tscn" and exit_goal == null:
			exit_goal = child
		elif scene == "res://src/level/shutter_door.tscn" and door == null:
			door = child
		else:
			report.append("%s in the boss arena isn't something a boss room has; left out." % _path(child))
	if boss == null:
		report.append("%s has no boss the editor knows; left out." % _path(arena))
		return
	if paths != "":
		report.append("The boss arena is in a population; bosses are always there.")
	_raw_check(arena, ["size", "inset", "music", "victory_sound", "intro_delay", "clear_delay"], "res://src/bosses/boss_arena.tscn")
	var props := {}
	if String(arena.name) != "BossArena":
		props["arena_name"] = String(arena.name)
	var obj := _add(boss.scene_file_path.get_file().get_basename(), origin + boss.position, props, boss, [], "")
	obj["props"].erase("node_name")
	if exit_goal:
		var goal := _add("goal", origin + exit_goal.position, {}, exit_goal, ["outro"], "")
		goal["props"].erase("node_name")
		_outro(exit_goal)
	# The door: noted only where the compiler wouldn't put it by itself.
	_door_for(obj, screen, door, origin)


## Remembered on the boss to check once every tile is in.
func _door_for(boss_obj: Dictionary, screen: Vector2i, door: Node2D, origin: Vector2) -> void:
	if door == null:
		boss_obj["props"]["door"] = []
		return
	var pos := origin + door.position
	var size: Vector2 = door.get(&"size")
	var spec := [roundi(pos.x / T), roundi(pos.y / T), roundi(pos.y / T) + roundi(size.y / T) - 1]
	boss_obj["_door_check"] = {"screen": screen, "spec": spec}
	if not is_equal_approx(size.x, 2 * T):
		report.append("The boss room's door isn't two tiles wide; it comes out two tiles wide.")
	_raw_props_of(door, "res://src/level/shutter_door.tscn", ["size"], boss_obj["props"], "door_raw")


func _outro(goal: Node) -> void:
	var outro := String(goal.get(&"outro"))
	if outro == "":
		return
	var had := String(level.stage.get("outro", ""))
	if had != "" and had != outro:
		report.append("Goals play different outros (%s, %s); the stage has one, %s." % [had, outro, had])
		return
	level.stage["outro"] = outro


func _sign(label: Label, paths: String) -> void:
	var props := {"text": label.text}
	if not is_equal_approx(label.modulate.a, 0.32):
		props["alpha"] = snappedf(label.modulate.a, 0.01)
	if label.modulate.r != 1.0 or label.modulate.g != 1.0 or label.modulate.b != 1.0:
		report.append("%s is tinted; signs are white." % _path(label))
	_add("sign", label.position, props, label, [], paths)


func _instance(node: Node, scene: String, paths: String) -> void:
	var file := scene.get_file().get_basename()
	if scene.begins_with("res://src/enemies/") and EditorCatalog.is_enemy(file):
		var props := {}
		var carries := int(node.get(&"carries")) if node.get(&"carries") != null else -1
		if carries == EditorCatalog.SPECIAL_KIND and node.get(&"carries_special"):
			props["carries"] = (node.get(&"carries_special") as Resource).resource_path.get_file().get_basename()
		elif carries >= 0:
			props["carries"] = EditorCatalog.PICKUP_KINDS.find_key(carries)
		_add(file, node.position, props, node, ["carries", "carries_special"], paths)
		return
	match scene:
		"res://src/items/pickup.tscn":
			var kind := int(node.get(&"kind"))
			if kind == EditorCatalog.SPECIAL_KIND:
				var weapon: Resource = node.get(&"special")
				var type := weapon.resource_path.get_file().get_basename() if weapon else ""
				if not EditorCatalog.CANISTERS.has(type):
					report.append("%s is a canister of %s, which the editor doesn't have; left out." % [_path(node), type])
					return
				var props := {}
				if int(node.get(&"special_ammo")) != 28:
					props["ammo"] = int(node.get(&"special_ammo"))
				_add(type, node.position, props, node, ["kind", "special", "special_ammo"], paths)
			else:
				_add(String(EditorCatalog.PICKUP_KINDS.find_key(kind)), node.position, {}, node, ["kind"], paths)
		"res://src/items/upgrade_cache.tscn":
			var upgrade: Resource = node.get(&"upgrade")
			if upgrade:
				_add("upgrade_cache", node.position, {"upgrade": upgrade.resource_path.get_file().get_basename()}, node, ["upgrade", "letter"], paths)
			else:
				_add("letter_cache", node.position, {"letter": String(node.get(&"letter"))}, node, ["upgrade", "letter"], paths)
		"res://src/level/stage_goal.tscn":
			_add("goal", node.position, {}, node, ["outro"], paths)
			_outro(node)
		"res://src/checkpoint.tscn":
			_add("checkpoint", node.position, {}, node, [], paths)
		"res://src/hook.tscn":
			_add("hook", node.position, {}, node, [], paths)
		"res://src/rescue/civilian.tscn":
			_add("civilian", node.position, {"display_name": String(node.get(&"display_name")),
				"danger_time": float(node.get(&"danger_time"))}, node, ["display_name", "danger_time"], paths)
		"res://src/machines/moving_platform.tscn":
			_platform(node as Node2D, paths)
		"res://src/machines/hook_switch.tscn":
			_add("switch", node.position, {"channel": String(node.get(&"channel")), "momentary": bool(node.get(&"momentary")),
				"starts_on": bool(node.get(&"starts_on"))}, node, ["channel", "momentary", "starts_on"], paths)
		"res://src/machines/powered_door.tscn":
			_gates.append({"node": node, "paths": paths, "index": level.objects.size()})
			# A placeholder keeps its place in the order; _finish_gates() fills it.
			level.objects.append({})
		"res://src/level/shutter_door.tscn":
			var size: Vector2 = node.get(&"size")
			var h := maxi(roundi(size.y / T), 2)
			var pos: Vector2 = (node as Node2D).position
			var cell := Vector2i(floori(pos.x / T), floori(pos.y / T) + h - 1)
			var props := {"height": h, "opens_from": int(node.get(&"opens_from"))}
			if not is_equal_approx(size.x, 2 * T):
				report.append("%s isn't two tiles wide; it comes out two tiles wide." % _path(node))
			var obj := _add("shutter", Vector2(cell.x * T + T * 0.5, (cell.y + 1) * T), props, node, ["size", "opens_from"], paths)
			var off := pos - Vector2(cell.x * T, (cell.y - h + 1) * T)
			if off != Vector2.ZERO:
				obj["props"]["offset"] = [off.x, off.y]
		EditorCatalog.SPRING_SCENE:
			_add("spring", node.position, {"power": float(node.get(&"power"))}, node, ["power"], paths)
		EditorCatalog.FIRE_BAR_SCENE:
			_add("fire_bar", node.position, {"length": int(node.get(&"length")), "speed": float(node.get(&"speed"))}, node, ["length", "speed"], paths)
		EditorCatalog.FALLING_SCENE:
			var look := int(node.get(&"look"))
			_add("rubble" if look == 1 else "icicle", node.position, {"damage": int(node.get(&"damage")),
				"respawn_time": float(node.get(&"respawn_time"))}, node, ["look", "damage", "respawn_time"], paths)
		"res://src/machines/ferris_wheel.tscn":
			var always: bool = node.get(&"always_on")
			_add("ferris", node.position, {"cars": int(node.get(&"cars")), "radius": float(node.get(&"radius")),
				"seconds": float(node.get(&"seconds")), "channel": "" if always else String(node.get(&"channel"))},
				node, ["cars", "radius", "seconds", "channel", "always_on"], paths)
		EditorCatalog.HAZARD_SCENE:
			_hazard(node as Node2D, paths)
		EditorCatalog.WATER_SCENE:
			_zone(node as Node2D, paths, "")
		EditorCatalog.CURRENT_SCENE:
			var push: Vector2 = node.get(&"push")
			var dir := "right"
			for d in EditorCatalog.CURRENT_DIRS:
				if push.normalized().is_equal_approx(EditorCatalog.CURRENT_DIRS[d]):
					dir = d
			if not is_equal_approx(push.length(), float(level.settings.get("current_speed", 60.0))):
				level.settings["current_speed"] = push.length()
			_zone(node as Node2D, paths, dir)
		_:
			report.append("%s (%s) isn't in the editor's catalog; left out." % [_path(node), scene])


func _platform(node: Node2D, paths: String) -> void:
	var travel: Vector2 = node.get(&"travel")
	var always: bool = node.get(&"always_on")
	var props := {"travel_x": roundi(travel.x / T), "travel_y": roundi(travel.y / T), "seconds": float(node.get(&"seconds")),
		"phase": float(node.get(&"phase")), "channel": "" if always else String(node.get(&"channel"))}
	if not (travel / T).is_equal_approx(Vector2(props["travel_x"], props["travel_y"])):
		report.append("%s travels a part of a tile; rounded to whole tiles." % _path(node))
	var extra := _extra_children(node)
	var names := extra.map(func(c: Node) -> String: return String(c.name))
	if names == ["Wheel1", "Wheel2", "Lamp"]:
		props["look"] = "cart"
		extra.clear()
	_add("platform", node.position, props, node, ["travel", "seconds", "phase", "channel", "always_on"], paths)
	for child in extra:
		report.append("%s, added to the platform, is left out." % _path(child))


## Gates are door panels; a stack of them on one channel that slides up as one
## is a gate of that height. The compiler stacks 26 px panels to fill it, so a
## run of panels it would make the same way becomes one gate; any other panel
## is a gate of its own, kept where it was.
func _finish_gates() -> void:
	var i := 0
	while i < _gates.size():
		var first: Dictionary = _gates[i]
		var node: Node2D = first["node"]
		var opening: Vector2 = node.get(&"opening")
		var height_px := -opening.y
		var taken := 1
		var made := false
		if opening.x == 0.0 and height_px > 0.0 and fmod(height_px, T) == 0.0:
			var panels := maxi(ceili(height_px / 26.0), 1)
			var run: Array[Node2D] = []
			for j in range(i, mini(i + panels, _gates.size())):
				var other: Node2D = _gates[j]["node"]
				if _gates[j]["paths"] == first["paths"] and _same_gate(node, other) and is_equal_approx(other.position.x, node.position.x):
					run.append(other)
			if run.size() == panels:
				var bottom := node.position.y + 13.0
				var spots := LevelCompiler.gate_panels(bottom, height_px)
				var fits := true
				for k in panels:
					if not is_equal_approx(run[k].position.y, spots[k]):
						fits = false
				var names_follow := true
				for k in range(1, panels):
					if String(run[k].name) != LevelCompiler.next_name(String(run[k - 1].name)):
						names_follow = false
				if fits and names_follow and fmod(bottom, T) == 0.0:
					_gate_object(first, roundi(height_px / T), Vector2(node.position.x, bottom), [])
					for k in range(1, panels):
						level.objects[_gates[i + k]["index"]] = {}
					taken = panels
					made = true
		if not made:
			# A gate of its own, one panel: three tiles high, moved to where it
			# was, opening as it did.
			var bottom := node.position.y + 11.0
			var raw := []
			if opening != Vector2(0, -3 * T):
				raw.append("opening")
			_gate_object(first, 3, Vector2(node.position.x, ceilf(bottom / T) * T), raw)
		i += taken
	level.objects = level.objects.filter(func(o: Dictionary) -> bool: return not o.is_empty())


func _same_gate(a: Node, b: Node) -> bool:
	for key in [&"channel", &"opening", &"inverted", &"starts_open", &"seconds"]:
		if a.get(key) != b.get(key):
			return false
	return true


func _gate_object(entry: Dictionary, height: int, floor_point: Vector2, raw_keys: Array) -> void:
	var node: Node2D = entry["node"]
	var props := {"height": height, "channel": String(node.get(&"channel")), "inverted": bool(node.get(&"inverted")),
		"starts_open": bool(node.get(&"starts_open"))}
	var cell := Vector2i(floori(floor_point.x / T), roundi(floor_point.y / T) - 1)
	var obj := _make("gate", cell, props, node, ["channel", "opening", "inverted", "starts_open"], entry["paths"])
	# Where the compiler puts the first panel, against where it is.
	var spots := LevelCompiler.gate_panels((cell.y + 1) * T, height * T)
	var made := Vector2(cell.x * T + T * 0.5, spots[0])
	var off := node.position - made
	if not off.is_zero_approx():
		obj["props"]["offset"] = [off.x, off.y]
	for key in raw_keys:
		obj["props"].get_or_add("raw", {})[key] = var_to_str(node.get(key))
	if not raw_keys.is_empty():
		report.append("%s isn't a gate the editor would build; kept as it was (its %s and position as they were)." % [_path(node), ", ".join(raw_keys)])
	level.objects[entry["index"]] = obj


func _hazard(node: Node2D, paths: String) -> void:
	if paths != "":
		report.append("%s is in a population; hazards are always there." % _path(node))
	var size: Vector2 = node.get(&"size")
	var look_index := int(node.get(&"look"))
	var look := ""
	for name in EditorCatalog.HAZARD_LOOKS:
		if EditorCatalog.hazard_look_index(name) == look_index:
			look = name
	if look == "":
		report.append("%s has a look the editor doesn't know; left out." % _path(node))
		return
	var h := {"look": look}
	var defaults: Dictionary = EditorCatalog.HAZARD_DEFAULTS.get(look, {})
	if int(node.get(&"damage")) != int(defaults.get("damage", -1)):
		h["damage"] = int(node.get(&"damage"))
	for pair in [["on", &"on_time"], ["off", &"off_time"], ["phase", &"phase"]]:
		var v := float(node.get(pair[1]))
		if not is_equal_approx(v, float(defaults.get(pair[0], 0.0))):
			h[pair[0]] = v
	if not bool(node.get(&"hurts_civilians")):
		h["civilians"] = false
	if node.modulate != Color.WHITE:
		h["tint"] = node.modulate.to_html(node.modulate.a < 1.0)
	var origin := node.position / T
	var cells := Vector2i((size / T).round())
	if not origin.is_equal_approx(origin.floor()) or not (size / T).is_equal_approx(Vector2(cells)):
		report.append("%s isn't on whole tiles; snapped to them." % _path(node))
	var at := Vector2i(origin.round())
	if cells.y > 1:
		report.append("%s is %d tiles deep; it comes out as a strip per row." % [_path(node), cells.y])
	for y in cells.y:
		for x in cells.x:
			level.hazards[at + Vector2i(x, y)] = h.duplicate()
	_raw_check(node, ["size", "look", "damage", "on_time", "off_time", "phase", "hurts_civilians", "modulate",
		"collision_layer", "collision_mask", "monitorable"], EditorCatalog.HAZARD_SCENE)


func _zone(node: Node2D, paths: String, dir: String) -> void:
	if paths != "":
		report.append("%s is in a population; water and currents are always there." % _path(node))
	var size: Vector2 = node.get(&"size")
	var at := Vector2i((node.position / T).round())
	var cells := Vector2i((size / T).round())
	for y in cells.y:
		for x in cells.x:
			if dir == "":
				level.water[at + Vector2i(x, y)] = true
			else:
				level.currents[at + Vector2i(x, y)] = dir


# ---------------------------------------------------------------------------
# objects
# ---------------------------------------------------------------------------
## Adds an object of `type` for a node at a level point: the cell it anchors
## to, the offset from that anchor if it isn't on it, its node name, its paths
## and any raw properties. `used` are the node's properties the type's own
## props stand for.
func _add(type: String, pos: Vector2, props: Dictionary, node: Node, used: Array, paths := "") -> Dictionary:
	var anchor: String = EditorCatalog.entry(type).get("anchor", "floor")
	var base := EditorCatalog.anchor_position(anchor, Vector2i.ZERO)
	var cell := Vector2i(((pos - base) / T + Vector2(0.001, 0.001)).floor())
	var obj := _make(type, cell, props, node, used, paths)
	var off := pos - EditorCatalog.anchor_position(anchor, cell)
	if not off.is_zero_approx():
		obj["props"]["offset"] = [off.x, off.y]
	level.objects.append(obj)
	return obj


func _make(type: String, cell: Vector2i, props: Dictionary, node: Node, used: Array, paths: String) -> Dictionary:
	var p := props.duplicate(true)
	if paths != "":
		p["paths"] = paths
	if node and type != "start":
		p["node_name"] = String(node.name)
	# Only what differs from the catalog's defaults is kept.
	for field in EditorCatalog.props_for(type):
		var key: String = field["key"]
		if p.has(key) and typeof(p[key]) in [TYPE_INT, TYPE_FLOAT] and typeof(field["default"]) in [TYPE_INT, TYPE_FLOAT] \
				and is_equal_approx(float(p[key]), float(field["default"])):
			p.erase(key)
		elif p.has(key) and typeof(p[key]) == typeof(field["default"]) and p[key] == field["default"]:
			p.erase(key)
	if node and node.scene_file_path != "":
		_raw_props_of(node, node.scene_file_path, used, p, "raw")
	if node:
		for child in _extra_children(node):
			if type != "platform":
				report.append("%s, added to %s, is left out." % [_path(child), node.name])
	return {"type": type, "cell": cell, "props": p, "uid": level.new_uid()}


## Properties a node has that a fresh one of its scene doesn't, other than
## `used` ones, kept in props[key] as {property: value as text}.
func _raw_props_of(node: Node, scene: String, used: Array, props: Dictionary, key: String) -> void:
	var fresh := _fresh_instance(scene)
	if fresh == null:
		return
	for info in node.get_property_list():
		if not (int(info["usage"]) & PROPERTY_USAGE_STORAGE):
			continue
		var prop: String = info["name"]
		if prop in SKIP_PROPS or prop in used:
			continue
		var mine: Variant = node.get(prop)
		var theirs: Variant = fresh.get(prop)
		if _same(mine, theirs):
			continue
		if mine is Object and not (mine is Resource and (mine as Resource).resource_path != ""):
			report.append("%s has its own %s, which can't be kept; left as the scene's." % [_path(node), prop])
			continue
		props.get_or_add(key, {})[prop] = var_to_str(mine)
		report.append("%s keeps its %s (%s) as a raw property." % [_path(node), prop, var_to_str(mine).left(40)])


func _raw_check(node: Node, used: Array, scene: String) -> void:
	var scratch := {}
	_raw_props_of(node, scene, used, scratch, "raw")
	if scratch.has("raw"):
		report.append("(%s: those can't be kept on cells or arenas, so they're lost.)" % _path(node))


static func _same(a: Variant, b: Variant) -> bool:
	if a is Object and b is Object:
		if a == b:
			return true
		if a is Resource and b is Resource:
			return (a as Resource).resource_path != "" and (a as Resource).resource_path == (b as Resource).resource_path
		return false
	if typeof(a) == TYPE_FLOAT or typeof(b) == TYPE_FLOAT:
		return typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT] and is_equal_approx(float(a), float(b))
	return typeof(a) == typeof(b) and a == b


func _fresh_instance(scene: String) -> Node:
	if _fresh.has(scene):
		return _fresh[scene]
	var packed := load(scene) as PackedScene
	var node := packed.instantiate() if packed else null
	_fresh[scene] = node
	return node


## Children added to an instanced scene in the stage, not part of the scene.
func _extra_children(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child in node.get_children():
		if child.owner == _root:
			out.append(child)
	return out


## Once the tiles are in: a boss room's door is noted only if it isn't where
## the compiler would find it.
func _check_doors() -> void:
	for obj in level.objects:
		if not obj.has("_door_check"):
			continue
		var check: Dictionary = obj["_door_check"]
		obj.erase("_door_check")
		var found := LevelCompiler.doorway(level, check["screen"])
		var spec: Array = check["spec"]
		if found.is_empty() or found["x"] != spec[0] or found["top"] != spec[1] or found["bottom"] != spec[2]:
			obj["props"]["door"] = spec


# ---------------------------------------------------------------------------
# comparing stages
# ---------------------------------------------------------------------------
## The properties a stage's signature notes, where a node has them.
const SIGNATURE_PROPS: Array[StringName] = [
	&"size", &"screens", &"travel", &"seconds", &"phase", &"always_on", &"channel", &"opening", &"inverted",
	&"starts_open", &"momentary", &"starts_on", &"display_name", &"danger_time", &"letter", &"upgrade", &"kind",
	&"special", &"special_ammo", &"look", &"damage", &"on_time", &"off_time", &"hurts_civilians", &"text",
	&"outro", &"on_paths", &"on_first_visit", &"stage_id", &"music", &"carries", &"power", &"length", &"speed",
	&"opens_from", &"push", &"cars", &"radius", &"respawn_time", &"theme",
]


## What a stage is made of, to compare two: its tiles, and every node the
## stage itself owns (not the insides of the scenes it places) with its scene,
## position and the properties that matter. Node order doesn't count.
static func signature(root: Node) -> Dictionary:
	var out := {"tiles": {}, "background": {}, "nodes": {}}
	for layer_name in ["Tiles", "Background"]:
		var layer := root.get_node_or_null(NodePath(layer_name)) as TileMapLayer
		if layer == null:
			continue
		var cells: Dictionary = out["tiles" if layer_name == "Tiles" else "background"]
		for cell in layer.get_used_cells():
			cells[cell] = layer.get_cell_atlas_coords(cell)
	_sign_nodes(root, root, out["nodes"])
	return out


static func _sign_nodes(root: Node, node: Node, out: Dictionary) -> void:
	for child in node.get_children():
		if child.owner != root:
			continue
		var parts: Array[String] = [child.get_class(), child.scene_file_path]
		if child.get_script():
			parts.append((child.get_script() as Script).resource_path.get_file())
		if child is Node2D:
			parts.append("at %s" % ((child as Node2D).position * 100.0).round())
		elif child is Control:
			parts.append("at %s" % ((child as Control).position * 100.0).round())
		if child is CanvasItem:
			parts.append("modulate %s" % (child as CanvasItem).modulate.to_html())
		for prop in SIGNATURE_PROPS:
			if not prop in child or (prop == &"size" and child is Control):
				continue
			var v: Variant = child.get(prop)
			if v is Resource:
				v = (v as Resource).resource_path
			elif v is float:
				v = snappedf(v, 0.001)
			elif v is Vector2:
				v = ((v as Vector2) * 100.0).round()
			parts.append("%s=%s" % [prop, v])
		out[String(root.get_path_to(child))] = " ".join(parts)
		if not (child is TileMapLayer):
			_sign_nodes(root, child, out)


## How two signatures differ, as lines to read; [] when they're the same.
static func differences(a: Dictionary, b: Dictionary, limit := 30) -> Array[String]:
	var out: Array[String] = []
	for layer in ["tiles", "background"]:
		var la: Dictionary = a[layer]
		var lb: Dictionary = b[layer]
		var count := 0
		for cell in la:
			if lb.get(cell, Vector2i(-1, -1)) != la[cell]:
				count += 1
		for cell in lb:
			if not la.has(cell):
				count += 1
		if count > 0:
			out.append("%d %s cells differ" % [count, layer])
	var na: Dictionary = a["nodes"]
	var nb: Dictionary = b["nodes"]
	for path in na:
		if not nb.has(path):
			out.append("only in the first: %s  (%s)" % [path, na[path]])
		elif nb[path] != na[path]:
			out.append("%s:\n    %s\n    %s" % [path, na[path], nb[path]])
	for path in nb:
		if not na.has(path):
			out.append("only in the second: %s  (%s)" % [path, nb[path]])
	if out.size() > limit:
		out.resize(limit)
		out.append("...")
	return out
