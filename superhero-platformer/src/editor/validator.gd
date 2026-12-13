class_name EditorValidator
extends RefCounted
## Checks a level before it's played or exported. Nothing here stops you
## working; the editor lists what it finds, and only refuses a playtest from
## the start when there's no start, or it's outside every room (the camera
## would have nowhere to be).
##
## Each problem is {"text": String, "level": "error" / "warning", "cell": Vector2i or null}.


static func check(level: EditorLevel) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if level.converted_from_8px:
		out.append(_p("warning", "Converted from the old 8 px grid: check jumps, ladders, doors and anything that stood on a ledge, then save.", null))
	var rooms := level.compute_rooms()
	var starts := level.objects_of("start")
	if starts.is_empty():
		out.append(_p("error", "No start. Put one down (Gizmos), or use Play from here.", null))
	else:
		var start: Dictionary = starts[0]
		var pos := EditorCatalog.object_position(start)
		if EditorLevel.room_at(rooms, pos - Vector2(0, 4)).is_empty():
			out.append(_p("error", "The start isn't inside a room.", start["cell"]))
		var below: Vector2i = start["cell"] + Vector2i.DOWN
		var stands := false
		for y in range(below.y, level.size_in_tiles().y):
			if level.is_solid(Vector2i(below.x, y), true):
				stands = true
				break
		if not stands:
			out.append(_p("warning", "There's no floor under the start: the hero falls straight out.", start["cell"]))
		elif level.is_solid(start["cell"]):
			out.append(_p("warning", "The start is inside a wall.", start["cell"]))
	var goals := level.objects_of("goal")
	var bosses := level.objects.filter(func(o: Dictionary) -> bool: return EditorCatalog.is_boss(o["type"]))
	if goals.is_empty() and bosses.is_empty():
		out.append(_p("warning", "No goal and no boss room: the level can't be finished.", null))
	for boss in bosses:
		var s := EditorLevel.screen_of(boss["cell"])
		if LevelCompiler.doorway(level, s).is_empty():
			out.append(_p("warning", "The %s room has no doorway in its left edge, so no shutter." % EditorCatalog.entry(boss["type"])["name"], boss["cell"]))
		var has_goal := goals.any(func(g: Dictionary) -> bool: return EditorLevel.screen_of(g["cell"]) == s)
		if not has_goal:
			out.append(_p("warning", "The %s room has no goal; its exit will appear in the middle of the room." % EditorCatalog.entry(boss["type"])["name"], boss["cell"]))
		if not starts.is_empty() and EditorLevel.screen_of(starts[0]["cell"]) == s:
			out.append(_p("warning", "The start is in a boss room.", boss["cell"]))
	# Things the camera will never show.
	var outside := 0
	var first_outside: Variant = null
	for obj in level.objects:
		var pos := EditorCatalog.object_position(obj) - Vector2(0, 2)
		if EditorLevel.room_at(rooms, pos).is_empty():
			outside += 1
			if first_outside == null:
				first_outside = obj["cell"]
	if outside > 0:
		out.append(_p("warning", "%d thing(s) are outside every room." % outside, first_outside))
	# Wiring.
	var switch_channels := {}
	var machine_channels := {}
	for obj in level.objects:
		var channel: Variant = EditorCatalog.prop(obj, "channel")
		if channel == null or String(channel) == "":
			continue
		if obj["type"] == "switch":
			switch_channels[String(channel)] = obj["cell"]
		else:
			machine_channels[String(channel)] = obj["cell"]
	for channel in switch_channels:
		if not machine_channels.has(channel):
			out.append(_p("warning", "Switch channel '%s' drives nothing." % channel, switch_channels[channel]))
	for channel in machine_channels:
		if not switch_channels.has(channel):
			out.append(_p("warning", "Nothing switches channel '%s'." % channel, machine_channels[channel]))
	# Missing pieces.
	var reported := {}
	for obj in level.objects:
		var e := EditorCatalog.entry(obj["type"])
		if e.is_empty():
			out.append(_p("warning", "Unknown thing '%s' will be left out." % obj["type"], obj["cell"]))
			continue
		var why := EditorCatalog.unavailable_reason(e, level.theme)
		if why != "" and not reported.has(obj["type"]):
			reported[obj["type"]] = true
			out.append(_p("warning", "%s: %s" % [e["name"], why], obj["cell"]))
		if obj["type"] == "upgrade_cache" and String(EditorCatalog.prop(obj, "upgrade")) == "":
			out.append(_p("warning", "An upgrade cache with no upgrade.", obj["cell"]))
	for cell in level.hazards:
		var look: String = level.hazards[cell]["look"]
		if EditorCatalog.hazard_look_index(look) < 0 and not reported.has(look):
			reported[look] = true
			out.append(_p("warning", "Hazard '%s' isn't available yet; it'll be left out." % look, cell))
	if not level.water.is_empty() and not ResourceLoader.exists(EditorCatalog.WATER_SCENE):
		out.append(_p("warning", "Water isn't available yet; it'll be left out.", level.water.keys()[0]))
	if not level.currents.is_empty() and not ResourceLoader.exists(EditorCatalog.CURRENT_SCENE):
		out.append(_p("warning", "Currents aren't available yet; they'll be left out.", level.currents.keys()[0]))
	return out


static func _p(severity: String, text: String, cell: Variant) -> Dictionary:
	return {"level": severity, "text": text, "cell": cell}


## Whether a playtest from the start can run at all.
static func blocks_play(problems: Array[Dictionary]) -> String:
	for p in problems:
		if p["level"] == "error":
			return p["text"]
	return ""
