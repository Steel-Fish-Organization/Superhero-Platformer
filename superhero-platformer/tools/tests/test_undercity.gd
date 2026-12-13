extends RouteTest
## UNDERCITY, the dark path's stage, and its boss BROODMOTHER. The stage is
## played piece by piece with real input -- the sludge pits, Bram's island, the
## drop, the cracked wall and the letter, the crawlway, the platforms over the
## sludge, Ivo's detour, both ladders and the corridor -- checking each person
## can be reached inside their clock. Then the fight: the intro, each attack,
## staying in the room, the brood (capped, one hit, nothing dropped, never
## respawned), the slide cap and hit guard, enraging, a death resetting the
## fight and clearing the brood, a balance run by a bot, and the win.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_undercity.gd

const FA := 12     # room A's floor row (y 192)
const F := 27      # the sewer's floor row (y 432)
const FD := 42     # the lower tunnel's floor row (y 672)
const T := Grid.T

var arena: BossArena
var boss: Boss
var hud: Node
var p1: Node2D
var p2: Node2D


func level_path() -> String:
	return "res://levels/undercity.tscn"


func build_segments() -> void:
	arena = node("BossArena")
	boss = arena.boss
	hud = get_first_node_in_group(&"hud")
	p1 = node("Platform1")
	p2 = node("Platform2")
	segments.append(["the stage is laid out right", _layout])
	segments.append(["the boss waits out of sight, and isn't respawned like an enemy", _dormant])
	# A -- the drain mouth
	segments.append(["a walking jump clears the first sludge pit", _first_pit])
	segments.append(["a short jump lands on Bram's island; Bram and the bomb are reachable", _island])
	segments.append(["a walking jump clears the second sludge pit", _second_pit])
	segments.append(["the hole in the floor drops you into B", _drop])
	# B -- the landing, the cracked wall, the crawlway, the pool
	segments.append(["a charged shot breaks the cracked wall", _cracked_wall])
	segments.append(["and the letter R is behind it", _letter])
	segments.append(["a slide gets through the crawlway", _crawlway])
	segments.append(["the first platform carries you to Sola, inside her clock", _sola])
	segments.append(["the second platform carries you on over the sludge", _second_platform])
	# C -- the sump
	segments.append(["walking on brings you into C", _into_c])
	segments.append(["Ivo's detour: up the gantry ladder, inside his clock", _ivo])
	segments.append(["and back off the gantry, beside the ladder down", _off_gantry])
	segments.append(["the ladder climbs down into D", _ladder_down])
	# D -- the corridor
	segments.append(["the corridor shutter shuts behind you; the capsules heal", _corridor])
	# E -- BROODMOTHER
	segments.append(["walking in shuts the door and starts the intro", _intro])
	segments.append(["the hero is held while its bar fills, then the fight starts", _fill])
	segments.append(["it crawls, lays and spits, and it and its brood stay in the room", _fights])
	segments.append(["a larva dies to one shot, drops nothing, and is never respawned", _larva])
	segments.append(["shots hurt it; a slide only does a little", _damage])
	segments.append(["it shrugs off hits while it's still flashing", _guard])
	segments.append(["low on health it crawls faster, spits three, lays more", _enrage])
	segments.append(["dying mid-fight calls the fight off and clears the brood", _reset])
	segments.append(["walking back in starts it again from the top", _again])
	segments.append(["balance: a bot that aims perfectly and dodges by spacing beats it", _balance])
	segments.append(["beating it clears the brood, reveals the exit, which ends the stage", _beaten])


