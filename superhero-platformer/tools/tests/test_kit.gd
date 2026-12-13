extends GameTest
## The content kit: the five theme tile rows, the new hazard looks, water,
## currents, ice, springs, icicles, fire bars, and enemies carrying items.
## Runs on the theme gallery (tools/gen_theme_gallery.gd), adding a few things
## of its own at run time the way the level editor does.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_kit.gd

## md5 of the greybox row as tools/gen_theme_tiles.gd draws it on the 16 px
## grid (112x16 RGBA, clear pixels zeroed): it changes only on purpose.
const ROW0_MD5 := "33f47e3a1604e5043d7f73c20078165b"
const TILESET := "res://assets/greybox/tileset.tres"
const T := Grid.T
const FLOOR_Y := 192.0          # row 12
const POOL_FLOOR_Y := 224.0     # row 14

var state: Node
var respawner: Node
## [name, Callable(t) -> bool]: each runs until it returns true.
var segments: Array = []
var s := {}
var _seg := 0
var _t := 0


func level_path() -> String:
	return "res://levels/theme_gallery.tscn"


func setup() -> void:
	state = root.get_node_or_null(^"GameState")
	respawner = level.get_node_or_null(^"EnemyRespawner")
	segments = [
		["tiles", _tiles],
		["ladders", _ladders],
		["breakables", _breakables],
		["carried item", _carried],
		["carried special", _carried_special],
		["bosses", _bosses],
		["hazard looks", _hazard_looks],
		["ice", _ice],
		["water", _water],
		["pool", _pool],
		["current", _current],
		["strong current", _strong_current],
		["spring", _spring],
		["spring held", _spring_held],
		["icicle", _icicle],
		["fire bar", _fire_bar],
	]


func step(_f: int) -> bool:
	if _seg >= segments.size():
		return true
	if _t == 0:
		_fresh_hero()
		state.lives = 9
	var done: bool = segments[_seg][1].call(_t)
	_t += 1
	if done or _t > 900:
		if not done:
			check(segments[_seg][0] + " finished", false, "timed out")
		_release_all()
		_seg += 1
		_t = 0
		s.clear()
	return false


func _fresh_hero() -> void:
	if player.dying:
		player.respawn()
	player.health = player.max_health
	player._invuln = 0.0
	player._hurt_timer = 0.0
	player._respawn_grace = 0.0
	player.anim_spr.visible = true


func _clear_after_kill() -> void:
	# The death animation would spend a life and reset the stage; skip it.
	if player.dying:
		player.respawn()
	_fresh_hero()


func _px(x: float, y: float) -> Vector2:
	return LevelBuilder.at(x, y)


