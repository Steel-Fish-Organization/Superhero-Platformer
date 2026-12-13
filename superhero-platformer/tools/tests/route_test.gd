class_name RouteTest
extends GameTest
## A rig for proving a level can be played: each segment puts the hero
## somewhere, drives real input through the real physics, and checks where
## they ended up. Enemies are cleared first -- this is about the geometry.
##
## A segment is a method taking the frame count since it started, returning ""
## to keep going, "PASS", or a reason it failed. Suites list them in
## build_segments().

var segments: Array = []
## Scratch state for the segment that's running; cleared between segments.
var s := {}
var state: Node

var _seg := 0
var _t := 0
## Frames left parking a hero who finished a segment hanging (see step()).
var _settle := 0


func setup() -> void:
	state = root.get_node_or_null(^"GameState")
	var respawner := level.get_node_or_null(^"EnemyRespawner")
	if respawner:
		respawner.spawns.clear()
	for enemy in get_nodes_in_group(&"enemies"):
		if not enemy.is_in_group(&"boss"):
			enemy.queue_free()
	build_segments()


## Override: segments.append([name, callable]) for each.
func build_segments() -> void:
	pass


func step(_f: int) -> bool:
	if _seg >= segments.size():
		return true
	if _settle > 0:
		_settle -= 1
		return false
	# A death last segment is over. (A hero held still -- by a boss intro, by
	# the exit -- stays held: segments that care deal with it.)
	if _t == 0:
		if player.dying:
			player.respawn()
		state.lives = 9
		# A hero left hanging by the last segment is parked well away for two
		# physics steps first, with grabbing held off, so the hook probe's
		# overlaps catch up: teleported straight into this segment, last frame's
		# overlap would hang them back on the old hook.
		if player.hanging:
			place(Vector2(-4000.0, -4000.0))
			player._regrab = 0.1
			_settle = 2
			return false
	var result: String = segments[_seg][1].call(_t)
	# A teleport leaves last frame's floor contact behind; don't count it as
	# having been in the air.
	if _t < 3:
		s.erase("air")
	_t += 1
	if result != "":
		check(segments[_seg][0], result == "PASS", "" if result == "PASS" else result)
		_release_all()
		_seg += 1
		_t = 0
		s.clear()
	return false


## The pixel point at tile column x's centre, on the top edge of row y.
func px(x: float, y: float) -> Vector2:
	return LevelBuilder.at(x, y)


func tile_of(point: Vector2) -> Vector2:
	return (point / float(Grid.T)).floor()


func where() -> String:
	var t := player.global_position / float(Grid.T)
	return "at tile %.1f,%.1f%s%s" % [t.x - 0.5, t.y, " hanging" if player.hanging else "",
		" dead" if player.dying else ""]


## Landed: back on the floor after being off it this segment.
func landed() -> bool:
	if not player.is_on_floor() and not player.hanging:
		s["air"] = true
	return s.has("air") and player.is_on_floor() and player.velocity.y >= 0.0 and not player.hanging


## Chains hook to hook, holding `dir`: jump at the start, and jump again a beat
## after each grab. Returns "" until the hero lands, then whether they made it
## to column `land_x`, on row `land_y` or anything higher.
func hook_chain(t: int, from: Vector2, dir: StringName, land_x: float, land_y: float, hooks_needed := 0) -> String:
	if t == 0:
		place(from)
		s["hooks"] = []
		s["regrab"] = -1
		return ""
	if t == 2:
		press(dir)
	if t == 4:
		press(&"jump")
	if player.dying:
		return "FAIL: died " + where()
	if player.hanging:
		var hook: Node = player.hanging_from()
		if hook and not s["hooks"].has(hook.name):
			s["hooks"].append(hook.name)
			s["regrab"] = t + 12
			release(&"jump")
	if t == s["regrab"]:
		press(&"jump")
	if not player.is_on_floor():
		s["air"] = true
	if s.has("air") and landed():
		var tile := float(Grid.T)
		var ok: bool = (player.global_position.x >= land_x * tile if dir == &"move_right" else player.global_position.x <= land_x * tile + tile) \
			and player.global_position.y <= land_y * tile + 1.0 and s["hooks"].size() >= hooks_needed
		return "PASS" if ok else "FAIL: landed %s via %s" % [where(), str(s["hooks"])]
	if t > 600:
		return "FAIL: timed out " + where()
	return ""


## Hangs from the hook at `hook`, then jumps straight up. Passes once `got`
## says the thing above was collected.
func hook_then_up(t: int, hook: Vector2, got: Callable) -> String:
	if t == 0:
		place(hook + Vector2(0.0, 26.0))
		return ""
	if player.hanging and not s.has("hung"):
		s["hung"] = t
	if s.has("hung") and t == s["hung"] + 12:
		press(&"jump")
	if not player.is_on_floor():
		s["air"] = true
	if got.call():
		return "PASS"
	if s.has("hung") and t > s["hung"] + 80:
		return "FAIL: didn't reach it from the hook " + where()
	if t > 400:
		return "FAIL: never hung " + where()
	return ""