# ---------------------------------------------------------------------------
# layout
# ---------------------------------------------------------------------------
func _layout(_t: int) -> String:
	var problems := []
	if node("RescueTracker").stage_id != &"undercity":
		problems.append("tracker stage is %s" % node("RescueTracker").stage_id)
	if level.stage_id != &"undercity":
		problems.append("level stage is %s" % level.stage_id)
	if level.music == null or level.music.resource_path != "res://assets/audio/music/stage.wav":
		problems.append("music is %s" % level.music)
	for thing in get_nodes_in_group(&"civilians") + get_nodes_in_group(&"stage_goal") + [level.get_node(^"PlayerSpawn")]:
		if not get_nodes_in_group(&"rooms").any(func(room: Node) -> bool: return room.contains(thing.global_position + Vector2(0, -4))):
			problems.append("%s outside every room" % thing.name)
	var names := get_nodes_in_group(&"civilians").map(func(c: Node) -> String: return c.display_name)
	names.sort()
	if names != ["Bram", "Ivo", "Sola"]:
		problems.append("civilians %s" % str(names))
	var clocks := get_nodes_in_group(&"civilians").filter(func(c: Node) -> bool: return c.danger_time >= 12.0 and c.danger_time <= 20.0)
	if clocks.size() < 2:
		problems.append("%d on a 12-20 s clock" % clocks.size())
	for c in get_nodes_in_group(&"civilians"):
		if arena.rect().has_point(c.global_position):
			problems.append("%s is in the boss room" % c.display_name)
	var caches := level.find_children("Cache*", "", true, false)
	if caches.size() != 1 or caches[0].letter != "R" or caches[0].upgrade != null:
		problems.append("caches: %s" % str(caches.map(func(c: Node) -> String: return "%s/%s" % [c.letter, c.upgrade])))
	if get_nodes_in_group(&"boss").size() != 1 or not boss.is_in_group(&"broodmother"):
		problems.append("%d bosses" % get_nodes_in_group(&"boss").size())
	var exit: Node = arena.get_node_or_null(^"Exit")
	if exit == null or exit.outro != "":
		problems.append("no Exit, or it has an outro")
	var enemies := _placed_enemies("res://levels/undercity.tscn")
	if enemies < 12:
		problems.append("only %d enemies" % enemies)
	print("      (%d enemies placed; Power Plant has %d, populations included)" % [enemies, _placed_enemies("res://levels/power_plant.tscn")])
	return "PASS" if problems.is_empty() else "FAIL: " + ", ".join(problems)


## Enemies placed in a level scene, counted from the file.
func _placed_enemies(path: String) -> int:
	var scene_state := (load(path) as PackedScene).get_state()
	var n := 0
	for i in scene_state.get_node_count():
		var inst := scene_state.get_node_instance(i)
		if inst and inst.resource_path.begins_with("res://src/enemies/"):
			n += 1
	return n


func _dormant(_t: int) -> String:
	var problems := []
	if boss.visible or boss.collision_layer != 0 or boss.get_contact_damage() != 0:
		problems.append("it's out before the fight")
	if boss.take_damage(5):
		problems.append("it can be hurt before the fight")
	var respawner: EnemyRespawner = level.get_node(^"EnemyRespawner")
	respawner.register_all(level)
	if respawner.spawns.any(func(sp) -> bool: return sp.instance is Boss):
		problems.append("the respawner noted it")
	respawner.spawns.clear()
	if arena.get_node(^"Exit").visible:
		problems.append("the exit shows before it's beaten")
	return "PASS" if problems.is_empty() else "FAIL: " + ", ".join(problems)


# ---------------------------------------------------------------------------
# A
# ---------------------------------------------------------------------------
func _first_pit(t: int) -> String:
	match t:
		0: place(px(4, FA))
		2: press(&"move_right")
	if not s.has("jumped") and player.global_position.x >= 5 * T + 12:
		s["jumped"] = true
		press(&"jump")
	if landed() and t > 20:
		return "PASS" if player.global_position.x > 8 * T and not player.dying else "FAIL: " + where()
	return "FAIL: " + where() if t > 240 or player.dying else ""