# ---------------------------------------------------------------------------
# tiles
# ---------------------------------------------------------------------------
func _tiles(_t: int) -> bool:
	var tex: Texture2D = load("res://assets/greybox/tiles.png")
	var img := tex.get_image()
	img.convert(Image.FORMAT_RGBA8)
	check("the tile sheet is 10 columns by 6 rows of 16 px tiles", img.get_size() == Vector2i(10 * T, 6 * T), str(img.get_size()))
	var row0 := img.get_region(Rect2i(0, 0, 7 * T, T)).get_data()
	for i in range(0, row0.size(), 4):
		if row0[i + 3] == 0:
			row0[i] = 0
			row0[i + 1] = 0
			row0[i + 2] = 0
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(row0)
	check("row 0 (greybox) is as the generator draws it", ctx.finish().hex_encode() == ROW0_MD5)

	check("the tileset keeps its uid", ResourceLoader.get_resource_uid(TILESET) == ResourceUID.text_to_id("uid://ddjr33bltofk8"))
	check("and so does its texture", ResourceLoader.get_resource_uid("res://assets/greybox/tiles.png") == ResourceUID.text_to_id("uid://g3wacbiotyqe"))
	var ts: TileSet = load(TILESET)
	var src := ts.get_source(0) as TileSetAtlasSource
	check("custom data layers: ladder, breakable, surface",
		ts.get_custom_data_layers_count() == 3 and ts.get_custom_data_layer_name(0) == "ladder"
		and ts.get_custom_data_layer_name(1) == "breakable" and ts.get_custom_data_layer_name(2) == "surface"
		and ts.get_custom_data_layer_type(2) == TYPE_INT)

	# Row 0: the greybox's seven tiles.
	var row0_ok := true
	for col in 7:
		row0_ok = row0_ok and _tile_matches(src, Vector2i(col, 0)) and not img.get_region(Rect2i(col * T, 0, T, T)).is_invisible()
	for col in range(7, 10):
		row0_ok = row0_ok and not src.has_tile(Vector2i(col, 0))
	check("row 0's tiles have their collision, data and art", row0_ok)
	check("the tileset is on the 16 px grid", ts.tile_size == Vector2i(T, T) and src.texture_region_size == Vector2i(T, T))

	# Rows 1..5: every tile, the same data per column, ice slippery.
	var rows_ok := true
	var art_ok := true
	var detail := ""
	for row in range(1, 6):
		for col in 10:
			var cell := Vector2i(col, row)
			if not src.has_tile(cell) or not _tile_matches(src, cell):
				rows_ok = false
				detail += " %s" % cell
			var region := img.get_region(Rect2i(col * T, row * T, T, T))
			if region.is_invisible():
				art_ok = false
				detail += " blank%s" % cell
	check("rows 1-5 have all ten tiles with the right collision and data", rows_ok, detail)
	check("and every one of them has art", art_ok, detail)
	var surfaces := []
	for row in range(0, 6):
		for col in 10:
			var cell := Vector2i(col, row)
			if src.has_tile(cell) and int(src.get_tile_data(cell, 0).get_custom_data("surface")) != 0:
				surfaces.append(cell)
	check("only the ice row's SOLID_ALT is slippery", surfaces == [Vector2i(7, 4)], str(surfaces))
	return true


## Collision and custom data a tile in `cell`'s column should have.
func _tile_matches(src: TileSetAtlasSource, cell: Vector2i) -> bool:
	var data := src.get_tile_data(cell, 0)
	if data == null:
		return false
	var col := cell.x
	var polys := data.get_collision_polygons_count(0)
	match col:
		0, 1, 6, 7:
			if polys != 1 or data.get_collision_polygon_points(0, 0) != PackedVector2Array([Vector2(-8, -8), Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8)]) \
					or data.is_collision_polygon_one_way(0, 0):
				return false
		4:
			if polys != 1 or not data.is_collision_polygon_one_way(0, 0) \
					or data.get_collision_polygon_points(0, 0) != PackedVector2Array([Vector2(-8, -8), Vector2(8, -8), Vector2(8, -4), Vector2(-8, -4)]):
				return false
		_:
			if polys != 0:
				return false
	return bool(data.get_custom_data("ladder")) == (col == 2 or col == 3) \
		and bool(data.get_custom_data("breakable")) == (col == 6)


# ---------------------------------------------------------------------------
# ladders and breakables on themed rows
# ---------------------------------------------------------------------------
func _ladders(t: int) -> bool:
	if t == 0:
		var ladders := level.get_node("Ladders")
		var found := []
		for name in ["Ladder_15_7", "Ladder_40_7", "Ladder_74_9", "Ladder_106_6", "Ladder_131_9"]:
			if ladders.get_node_or_null(name) != null:
				found.append(name)
		check("every theme's ladder tiles become a ladder", found.size() == 5, str(found))
		place(_px(15, 12))
		return false
	if t == 2:
		press(&"move_up")
		s["y"] = player.global_position.y
	if t == 50:
		check("a city ladder can be climbed", player.climbing and player.global_position.y < s["y"] - 24.0,
			"climbing=%s y %.1f -> %.1f" % [player.climbing, s["y"], player.global_position.y])
		return true
	return false


