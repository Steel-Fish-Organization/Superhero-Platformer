extends GameTest
## Enemies keep to their rooms and steer clear of walls and pits.
##
## Builds small sandbox rooms well away from the greybox level, puts enemies in
## them with a stand-in for the hero to react to, lets them run, and watches.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_enemy_ai.gd

const TILESET := "res://assets/greybox/tileset.tres"
const WALKER := "res://src/enemies/walker.tscn"
const HOPPER := "res://src/enemies/hopper.tscn"
const FLYER := "res://src/enemies/flyer.tscn"
const DRONE := "res://src/enemies/drone.tscn"
## Sandbox rooms start here, in cells, one every ROOM_GAP cells across.
const BASE := Vector2i(-1250, 300)
const ROOM_CELLS := Vector2i(54, 15)
const ROOM_GAP := 80
const FLOOR := 12
const RUN := 600

var tiles: TileMapLayer
var cases: Array[Dictionary] = []


func setup() -> void:
	tiles = TileMapLayer.new()
	tiles.tile_set = load(TILESET)
	level.add_child(tiles)
	_hopper_by_pit(0)
	_walker_chasing_over_pit(1)
	_open_edges(2)
	_walls(3)
	_swooper(4)
	_swooper_no_line(5)
	_walk_off(6)
	_drone_at_wall(7)


# --- building -------------------------------------------------------------
func _cell0(room: int) -> Vector2i:
	return BASE + Vector2i(room * ROOM_GAP, 0)


func _px(room: int, cx: float, cy: float) -> Vector2:
	return Vector2(_cell0(room)) * Grid.T + Vector2(cx, cy) * Grid.T


func _room(room: int) -> Node2D:
	var r := Node2D.new()
	r.set_script(load("res://src/room.gd"))
	r.set(&"screens", Vector2i(2, 1))
	r.position = Vector2(_cell0(room)) * Grid.T
	level.add_child(r)
	return r


func _solid(room: int, x0: int, x1: int, y0: int, y1: int) -> void:
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			tiles.set_cell(_cell0(room) + Vector2i(x, y), 0, Vector2i(0, 0))


func _target(at: Vector2) -> Node2D:
	var t := Node2D.new()
	t.global_position = at
	level.add_child(t)
	return t


func _enemy(path: String, at: Vector2, target: Node2D, props := {}) -> Enemy:
	var e: Enemy = load(path).instantiate()
	e.only_active_on_screen = false
	for k in props:
		e.set(k, props[k])
	e.position = at
	level.add_child(e)
	e.player = target
	return e


func _case(name: String, room: Node2D, enemy: Enemy, extra := {}) -> Dictionary:
	var c := {"name": name, "room": room.call(&"rect"), "enemy": enemy, "left_room": 0,
		"min_x": INF, "max_x": -INF, "max_y": -INF, "turns": 0, "last_facing": 0,
		"xs": []}
	c.merge(extra)
	cases.append(c)
	return c


# --- the sandboxes ----------------------------------------------------------
## A bottomless pit between the hopper and the hero: it must not hop in.
func _hopper_by_pit(i: int) -> void:
	var room := _room(i)
	_solid(i, 0, 13, FLOOR, 14)
	_solid(i, 20, 53, FLOOR, 14)
	var t := _target(_px(i, 30, FLOOR))
	var e := _enemy(HOPPER, _px(i, 10.5, FLOOR), t)
	_case("hopper: won't hop into a pit between it and the hero", room, e, {"pit_x": _px(i, 14, 0).x})


## A chasing walker with the hero across a pit: waits at the brink.
func _walker_chasing_over_pit(i: int) -> void:
	var room := _room(i)
	_solid(i, 0, 12, FLOOR, 14)
	_solid(i, 18, 53, FLOOR, 14)
	var t := _target(_px(i, 22, FLOOR))
	var e := _enemy(WALKER, _px(i, 8.5, FLOOR), t, {&"chase": true, &"chase_range": 400.0})
	_case("walker: chasing, it waits at a pit's edge", room, e, {"pit_x": _px(i, 13, 0).x})