## A walking jump, let go of mid-air, onto the island between the pits; free
## Bram, pick up the bomb.
func _island(t: int) -> String:
	var bram := civilian("Bram")
	match t:
		0: place(px(11, FA))
		2: press(&"move_right")
	if player.dying:
		return "FAIL: died " + where()
	if not s.has("jumped") and player.global_position.x >= 12 * T + 12:
		s["jumped"] = true
		press(&"jump")
	if s.has("jumped") and not s.has("let_go") and player.global_position.x >= 16 * T:
		s["let_go"] = true
		release(&"move_right")
		release(&"jump")
	if s.has("let_go") and not s.has("landed"):
		if landed():
			if absf(player.global_position.y - FA * T) > 1.0 or player.global_position.x > 18 * T:
				return "FAIL: landed " + where()
			s["landed"] = t
		return "FAIL: " + where() if t > 240 else ""
	if s.has("landed"):
		if not bram.is_saved():
			_free(bram, t)
		elif player.special_weapon() == null:
			press(&"move_right")
		else:
			release(&"move_right")
			var on_island: bool = absf(player.global_position.y - FA * T) < 1.0
			return "PASS" if player.special_weapon().id == &"bomb" and on_island else "FAIL: got %s %s" % [player.special_weapon().id, where()]
	return "FAIL: Bram saved %s, %s" % [bram.is_saved(), where()] if t > 400 else ""


## Walks over to someone and presses interact.
func _free(person: Node2D, t: int) -> void:
	var dx := person.global_position.x - player.global_position.x
	if absf(dx) > 5.0:
		press(&"move_right" if dx > 0.0 else &"move_left")
		release(&"move_left" if dx > 0.0 else &"move_right")
		return
	release(&"move_left")
	release(&"move_right")
	if not s.has("asked"):
		s["asked"] = t
		press(&"interact")
	elif t >= s["asked"] + 3:
		release(&"interact")
		if t >= s["asked"] + 6:
			s.erase("asked")


func _second_pit(t: int) -> String:
	match t:
		0: place(px(17, FA))
		2: press(&"move_right")
	if not s.has("jumped") and player.global_position.x >= 17 * T + 12:
		s["jumped"] = true
		press(&"jump")
	if landed() and t > 20:
		return "PASS" if player.global_position.x > 20 * T and absf(player.global_position.y - FA * T) < 1.0 else "FAIL: " + where()
	return "FAIL: " + where() if t > 240 or player.dying else ""


func _drop(t: int) -> String:
	match t:
		0: place(px(21, FA))
		2: press(&"move_right")
	if t > 4 and not player.is_on_floor():
		release(&"move_right")
	if landed() and player.global_position.y > FA * T + 8:
		var ok: bool = absf(player.global_position.y - F * T) < 1.0 and camera.current.name == "RoomB"
		return "PASS" if ok else "FAIL: landed %s in %s" % [where(), camera.current.name]
	return "FAIL: " + where() if t > 300 else ""


# ---------------------------------------------------------------------------
# B
# ---------------------------------------------------------------------------
func _cracked_wall(t: int) -> String:
	match t:
		0: place(px(22, F))
		2: press(&"move_left")
		3: release(&"move_left")
		6:
			var full: Weapon = player.weapons[0]
			while full.charged != null:
				full = full.charged
			player._fire_cooldown = 0.0
			player._fire(full)
		60:
			var tiles: TileMapLayer = level.get_node(^"Tiles")
			# Two tiles (32 px) open at the bottom: room for the hero.
			for y in range(F - 2, F):
				if tiles.get_cell_source_id(Vector2i(20, y)) != -1:
					return "FAIL: tile 20,%d still there" % y
			return "PASS"
	return ""


func _letter(t: int) -> String:
	match t:
		0: place(px(22, F))
		2: press(&"move_left")
	if state.letters.has("R"):
		return "PASS"
	return "FAIL: " + where() if t > 300 else ""


func _crawlway(t: int) -> String:
	match t:
		0: place(px(27, F))
		2: press(&"move_right")
	# Slide, and slide again if it stopped short inside.
	if t % 30 == 4:
		press(&"slide")
	if t % 30 == 8:
		release(&"slide")
	if player.global_position.x > 34.5 * T and not player.sliding and not player.crouching:
		return "PASS"
	return "FAIL: " + where() if t > 300 else ""