func _breakables(t: int) -> bool:
	var tiles: TileMapLayer = level.get_node("Tiles")
	if t == 0:
		check("the city's cracked block is a breakable", tiles.get_cell_atlas_coords(Vector2i(22, 11)) == Vector2i(6, 1))
		place(_px(19, 12))
		player.facing = 1
		player.aim_dir = Vector2.RIGHT
		return false
	if t == 3:
		shoot_now()
	if t == 40:
		check("a shot breaks a themed breakable block",
			tiles.get_cell_source_id(Vector2i(22, 11)) == -1)
		return true
	return false


# ---------------------------------------------------------------------------
# carried items
# ---------------------------------------------------------------------------
func _carried(t: int) -> bool:
	if t == 0:
		s["carrier"] = node("Carrier")
		check("the gallery's walker carries a large health capsule",
			s["carrier"] != null and s["carrier"].carries == Pickup.Kind.HEALTH_LARGE)
		place(_px(2, 12))
		return false
	if t == 3:
		s["count"] = get_nodes_in_group(&"pickups").size()
		s["carrier"].take_damage(99)
	if t == 6:
		var drops := get_nodes_in_group(&"carried_drops")
		check("on death it drops exactly what it carried",
			drops.size() == 1 and drops[0].kind == Pickup.Kind.HEALTH_LARGE, "%d drops" % drops.size())
		var dropped: int = get_nodes_in_group(&"pickups").size() - s["count"]
		check("and nothing else", dropped == 1, "%d dropped" % dropped)
		s["item"] = drops[0] if drops.size() > 0 else null
		check("which doesn't time out", s["item"] != null and s["item"].lifetime == 0.0)
	if t == 340:
		check("it's still there after the usual 5 seconds", is_instance_valid(s["item"]) and s["item"].visible)
		# away from the walker's spot, then back: it comes back
		place(_px(120, 14))
	if t == 350:
		place(_px(2, 12))
	if t == 356:
		var back: Node = node("Carrier")
		check("the walker comes back", back != null and back != s["carrier"] and not back._dead)
		check("not carrying it any more", back != null and back.carries == -1, "carries=%s" % (back.carries if back else "?"))
		check("and the respawner has forgotten it", respawner.spawns.any(func(sp): return sp.node_name == &"Carrier" and sp.properties.get("carries") == -1))
		if back:
			back.drop_chance = 0.0
			back.take_damage(99)
			s["before"] = get_nodes_in_group(&"pickups").size()
	if t == 360:
		check("killed again, it drops nothing carried", get_nodes_in_group(&"carried_drops").size() == 1
			and get_nodes_in_group(&"pickups").size() == s["before"])
		# Pick the capsule up, and leave the rest of the suite free of enemies.
		if is_instance_valid(s["item"]):
			s["item"].queue_free()
		respawner.spawns.clear()
		for enemy in get_nodes_in_group(&"enemies"):
			enemy.queue_free()
		return true
	return false


func _carried_special(t: int) -> bool:
	if t == 0:
		var walker: Node2D = load("res://src/enemies/walker.tscn").instantiate()
		walker.carries = Pickup.Kind.SPECIAL
		walker.carries_special = load("res://src/weapons/bomb.tres")
		walker.position = _px(6, 12)
		level.add_child(walker)
		s["walker"] = walker
		place(_px(2, 12))
	if t == 3:
		s["walker"].die()
	if t == 6:
		var drops := get_nodes_in_group(&"carried_drops")
		check("a carried canister drops with its weapon", drops.size() == 1 and drops[0].kind == Pickup.Kind.SPECIAL
			and drops[0].special != null and drops[0].special.id == &"bomb")
		for d in drops:
			d.queue_free()
		return true
	return false


