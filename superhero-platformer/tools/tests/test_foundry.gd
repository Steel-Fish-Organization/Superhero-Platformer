extends RouteTest
## FOUNDRY DISTRICT, the first stage, played through piece by piece with real
## input: every jump, the slide tunnel, the hooks, the ledge, the ladder, the
## cracked wall and the boss door. If the level is ever changed in the editor
## (levels/editor/foundry.json) and something stops being reachable, this says
## which. Coordinates are 16 px tiles.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_foundry.gd

const F := 27      # the lower rooms' floor row (y 432)
const FC := 12     # the upper rooms' floor row (y 192)
const T := Grid.T


func level_path() -> String:
	return "res://levels/foundry.tscn"


func build_segments() -> void:
	segments.append(["the level is laid out right", _layout])
	segments.append(["a walking jump clears the first pit", _first_pit])
	segments.append(["the pillar can be jumped onto", _pillar])
	segments.append(["a slide gets through the tunnel", _tunnel])
	segments.append(["the hooks carry you over the wide pit", _hook_pit])
	segments.append(["the letter is a jump up from the second hook", _letter])
	segments.append(["Pia's ledge: jump up, hang, climb on", _ledge])
	segments.append(["the ladder climbs up into the top room", _ladder])
	segments.append(["a charged shot breaks the cracked wall", _cracked_wall])
	segments.append(["and the bomb canister is behind it", _canister])
	segments.append(["the hooks carry you over the spikes", _spike_pit])
	segments.append(["the charge coil is a jump up from the spike hooks", _coil])
	segments.append(["the shutter at the end lets you into the boss room", _boss_door])


func _layout(_t: int) -> String:
	var problems := []
	var spawn: Node2D = level.get_node(^"PlayerSpawn")
	if not _in_a_room(spawn.position):
		problems.append("spawn outside every room")
	for thing in get_nodes_in_group(&"civilians") + get_nodes_in_group(&"stage_goal"):
		if not _in_a_room(thing.global_position + Vector2(0, -4)):
			problems.append("%s outside every room" % thing.name)
	if get_nodes_in_group(&"civilians").size() != 3:
		problems.append("%d civilians, wanted 3" % get_nodes_in_group(&"civilians").size())
	if node("RescueTracker").stage_id != &"foundry":
		problems.append("tracker stage is %s" % node("RescueTracker").stage_id)
	return "PASS" if problems.is_empty() else "FAIL: " + ", ".join(problems)


func _in_a_room(point: Vector2) -> bool:
	return get_nodes_in_group(&"rooms").any(func(room: Node) -> bool: return room.contains(point))


func _first_pit(t: int) -> String:
	match t:
		0: place(px(16, F))
		2: press(&"move_right")
		6: press(&"jump")
	if landed() and t > 20:
		return "PASS" if player.global_position.x > 19 * T and not player.dying else "FAIL: " + where()
	return "FAIL: " + where() if t > 200 or player.dying else ""


func _pillar(t: int) -> String:
	match t:
		0: place(px(20, F))
		2: press(&"move_right")
		4: press(&"jump")
		30: release(&"move_right")
	if landed() and t > 20:
		return "PASS" if absf(player.global_position.y - (F - 3) * T) < 1.0 else "FAIL: " + where()
	return "FAIL: " + where() if t > 200 else ""


func _tunnel(t: int) -> String:
	match t:
		0: place(px(23, F))
		2: press(&"move_right")
	# Slide, and slide again if it stopped short inside.
	if t % 30 == 4:
		press(&"slide")
	if t % 30 == 8:
		release(&"slide")
	if player.global_position.x > 28 * T and not player.sliding and not player.crouching:
		return "PASS"
	return "FAIL: " + where() if t > 300 else ""


func _hook_pit(t: int) -> String:
	return hook_chain(t, px(32, F), &"move_right", 42, F, 2)


func _letter(t: int) -> String:
	return hook_then_up(t, px(39.25, F - 4), func() -> bool: return state.letters.has("G"))


func _ledge(t: int) -> String:
	match t:
		0: place(px(62, F))
		2: press(&"jump")
	if player.hanging and not s.has("hung"):
		s["hung"] = true
		press(&"move_up")
	if landed() and t > 20 and absf(player.global_position.y - (F - 5) * T) < 1.0:
		return "PASS" if s.has("hung") else "FAIL: got up without hanging"
	return "FAIL: " + where() if t > 240 else ""


func _ladder(t: int) -> String:
	match t:
		0: place(px(75, F))
		2: press(&"move_up")
	if not player.climbing and landed() and player.global_position.y <= FC * T + 1:
		return "PASS" if camera.current.name == "RoomC" else "FAIL: up, but the camera's in " + camera.current.name
	return "FAIL: " + where() if t > 600 else ""


func _cracked_wall(t: int) -> String:
	match t:
		0: place(px(72, FC))
		2: press(&"move_left")
		3: release(&"move_left")
		6:
			var full: Weapon = player.weapons[0]
			while full.charged != null:
				full = full.charged
			player._fire_cooldown = 0.0
			player._fire(full)
		60:
			return "PASS" if _wall_gone() else "FAIL: %d cracked tiles left %s" % [_cracked_left(), _left_list()]
	return ""


func _wall_gone() -> bool:
	# A hole two tiles (32 px) tall at the bottom is enough for the hero.
	var tiles: TileMapLayer = level.get_node(^"Tiles")
	for y in range(FC - 2, FC):
		for x in [70]:
			if tiles.get_cell_source_id(Vector2i(x, y)) != -1:
				return false
	return true


func _cracked_left() -> int:
	var tiles: TileMapLayer = level.get_node(^"Tiles")
	var n := 0
	for y in range(FC - 4, FC):
		for x in [70]:
			if tiles.get_cell_source_id(Vector2i(x, y)) != -1:
				n += 1
	return n


func _canister(t: int) -> String:
	match t:
		0: place(px(71, FC))
		2: press(&"move_left")
	if player.special_weapon() != null:
		return "PASS" if player.special_weapon().id == &"bomb" else "FAIL: got %s" % player.special_weapon().id
	return "FAIL: " + where() if t > 300 else ""


func _spike_pit(t: int) -> String:
	return hook_chain(t, px(81, FC), &"move_right", 89, FC, 1)


func _coil(t: int) -> String:
	return hook_then_up(t, px(85.25, FC - 4), func() -> bool: return state.has_upgrade(&"charge_coil"))


func _boss_door(t: int) -> String:
	var door: ShutterDoor = node("BossArena/EntryDoor")
	match t:
		0: place(px(103, FC))
		2: press(&"move_right")
	if camera.current.name == "RoomD" and not camera.transitioning and door.is_shut():
		return "PASS" if player.global_position.x > 109 * T else "FAIL: shut on the wrong side, " + where()
	return "FAIL: %s, door %s" % [where(), door.state] if t > 600 else ""


func _left_list() -> String:
	var tiles: TileMapLayer = level.get_node(^"Tiles")
	var out := []
	for y in range(FC - 4, FC):
		for x in [70]:
			if tiles.get_cell_source_id(Vector2i(x, y)) != -1:
				out.append("%d,%d" % [x, y])
	return " ".join(out)