## Waits for a platform to come to the near end, rides it across, and steps
## off the far end. Returns "" while under way, "ON" once on solid ground.
func _ride(t: int, platform: Node2D, near_x: float, travel: float, step_on_x: int) -> String:
	if player.dying or player.global_position.y > F * T + 32:
		return "FAIL: fell " + where()
	if not s.has("on"):
		if not s.has("walking") and platform.position.x < near_x + 2.0:
			s["walking"] = true
			press(&"move_right")
		if s.has("walking") and player.is_on_floor() and player.global_position.x > step_on_x * T + 10:
			s["on"] = t
			release(&"move_right")
	elif not s.has("off") and platform.position.x > near_x + travel - 2.0:
		s["off"] = t
		press(&"move_right")
	elif s.has("off") and t > s["off"] + 20:
		release(&"move_right")
		if player.is_on_floor():
			return "ON"
	return "FAIL: " + where() if t > 900 else ""


func _sola(t: int) -> String:
	var sola := civilian("Sola")
	if t == 0:
		place(px(34, F))
		return ""
	if not s.has("across"):
		var r := _ride(t, p1, 35 * T + 16, 7 * T, 36)
		if r == "ON":
			s["across"] = t
			if player.global_position.x < 43 * T or player.global_position.x > 45 * T:
				return "FAIL: stepped off at " + where()
		return "" if r == "ON" else r
	if not sola.is_saved():
		_free(sola, t)
		if sola.state == Civilian.State.LOST:
			return "FAIL: Sola's clock ran out"
		return "FAIL: couldn't free Sola " + where() if t > 1200 else ""
	print("      (Sola freed with %.1f s of %.0f left)" % [sola.time_left, sola.danger_time])
	return "PASS" if not player.dying else "FAIL: " + where()


func _second_platform(t: int) -> String:
	if t == 0:
		place(px(43, F))
		return ""
	var r := _ride(t, p2, 44 * T + 16, 7 * T, 45)
	if r == "ON":
		return "PASS" if player.global_position.x > 52 * T and absf(player.global_position.y - F * T) < 1.0 else "FAIL: " + where()
	return r


# ---------------------------------------------------------------------------
# C
# ---------------------------------------------------------------------------
func _into_c(t: int) -> String:
	match t:
		0: place(px(52, F))
		2: press(&"move_right")
	if player.global_position.x > 55 * T:
		release(&"move_right")
		if camera.current.name == "RoomC" and not camera.transitioning:
			return "PASS"
	return "FAIL: %s in %s" % [where(), camera.current.name] if t > 300 else ""


## Carries on from _into_c without a teleport, so Ivo's clock is the real one.
func _ivo(t: int) -> String:
	var ivo := civilian("Ivo")
	var ladder_x := 62 * T + 8.0
	if player.dying:
		return "FAIL: died " + where()
	if ivo.state == Civilian.State.LOST:
		return "FAIL: Ivo's clock ran out " + where()
	if not s.has("at_ladder"):
		press(&"move_right")
		if player.global_position.x >= ladder_x - 1.0:
			s["at_ladder"] = true
			release(&"move_right")
			press(&"move_up")
	elif not s.has("up"):
		if not player.climbing and player.is_on_floor() and player.global_position.y <= 20 * T + 1.0:
			s["up"] = t
			release(&"move_up")
	elif not ivo.is_saved():
		_free(ivo, t)
	else:
		release(&"move_right")
		print("      (Ivo freed with %.1f s of %.0f left)" % [ivo.time_left, ivo.danger_time])
		return "PASS"
	return "FAIL: " + where() if t > 1200 else ""