func _bosses(t: int) -> bool:
	if t == 0:
		var boss: Node2D = load("res://src/bosses/hive_guard.tscn").instantiate()
		boss.position = _px(10, 12)
		level.add_child(boss)
		s["boss"] = boss
		s["before"] = get_nodes_in_group(&"pickups").size()
	if t == 2:
		check("a boss never rolls for drops", s["boss"].drop_chance == 0.0)
		s["boss"].carries = Pickup.Kind.HEALTH_LARGE
		s["boss"].die()
	if t == 10:
		check("and drops nothing, even told to carry something",
			get_nodes_in_group(&"pickups").size() == s["before"] and get_nodes_in_group(&"carried_drops").is_empty())
		s["boss"].queue_free()
		return true
	return false


# ---------------------------------------------------------------------------
# hazards
# ---------------------------------------------------------------------------
func _hazard_looks(t: int) -> bool:
	var looks := [Hazard.Look.LAVA, Hazard.Look.ICE_SPIKES, Hazard.Look.URCHIN, Hazard.Look.THORNS]
	var names := ["lava", "ice spikes", "urchins", "thorns"]
	var i := t / 12
	var k := t % 12
	if i >= looks.size():
		var old: Hazard = load("res://src/level/hazard.tscn").instantiate()
		check("the old looks still kill by default", old.effective_damage() == 0)
		old.free()
		return true
	if k == 0:
		_clear_after_kill()
		place(_px(3, 12))
		var hazard: Hazard = load("res://src/level/hazard.tscn").instantiate()
		hazard.look = looks[i]
		hazard.position = Vector2(24.0, 176.0)
		hazard.size = Vector2(48.0, 16.0)
		level.add_child(hazard)
		s["hazard"] = hazard
		var person: Node2D = load("res://src/rescue/civilian.tscn").instantiate()
		person.position = Vector2(64.0, FLOOR_Y)
		level.add_child(person)
		s["person"] = person
	if k == 6:
		var hazard: Hazard = s["hazard"]
		if looks[i] == Hazard.Look.THORNS:
			check("thorns hurt", player.health == player.max_health - hazard.effective_damage() and not player.dying,
				"hp=%d" % player.health)
			check("by a few points", hazard.effective_damage() > 0 and hazard.effective_damage() < 10)
		else:
			check(names[i] + " kill", player.dying)
		var person: Node = s["person"]
		check(names[i] + " kill civilians, as hazards do", person.state == person.State.LOST and person.cause == person.Cause.HAZARD)
		hazard.queue_free()
		person.queue_free()
		_clear_after_kill()
	return false


func _ice(t: int) -> bool:
	# Normal ground first: let go and you stop dead.
	if t == 0:
		place(_px(2, 12))
	if t == 2:
		press(&"move_right")
	if t == 32:
		release(&"move_right")
		s["let_go"] = player.global_position.x
	if t == 40:
		s["dry_slide"] = player.global_position.x - s["let_go"]
		check("on plain ground, letting go stops you at once", s["dry_slide"] < 1.0, "%.1f px" % s["dry_slide"])
		place(_px(85, 12))
	if t == 42:
		check("an ice floor reads as slippery", player.floor_surface == 1, "surface=%d" % player.floor_surface)
		press(&"move_right")
	if t == 47:
		check("on ice, you're slow to get going", player.velocity.x > 0.0 and player.velocity.x < player.run_speed * 0.5,
			"vx=%.1f" % player.velocity.x)
	if t == 72:
		check("but get up to walking speed", is_equal_approx(player.velocity.x, player.run_speed), "vx=%.1f" % player.velocity.x)
		release(&"move_right")
		s["let_go"] = player.global_position.x
	if t == 130:
		var slide: float = player.global_position.x - s["let_go"]
		check("and let go, you slide on", slide > 16.0 and slide > s["dry_slide"] + 16.0, "%.1f px" % slide)
		check("before stopping", player.velocity.x == 0.0, "vx=%.1f" % player.velocity.x)
		return true
	return false