## Floor runs on past both sides of the room, with no walls: the room's edges
## are all that stops them.
func _open_edges(i: int) -> void:
	var room := _room(i)
	_solid(i, -6, 59, FLOOR, 14)
	var far := _target(_px(i, 200, FLOOR))
	_case("walker: turns at the room's open edge", room, _enemy(WALKER, _px(i, 46.5, FLOOR), far))
	_case("sine flyer: turns at the room's open edge", room, _enemy(FLYER, _px(i, 48, 6), far))
	_case("height-tracking flyer: stays in the room", room,
		_enemy(FLYER, _px(i, 6, 4), _target(_px(i, -100, -20)), {&"pattern": 1}))
	_case("drifting drone: turns at the room's open edge", room,
		_enemy(DRONE, _px(i, 49, 3), far, {&"drift_speed": 40.0}))


## Walls at both ends: flyers turn before them instead of grinding into them.
func _walls(i: int) -> void:
	var room := _room(i)
	_solid(i, 0, 53, FLOOR, 14)
	_solid(i, 10, 10, 0, FLOOR)
	_solid(i, 30, 30, 0, FLOOR)
	var t := _target(_px(i, 40, FLOOR))
	_case("sine flyer: turns before walls", room, _enemy(FLYER, _px(i, 20, 6), t))
	_case("height-tracking flyer: turns before walls", room, _enemy(FLYER, _px(i, 22, 8), t, {&"pattern": 1}))
	_case("walker: turns at walls", room, _enemy(WALKER, _px(i, 20.5, FLOOR), t))


## A swooper diving at a hero who then runs off into the next room: it stays
## in its room and goes back to its post.
func _swooper(i: int) -> void:
	var room := _room(i)
	_solid(i, 0, 53, FLOOR, 14)
	var t := _target(_px(i, 46, FLOOR))
	var e := _enemy(FLYER, _px(i, 48, 7), t, {&"pattern": 2})
	_case("swooper: never leaves its room, and gets back to its post", room, e,
		{"target": t, "flee_to": _px(i, 70, FLOOR), "home": e.position, "swooped": false})


## The hero is in range but behind a wall: no dive into the wall.
func _swooper_no_line(i: int) -> void:
	var room := _room(i)
	_solid(i, 0, 53, FLOOR, 14)
	_solid(i, 20, 21, 0, FLOOR)
	var t := _target(_px(i, 24, FLOOR))
	var e := _enemy(FLYER, _px(i, 17, 5), t, {&"pattern": 2})
	_case("swooper: doesn't dive at a hero behind a wall", room, e, {"swooped": false})


## Told not to stop at ledges, a walker drops out of its room: it's gone, not
## frozen below the screen -- and that isn't a kill.
func _walk_off(i: int) -> void:
	var room := _room(i)
	_solid(i, 0, 10, FLOOR, 14)
	var t := _target(_px(i, 40, FLOOR))
	var e := _enemy(WALKER, _px(i, 8.5, FLOOR), t, {&"stop_at_ledges": false})
	e.facing = 1
	e.face_player_on_spawn = false
	var c := _case("walker: off a ledge into a pit, it's out of play (not a kill)", room, e, {"died": false})
	e.died.connect(func(_e: Enemy) -> void: c["died"] = true)


## A drifting drone aimed at a hero past a wall: it drifts away from the wall
## but keeps facing the hero.
func _drone_at_wall(i: int) -> void:
	var room := _room(i)
	_solid(i, 0, 53, FLOOR, 14)
	_solid(i, 30, 30, 0, FLOOR)
	var t := _target(_px(i, 40, FLOOR))
	var e := _enemy(DRONE, _px(i, 28.5, 5), t, {&"drift_speed": 40.0, &"sight_range": 1.0})
	_case("drone: drifts back from a wall, still facing the hero", room, e, {"facing_ok": true})