func _off_gantry(t: int) -> String:
	if t == 2:
		press(&"move_left")
	if player.dying:
		return "FAIL: died " + where()
	if t > 10 and landed() and player.global_position.y > 20.5 * T:
		release(&"move_left")
		var ok: bool = absf(player.global_position.y - F * T) < 1.0 and player.global_position.x < 60 * T
		return "PASS" if ok else "FAIL: landed " + where()
	return "FAIL: " + where() if t > 600 else ""


func _ladder_down(t: int) -> String:
	match t:
		0: place(px(57, F))
		2: press(&"move_down")
	# Climbing moves the hero by hand, so the floor contact from the top rung
	# lingers: watch for the climb itself rather than for leaving the floor.
	if player.climbing:
		s["climbed"] = true
	if s.has("climbed") and not player.climbing and player.is_on_floor() and player.global_position.y > F * T + 8:
		var ok: bool = absf(player.global_position.y - FD * T) < 1.0 and camera.current.name == "RoomD"
		return "PASS" if ok else "FAIL: %s in %s" % [where(), camera.current.name]
	return "FAIL: " + where() if t > 900 else ""


# ---------------------------------------------------------------------------
# D
# ---------------------------------------------------------------------------
func _corridor(t: int) -> String:
	var door: ShutterDoor = node("CorridorDoor")
	match t:
		0:
			place(px(64, FD))
			player.health = 10
		2: press(&"move_right")
	if player.global_position.x >= 78.5 * T:
		release(&"move_right")
		var ok: bool = door.is_shut() and player.health >= 20 and camera.current.name == "RoomD"
		return "PASS" if ok else "FAIL: door %s, health %d, %s" % [door.state, player.health, where()]
	return "FAIL: %s, door %s" % [where(), door.state] if t > 600 else ""


# ---------------------------------------------------------------------------
# E -- the fight
# ---------------------------------------------------------------------------
func _intro(t: int) -> String:
	match t:
		0: place(px(78, FD))
		2: press(&"move_right")
	if arena.state == BossArena.State.INTRO:
		var door: ShutterDoor = arena.get_node(^"EntryDoor")
		var ok: bool = door.is_shut() and player.frozen and boss.visible and hud.is_showing_boss()
		return "PASS" if ok else "FAIL: door shut %s, frozen %s, shown %s, bar %s" % [
			door.is_shut(), player.frozen, boss.visible, hud.is_showing_boss()]
	return "FAIL: arena state %d, %s" % [arena.state, where()] if t > 600 else ""


func _fill(t: int) -> String:
	if arena.state == BossArena.State.INTRO:
		if not player.frozen:
			return "FAIL: the hero could move during the intro"
		return "FAIL: the intro never ended" if t > 600 else ""
	var music: AudioStreamPlayer = level.get_node(^"Music")
	var ok: bool = arena.state == BossArena.State.FIGHT and boss.is_fighting() and not player.frozen \
		and boss.displayed_health == boss.max_health and hud._boss_health == boss.max_health \
		and music.stream == arena.music and music.playing
	return "PASS" if ok else "FAIL: state %d, bar %d/%d, music %s" % [arena.state, hud._boss_health, boss.max_health, music.stream]