## The highest the hero gets (smallest y) on a jump from the floor.
func _jump_peak(t: int, start: int) -> float:
	if t == start:
		s["peak"] = player.global_position.y
		press(&"jump")
	if t > start:
		s["peak"] = minf(s["peak"], player.global_position.y)
	return s.get("peak", 0.0)


func _water(t: int) -> bool:
	if t == 0:
		place(_px(2, 12))
	if t >= 2 and t <= 60:
		_jump_peak(t, 2)
	if t == 60:
		release(&"jump")
		s["dry"] = FLOOR_Y - s["peak"]
		var zone: Node2D = load("res://src/hazards/water_zone.tscn").instantiate()
		zone.position = Vector2(16.0, 0.0)
		zone.size = Vector2(160.0, FLOOR_Y)
		level.add_child(zone)
		s["zone"] = zone
		place(_px(2, 12))
	if t == 64:
		check("a water zone placed by code puts the hero in water", player.in_water)
	if t >= 66 and t <= 160:
		_jump_peak(t, 66)
	if t == 160:
		release(&"jump")
		var wet: float = FLOOR_Y - s["peak"]
		check("underwater the jump goes much higher", wet > s["dry"] * 1.4, "%.1f px vs %.1f dry" % [wet, s["dry"]])
		place(Vector2(44.0, 24.0))
	if t == 200:
		check("and the fall is slower", player.in_water and player.velocity.y > 0.0
			and player.velocity.y <= player.water_max_fall + 0.01 and player.velocity.y < player.max_fall,
			"vy=%.1f" % player.velocity.y)
	if t == 250:
		place(_px(2, 12))
		press(&"move_right")
	if t == 260:
		check("walking speed is the same", is_equal_approx(player.velocity.x, player.run_speed), "vx=%.1f" % player.velocity.x)
		release(&"move_right")
		s["zone"].queue_free()
	if t == 263:
		check("out of the water, things are back to normal", not player.in_water)
		return true
	return false


func _pool(t: int) -> bool:
	if t == 0:
		place(_px(110, 7))
		s["splash"] = false
	if not s["splash"]:
		for child in level.get_children():
			if child is DebrisBurst:
				s["splash"] = true
	if t == 50:
		check("jumping into the gallery's pool puts the hero in water", player.in_water)
		check("with a splash", s["splash"])
		return true
	return false


func _current(t: int) -> bool:
	if t == 0:
		place(_px(128, 14))
	if t == 3:
		s["x"] = player.global_position.x
	if t == 33:
		var moved: float = player.global_position.x - s["x"]
		check("a current carries the hero along", moved < -20.0 and moved > -40.0, "%.1f px in 0.5s at -60 px/s" % moved)
		s["x"] = player.global_position.x
		press(&"move_right")
	if t == 63:
		var moved: float = player.global_position.x - s["x"]
		check("walking against it still gets somewhere", moved > 8.0 and moved < 40.0, "%.1f px" % moved)
		return true
	return false


func _strong_current(t: int) -> bool:
	if t == 0:
		var zone: Node2D = load("res://src/hazards/current_zone.tscn").instantiate()
		zone.position = Vector2(16.0, 120.0)
		zone.size = Vector2(200.0, 72.0)
		zone.push = Vector2(200.0, 0.0)
		level.add_child(zone)
		s["zone"] = zone
		place(_px(7, 12))
		press(&"move_left")
	if t == 3:
		s["x"] = player.global_position.x
	if t == 43:
		var moved: float = player.global_position.x - s["x"]
		check("even a strong current can be walked against, slowly", moved < -5.0 and moved > -40.0, "%.1f px" % moved)
		release(&"move_left")
		s["x"] = player.global_position.x
	if t == 63:
		check("and it sweeps you off your feet if you stand still", player.global_position.x - s["x"] > 40.0,
			"%.1f px" % (player.global_position.x - s["x"]))
		s["zone"].queue_free()
		return true
	return false


