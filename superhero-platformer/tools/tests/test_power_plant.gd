extends RouteTest
## POWER PLANT, the last stage, played through piece by piece with real input:
## the moving platform, the drop shaft and its two ledges, the breaker, the hooks
## over the spikes and the corridor shutter. Bulwark is test_bosses' business.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_power_plant.gd

const FA := 12     # room A's floor row (y 192)
const F := 27      # the lower rooms' floor row (y 432)
const T := Grid.T

var platform: Node2D


func level_path() -> String:
	return "res://levels/power_plant.tscn"


func build_segments() -> void:
	platform = node("Platform1")
	segments.append(["the level is laid out right", _layout])
	segments.append(["the platform carries you over the pit", _ride])
	segments.append(["the cache is a jump up from the platform's far end", _ride_cache])
	segments.append(["steering left down the shaft lands you by Nell", _nell])
	segments.append(["a running jump down the shaft reaches the cache ledge", _cache_ledge])
	segments.append(["dropping straight down lands at the bottom of the shaft", _drop])
	segments.append(["the breaker room's gate is shut", _gate_shut])
	segments.append(["jumping into the breaker opens it, and you walk on", _breaker])
	segments.append(["the hooks carry you over the spikes", _spikes])
	segments.append(["the corridor shutter opens, and shuts behind you", _corridor])


func _layout(_t: int) -> String:
	var problems := []
	for thing in get_nodes_in_group(&"civilians") + get_nodes_in_group(&"stage_goal") + [level.get_node(^"PlayerSpawn")]:
		if not get_nodes_in_group(&"rooms").any(func(room: Node) -> bool: return room.contains(thing.global_position + Vector2(0, -4))):
			problems.append("%s outside every room" % thing.name)
	# Played on its own, the stage has its hero/neutral population: Gus, Nell, Kit.
	var names := get_nodes_in_group(&"civilians").map(func(c: Node) -> String: return c.display_name)
	names.sort()
	if names != ["Gus", "Kit", "Nell"]:
		problems.append("civilians %s" % str(names))
	if get_nodes_in_group(&"boss").size() != 1:
		problems.append("%d bosses" % get_nodes_in_group(&"boss").size())
	return "PASS" if problems.is_empty() else "FAIL: " + ", ".join(problems)


## Steps on at the near end, rides to the far end, steps off.
func _ride(t: int) -> String:
	if t == 0:
		place(px(17, FA))
		return ""
	# Wait for the platform to come back to the near end, then walk on.
	if not s.has("on"):
		if not s.has("walking") and platform.position.x < 18 * T + 18:
			s["walking"] = true
			press(&"move_right")
		if s.has("walking") and player.is_on_floor() and player.global_position.x > 19 * T + 10:
			s["on"] = t
			release(&"move_right")
	elif not s.has("off") and platform.position.x > 26 * T + 6:
		s["off"] = t
		press(&"move_right")
	if player.global_position.y > (FA + 4) * T or player.dying:
		return "FAIL: fell " + where()
	if s.has("off") and player.is_on_floor() and player.global_position.x > 28 * T:
		return "PASS"
	return "FAIL: " + where() if t > 900 else ""


func _ride_cache(t: int) -> String:
	if t == 0:
		place(px(17, FA))
		return ""
	if not s.has("on"):
		if not s.has("walking") and platform.position.x < 18 * T + 18:
			s["walking"] = true
			press(&"move_right")
		if s.has("walking") and player.is_on_floor() and player.global_position.x > 19 * T + 10:
			s["on"] = t
			release(&"move_right")
	elif not s.has("jumped") and platform.position.x > 26 * T + 6:
		s["jumped"] = t
		press(&"jump")
	if state.has_upgrade(&"double_jump"):
		return "PASS"
	if s.has("jumped") and t > s["jumped"] + 90:
		return "FAIL: jumped, missed it " + where()
	return "FAIL: " + where() if t > 900 or player.dying else ""


func _nell(t: int) -> String:
	match t:
		0: place(px(59, FA))
		2: press(&"move_right")
	if not s.has("turned") and not player.is_on_floor() and t > 4:
		s["turned"] = true
		release(&"move_right")
		press(&"move_left")
	if landed():
		return "PASS" if absf(player.global_position.y - 20 * T) < 1.0 else "FAIL: landed " + where()
	return "FAIL: " + where() if t > 300 else ""


func _cache_ledge(t: int) -> String:
	match t:
		0: place(px(56, FA))
		2:
			press(&"run")
			press(&"move_right")
	if not s.has("jumped") and player.global_position.x >= 60.5 * T:
		s["jumped"] = true
		press(&"jump")
	# Land on the far ledge, and run on along it to the cache.
	if state.has_upgrade(&"hook_boost"):
		return "PASS" if absf(player.global_position.y - 17 * T) < 1.0 else "FAIL: got it from " + where()
	if landed() and absf(player.global_position.y - 17 * T) > 1.0:
		return "FAIL: landed " + where()
	return "FAIL: " + where() if t > 300 else ""


func _drop(t: int) -> String:
	match t:
		0: place(px(59, FA))
		2: press(&"move_right")
	if t > 4 and not player.is_on_floor():
		release(&"move_right")
	if landed():
		return "PASS" if absf(player.global_position.y - F * T) < 1.0 and camera.current.name == "RoomB" \
			else "FAIL: landed " + where()
	return "FAIL: " + where() if t > 300 else ""


func _gate_shut(t: int) -> String:
	match t:
		0: place(px(100, F))
		2: press(&"move_right")
	if t == 120:
		return "PASS" if player.global_position.x < 107 * T and camera.current.name == "RoomC" else "FAIL: " + where()
	return ""


## A real jump into the breaker, from the floor under it.
func _breaker(t: int) -> String:
	var breaker: Node2D = node("Breaker1")
	match t:
		0: place(px(90, F))
		4: press(&"jump")
	# Thrown: drop off it, and walk through the gate.
	if breaker.on and player.hanging and not s.has("thrown"):
		s["thrown"] = t
		release(&"jump")
		press(&"move_down")
	if s.has("thrown") and not player.hanging and player.is_on_floor() and not s.has("walking"):
		s["walking"] = true
		release(&"move_down")
		press(&"move_right")
	if s.has("walking") and camera.current.name == "RoomD" and not camera.transitioning:
		return "PASS" if breaker.on else "FAIL: the breaker sprang back"
	if t > 600:
		return "FAIL: breaker on %s, %s" % [breaker.on, where()]
	return ""


func _spikes(t: int) -> String:
	return hook_chain(t, px(112, F), &"move_right", 123, F, 2)


func _corridor(t: int) -> String:
	var door: ShutterDoor = node("CorridorDoor")
	match t:
		0: place(px(133, F))
		2: press(&"move_right")
	if player.global_position.x > 137 * T and door.is_shut() and camera.current.name == "RoomE":
		return "PASS"
	return "FAIL: %s, door %s" % [where(), door.state] if t > 400 else ""