## Lets it fight a hero who can't be hurt and stands still, and watches.
func _fights(t: int) -> String:
	var queen = boss
	player._invuln = 1.0
	if t == 0:
		s["seen"] = {}
		s["out"] = 0
		s["brood_out"] = 0
		s["most"] = 0
		s["globs"] = 0
		s["known"] = {}
		s["misses"] = []
		s["respawned"] = false
	s["seen"][queen.action] = true
	if not arena.rect().grow(2).has_point(queen.global_position):
		s["out"] += 1
	var brood: Array = queen.live_larvae()
	s["most"] = maxi(s["most"], brood.size())
	for larva in brood:
		if not arena.rect().has_point(larva.global_position):
			s["brood_out"] += 1
	# Each volley: its first glob lands on the hero.
	var fresh := []
	for glob in queen.live_globs():
		if not s["known"].has(glob.get_instance_id()):
			s["known"][glob.get_instance_id()] = true
			fresh.append(_lands_at(glob))
	if not fresh.is_empty():
		s["globs"] += fresh.size()
		var nearest: float = fresh.map(func(x: float) -> float: return absf(x - player.global_position.x)).min()
		if nearest > 12.0:
			s["misses"].append(int(nearest))
	# With larvae out, they're still not the respawner's.
	if brood.size() > 0 and not s["respawned"]:
		var respawner: EnemyRespawner = level.get_node(^"EnemyRespawner")
		respawner.register_all(level)
		s["respawned"] = respawner.spawns.any(func(sp) -> bool: return sp.instance.is_in_group(&"brood"))
		respawner.spawns.clear()
		if s["respawned"]:
			return "FAIL: the respawner noted a larva"
	if t < 1500:
		return ""
	var laid: bool = s["seen"].has(queen.Action.LAY_TELL)
	var spat: bool = s["seen"].has(queen.Action.SPIT_TELL)
	var ok: bool = laid and spat and s["most"] > 0 and s["most"] <= queen.max_larvae and s["globs"] > 0 \
		and s["out"] == 0 and s["brood_out"] == 0 and s["misses"].is_empty()
	return "PASS" if ok else "FAIL: laid %s, spat %s, most larvae %d, globs %d, frames outside %d/%d, misses %s" % [
		laid, spat, s["most"], s["globs"], s["out"], s["brood_out"], str(s["misses"])]


## Where a glob comes down on the floor.
func _lands_at(glob: Node) -> float:
	var v: Vector2 = glob.velocity
	var p: Vector2 = glob.global_position
	var g: float = glob.gravity_accel
	var dy := (FD * T - 4) - p.y
	var disc := v.y * v.y + 2.0 * g * dy
	if disc < 0.0 or g <= 0.0:
		return p.x
	return p.x + v.x * (-v.y + sqrt(disc)) / g


func _pickups() -> int:
	return get_nodes_in_group(&"pickups").size()


func _larva(t: int) -> String:
	var queen = boss
	player._invuln = 1.0
	if t == 0:
		if queen.live_larvae().is_empty():
			queen._lay()
		s["larva"] = queen.live_larvae()[0]
		s["count"] = queen.live_larvae().size()
		s["pickups"] = _pickups()
		var larva: Enemy = s["larva"]
		if not larva.take_damage(1):
			return "FAIL: the shot didn't land"
	if t == 6:
		var ok: bool = not is_instance_valid(s["larva"]) and _pickups() == s["pickups"] \
			and queen.live_larvae().size() <= s["count"] - 1
		return "PASS" if ok else "FAIL: still there %s, pickups %d -> %d" % [is_instance_valid(s["larva"]), s["pickups"], _pickups()]
	return ""


## A hit, as if the last one had already worn off.
func hit(amount: int, from: Node = null) -> void:
	boss._guard = 0.0
	boss.take_damage(amount, from)


func _damage(_t: int) -> String:
	player._invuln = 1.0
	var before := boss.health
	hit(3)
	var shot := before - boss.health
	before = boss.health
	hit(6, player)
	var slid := before - boss.health
	var ok: bool = shot == 3 and slid == boss.slide_damage and hud._boss_health == boss.health
	return "PASS" if ok else "FAIL: shot took %d, slide took %d, bar %d vs %d" % [shot, slid, hud._boss_health, boss.health]


func _guard(t: int) -> String:
	player._invuln = 1.0
	if t == 0:
		s["before"] = boss.health
		hit(1)
		boss.take_damage(1)
		if boss.health != s["before"] - 1:
			return "FAIL: two hits in a row both counted"
	if t == int(boss.hit_guard * 60.0) + 2:
		boss.take_damage(1)
		return "PASS" if boss.health == s["before"] - 2 else "FAIL: still guarded once the flash is over"
	return ""