func _spring_throw(t: int, hold: bool) -> float:
	var spring: Node2D = node("Spring")
	if t == 0:
		place(spring.global_position + Vector2(0.0, -24.0))
		s["bounced"] = false
		s["peak"] = INF
	# Pressed once the coyote time from the last floor has run out, so it's
	# held through the bounce rather than making a jump of its own.
	if t == 8 and hold:
		press(&"jump")
	if player.velocity.y < -100.0 and not s["bounced"]:
		s["bounced"] = true
		# where the feet were when it threw: this frame's move undone
		s["from"] = player.global_position.y - player.velocity.y / 60.0
	if s["bounced"]:
		s["peak"] = minf(s["peak"], player.global_position.y)
		if player.velocity.y > 0.0:
			return s["from"] - s["peak"]
	return -1.0


func _spring(t: int) -> bool:
	var rise := _spring_throw(t, false)
	if rise < 0.0:
		if t > 200:
			check("a spring throws the hero", false, "never bounced")
			return true
		return false
	var want: float = node("Spring").power * T
	check("a spring throws the hero about `power` tiles", absf(rise - want) <= 8.0, "%.1f px, power %.1f tiles" % [rise, want / T])
	s["plain"] = rise
	return true


func _spring_held(t: int) -> bool:
	var rise := _spring_throw(t, true)
	if rise < 0.0:
		if t > 200:
			check("holding jump on a spring", false, "never bounced")
			return true
		return false
	var want: float = node("Spring").power * T
	check("holding jump goes higher", rise > want + 8.0, "%.1f px" % rise)
	return true


func _icicle(t: int) -> bool:
	var ice: Node2D = node("Icicle1")
	if t == 0:
		place(Vector2(ice.global_position.x, FLOOR_Y))
		s["hp"] = player.health
		s["shook"] = false
		s["fell"] = false
	if ice.state == FallingHazard.State.SHAKING:
		s["shook"] = true
	if ice.state == FallingHazard.State.FALLING:
		s["fell"] = true
	if t == 60:
		check("an icicle shakes when the hero passes under", s["shook"])
		check("then falls", s["fell"])
		check("and hurts", player.health == s["hp"] - ice.damage, "hp %d -> %d" % [s["hp"], player.health])
		check("and shatters", ice.state == FallingHazard.State.GONE and not ice.visible)
		# step aside without the respawn signal that place() sends
		player.global_position.x += 60.0
	if t == 60 + int(ice.respawn_time * 60.0) - 40:
		check("it stays gone a while", ice.state == FallingHazard.State.GONE)
	if t == 60 + int((ice.respawn_time + FallingHazard.GROW_TIME) * 60.0) + 10:
		check("then grows back", ice.state == FallingHazard.State.HANGING and ice.visible)
		player.global_position = Vector2(ice.global_position.x, FLOOR_Y)
		s["t"] = t
	if s.has("t") and t == s["t"] + 50:
		check("and falls again", ice.state != FallingHazard.State.HANGING)
		# a death: the hero goes back to the checkpoint, and the icicle goes back up
		player.global_position = player._spawn_point
		player.respawned.emit()
	if s.has("t") and t == s["t"] + 51:
		check("a hero's respawn puts it back up", ice.state == FallingHazard.State.HANGING and ice.drop == 0.0)
		return true
	return false


func _fire_bar(t: int) -> bool:
	var bar: Node2D = node("FireBar")
	if t == 0:
		place(Vector2(bar.global_position.x, FLOOR_Y))
		s["angle"] = bar.angle
		s["hp"] = player.health
	if t == 10:
		check("a fire bar turns", not is_equal_approx(bar.angle, s["angle"]), "%.1f -> %.1f" % [s["angle"], bar.angle])
	if player.health < s["hp"]:
		check("and hurts", player.health == s["hp"] - bar.damage, "hp %d -> %d" % [s["hp"], player.health])
		return true
	if t > 300:
		check("and hurts", false, "never touched the hero")
		return true
	return false