# --- watching ---------------------------------------------------------------
func step(f: int) -> bool:
	if f < 2:
		return false
	var t := f - 2
	for c in cases:
		var e = c["enemy"]
		if not is_instance_valid(e) or e.is_queued_for_deletion():
			continue
		var p: Vector2 = e.global_position
		var body: Rect2 = e.body_rect()
		var r: Rect2 = c["room"]
		if p.x + body.position.x < r.position.x - 0.5 or p.x + body.end.x > r.end.x + 0.5 \
				or p.y + body.position.y < r.position.y - 0.5:
			c["left_room"] += 1
		c["min_x"] = minf(c["min_x"], p.x)
		c["max_x"] = maxf(c["max_x"], p.x)
		c["max_y"] = maxf(c["max_y"], p.y)
		# Counted from the first look: turning to face the hero on waking
		# isn't a turn.
		if c["last_facing"] == 0:
			c["last_facing"] = e.facing
		elif e.facing != c["last_facing"]:
			c["turns"] += 1
			c["last_facing"] = e.facing
		# Drones face the hero whichever way they drift: count the drift.
		if e.get(&"_drift_dir") != null:
			if c.get("last_drift", 0.0) != 0.0 and e.get(&"_drift_dir") != c["last_drift"]:
				c["drift_turns"] = c.get("drift_turns", 0) + 1
			c["last_drift"] = e.get(&"_drift_dir")
		if t >= RUN - 120:
			c["xs"].append(p.x)
		if c.has("swooped") and e.get(&"_swooping"):
			c["swooped"] = true
		if c.has("facing_ok") and e.facing != 1:
			c["facing_ok"] = false
		# The swooper's hero runs off into the next room mid-dive.
		if c.has("flee_to") and c["swooped"] and not c.has("fled"):
			c["fled"] = t
			(c["target"] as Node2D).global_position = c["flee_to"]
	if t < RUN:
		return false
	_report()
	return true


func _report() -> void:
	for c in cases:
		var name: String = c["name"]
		var e = c["enemy"]
		var alive: bool = is_instance_valid(e) and not e.is_queued_for_deletion()
		var floor_y := Vector2(_cell0(0) + Vector2i(0, FLOOR)).y * Grid.T
		if name.begins_with("walker: off a ledge"):
			check(name, not alive and not c["died"], "alive %s, died %s" % [alive, c["died"]])
			continue
		if not alive:
			check(name, false, "it's gone")
			continue
		var stayed: bool = c["left_room"] == 0
		if name.begins_with("hopper"):
			check(name, stayed and c["max_y"] <= floor_y + 1.0 and c["max_x"] < c["pit_x"],
				"max y %.0f (floor %.0f), max x %.0f (pit at %.0f)" % [c["max_y"], floor_y, c["max_x"], c["pit_x"]])
		elif name.begins_with("walker: chasing"):
			check(name, stayed and e.is_on_floor() and c["max_x"] < c["pit_x"] and c["max_x"] > c["pit_x"] - 12.0,
				"max x %.0f (pit at %.0f), on floor %s" % [c["max_x"], c["pit_x"], e.is_on_floor()])
		elif name.begins_with("swooper: never"):
			var home: Vector2 = c["home"]
			check(name, stayed and c["swooped"] and c.has("fled") and e.global_position.distance_to(home) < 3.0
				and not e.get(&"_returning"),
				"left room %d, swooped %s, %.0f px from its post" % [c["left_room"], c["swooped"], e.global_position.distance_to(home)])
		elif name.begins_with("swooper: doesn't"):
			check(name, not c["swooped"] and stayed, "swooped %s" % c["swooped"])
		elif name.begins_with("drifting drone"):
			check(name, stayed and c.get("drift_turns", 0) >= 1 and _still_moving(c),
				"left room %d frames, drift turns %d, moving %s" % [c["left_room"], c.get("drift_turns", 0), _still_moving(c)])
		elif name.begins_with("drone"):
			check(name, stayed and c["turns"] == 0 and c["facing_ok"] and e.get(&"_drift_dir") != 0.0
				and _still_moving(c) and c["max_x"] < _px(7, 30, 0).x - 4.0,
				"facing ok %s, max x %.0f, moving %s" % [c["facing_ok"], c["max_x"], _still_moving(c)])
		else:
			# Turned at least once, never left the room, and still going at
			# the end rather than pinned somewhere.
			check(name, stayed and c["turns"] >= 1 and _still_moving(c),
				"left room %d frames, turns %d, moving at the end %s" % [c["left_room"], c["turns"], _still_moving(c)])


## Moved more than a few pixels over the last two seconds.
func _still_moving(c: Dictionary) -> bool:
	var xs: Array = c["xs"]
	if xs.is_empty():
		return false
	return xs.max() - xs.min() > 8.0