func _enrage(t: int) -> String:
	var queen = boss
	player._invuln = 1.0
	if t == 0:
		hit(boss.health - 6)
		if not (queen.enraged and queen.is_fighting()):
			return "FAIL: health %d, enraged %s" % [boss.health, queen.enraged]
		s["speed"] = 0.0
		s["volley"] = 0
		s["known"] = {}
		s["laid"] = 0
	if queen.action == queen.Action.CRAWL:
		s["speed"] = maxf(s["speed"], absf(queen.velocity.x))
	var fresh := 0
	for glob in queen.live_globs():
		if not s["known"].has(glob.get_instance_id()):
			s["known"][glob.get_instance_id()] = true
			fresh += 1
	s["volley"] = maxi(s["volley"], fresh)
	s["laid"] = maxi(s["laid"], queen.live_larvae().size())
	if t < 900:
		return ""
	var ok: bool = is_equal_approx(s["speed"], queen.enraged_crawl_speed) and s["volley"] == queen.enraged_globs \
		and queen.brood_cap() == queen.enraged_max_larvae and s["laid"] <= queen.enraged_max_larvae
	return "PASS" if ok else "FAIL: crawl %.0f, volley %d, cap %d, most larvae %d" % [s["speed"], s["volley"], queen.brood_cap(), s["laid"]]


func _reset(t: int) -> String:
	var queen = boss
	if t == 0:
		player._invuln = 1.0
		if queen.live_larvae().is_empty():
			queen._lay()
		if queen.live_globs().is_empty():
			queen._spit()
		s["larvae"] = queen.live_larvae().duplicate()
		s["globs"] = queen.live_globs().duplicate()
		if s["larvae"].is_empty() or s["globs"].is_empty():
			return "FAIL: couldn't get the brood out to test it"
		state.lives = 3
	if t == 2:
		player._invuln = 0.0
		player._hurt_timer = 0.0
		player.sliding = false
		if not player.take_damage(999):
			return "FAIL: couldn't kill the hero to test it"
	if t == 4:
		player._on_animated_sprite_animation_finished()
	if t == 8:
		var left := 0
		for thing in s["larvae"] + s["globs"]:
			if is_instance_valid(thing):
				left += 1
		var ok: bool = arena.state == BossArena.State.WAITING and boss.phase == Boss.Phase.DORMANT \
			and boss.health == boss.max_health and not boss.visible and not hud.is_showing_boss() \
			and player.global_position.x < 81 * T and left == 0 and get_nodes_in_group(&"brood").is_empty() \
			and not queen.enraged
		return "PASS" if ok else "FAIL: arena %d, phase %d, health %d, %d of the brood left, %s" % [
			arena.state, boss.phase, boss.health, left, where()]
	return ""


func _again(t: int) -> String:
	if t == 2:
		press(&"move_right")
	if arena.state == BossArena.State.FIGHT:
		return "PASS" if boss.health == boss.max_health else "FAIL: health %d" % boss.health
	return "FAIL: arena state %d, %s" % [arena.state, where()] if t > 1500 else ""


# ---------------------------------------------------------------------------
# balance
# ---------------------------------------------------------------------------
## A bot that aims perfectly (at the nearest larva, else the queen) and fires
## as fast as the gun allows, uncharged. It only dodges by keeping its
## distance, stepping out from under globs, and hopping -- over a larva, or
## over the queen when it's cornered. It's healed when nearly dead, so one run
## gives both numbers; damage past 28 means a real player would have died.
func _balance(t: int) -> String:
	if t == 0:
		s["hp"] = player.health
		s["taken"] = 0
		s["heals"] = 0
		s["shots"] = 0
	if player.health < s["hp"]:
		s["taken"] += s["hp"] - player.health
	if player.health <= 6:
		player.heal(player.max_health)
		s["heals"] += 1
	s["hp"] = player.health
	if boss.is_beaten():
		_release_all()
		var line := "BALANCE  BROODMOTHER: beaten in %.1f s, hero took %d of %d (%d near-deaths healed), %d shots" % [
			t / 60.0, s["taken"], player.max_health, s["heals"], s["shots"]]
		print("      (" + line + ")")
		return "PASS"
	if player.dying:
		return "FAIL: the bot died"
	if t > 90 * 60:
		return "FAIL: not beaten in 90 s, health %d/%d" % [boss.health, boss.max_health]
	_bot_move()
	_bot_fire()
	return ""


func _bot_fire() -> void:
	var queen = boss
	var from := player.global_position + Vector2(0, -12)
	var target: Vector2 = queen.global_position + Vector2(0, -12)
	var nearest := 120.0
	for larva in queen.live_larvae():
		var d: float = larva.global_position.distance_to(player.global_position)
		if d < nearest:
			nearest = d
			target = larva.global_position + Vector2(0, -4)
	if player._fire_cooldown <= 0.0:
		player.aim_dir = (target - from).normalized()
		var before: int = live_shots().size()
		player._fire(player.weapons[0])
		if live_shots().size() > before:
			s["shots"] += 1


func _bot_move() -> void:
	var queen = boss
	var hx := player.global_position.x
	var qx: float = queen.global_position.x
	var r := arena.rect()
	var left := r.position.x + 28.0
	var right := r.end.x - 28.0
	var side := signf(hx - qx)
	if side == 0.0:
		side = 1.0
	var dir := 0.0
	var jump := false

	# Keep about 100 px from it, on whichever side you're on.
	var want := qx + side * 100.0
	if want < left or want > right:
		# Cornered: when it gets close, jump over it.
		if absf(hx - qx) < 60.0:
			dir = -side
			jump = true
		else:
			dir = 0.0
	elif absf(want - hx) > 6.0:
		dir = signf(want - hx)

	# Step out from under a glob that's coming down near you.
	for glob in queen.live_globs():
		var land := _lands_at(glob)
		if absf(land - hx) < 20.0:
			var away := signf(hx - land) if hx != land else -side
			if (away < 0.0 and hx < left + 8.0) or (away > 0.0 and hx > right - 8.0):
				away = -away
			dir = away
	# Hop a larva that gets close.
	for larva in queen.live_larvae():
		if absf(larva.global_position.x - hx) < 22.0 and larva.is_on_floor():
			jump = true

	if s.has("airborne"):
		# Mid-jump: hold the jump and the direction it started with.
		if player.is_on_floor() and player.velocity.y >= 0.0 and s["airborne"] > 4:
			s.erase("airborne")
			release(&"jump")
		else:
			s["airborne"] += 1
			return
	_hold(dir)
	if jump and player.is_on_floor():
		press(&"jump")
		s["airborne"] = 0


func _hold(dir: float) -> void:
	if dir > 0.0:
		release(&"move_left")
		press(&"move_right")
	elif dir < 0.0:
		release(&"move_right")
		press(&"move_left")
	else:
		release(&"move_left")
		release(&"move_right")


# ---------------------------------------------------------------------------
# the win
# ---------------------------------------------------------------------------
func _beaten(t: int) -> String:
	var exit: Node2D = arena.get_node(^"Exit")
	var queen = boss
	if t == 0:
		player._invuln = 9.0
		if not boss.is_beaten():
			if queen.live_larvae().is_empty():
				queen._lay()
			hit(99)
		s["frame"] = t
	if t == 10 and not get_nodes_in_group(&"brood").is_empty():
		return "FAIL: %d larvae outlived it" % get_nodes_in_group(&"brood").size()
	if t == 10 and not queen.live_globs().is_empty():
		return "FAIL: its globs outlived it"
	if exit.visible and not s.has("walking"):
		if boss.phase != Boss.Phase.DEFEATED:
			return "FAIL: the exit showed during the explosions"
		s["walking"] = true
		place(exit.global_position + Vector2(-40.0, 0.0))
		press(&"move_right")
	if exit.get(&"finished"):
		return "PASS" if state.outcome_of(&"undercity") != "" else "FAIL: no outcome recorded"
	return "FAIL: exit visible %s, %s" % [exit.visible, where()] if t > 600 else ""
