extends RouteTest
## ROOFTOPS, the hero path's middle stage, and its boss WEATHERVANE.
##
## First the stage, played piece by piece with real input: every gap between
## the roofs (and that falling down one is fatal), the hooks, the ladder, the
## fire escape, the lift, every civilian and cache, the corridor shutter.
## Then the fight: the intro and the bar, each attack and its tell, staying in
## the room, damage, the slide cap and the hit guard, enraging, a death calling
## it off (and clearing its lightning), the win revealing the exit, and the
## exit ending the stage.
##
## Last, a balance check: a bot that aims perfectly but dodges only by keeping
## its distance and hopping fights it for real, and the time and damage are
## printed.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_rooftops.gd

const FA := 27     # the roofs' floor row (y 432)
const FB := 28     # the tower room's floor row (y 448)
const FT := 12     # the tower roof and corridor's floor row (y 192)
const T := Grid.T

var lift: Node2D
var arena: BossArena
var hud: Node


func level_path() -> String:
	return "res://levels/rooftops.tscn"


func build_segments() -> void:
	# The hops pick a perch at random; the same seed makes every run the same.
	seed(int(OS.get_environment("RT_SEED")) if OS.get_environment("RT_SEED") != "" else 20261208)
	lift = node("Platform1")
	arena = node("BossArena")
	hud = get_first_node_in_group(&"hud")
	segments.append(["the level is laid out right", _layout])
	segments.append(["Rosa can be rescued", _rescue.bind("Rosa", px(3, FA))])
	segments.append(["a walking jump clears the first gap", _first_gap])
	segments.append(["a walking jump falls short of the wide gap, and the fall is fatal", _walk_short])
	segments.append(["a running jump clears it", _run_gap])
	segments.append(["the hooks carry you over the billboard gap", _hooks])
	segments.append(["Ivy can be rescued on the far roof", _rescue.bind("Ivy", px(49, FA))])
	segments.append(["the Air Dash is on the balcony below the far roof's edge", _balcony])
	segments.append(["and you can jump back up from the balcony", _balcony_back])
	segments.append(["walking on drops you into the tower room", _into_b])
	segments.append(["the ladder climbs to the first landing", _ladder])
	segments.append(["Theo's fire escape: jump up through it and rescue him", _theo])
	segments.append(["the fire escape's next landing is a jump up and right", _fire_escape])
	segments.append(["the lift carries you up to the tower roof", _lift_ride])
	segments.append(["the letter U is a jump off the lift onto the water tower", _letter])
	segments.append(["and from the water tower a jump reaches the roof", _tower_to_roof])
	segments.append(["the corridor shutter opens, and shuts behind you", _corridor])
	# The boss.
	segments.append(["the boss waits out of sight, and the exit is hidden", _dormant])
	segments.append(["walking in shuts the door and starts the intro", _intro])
	segments.append(["the hero is held while its bar fills, then the fight starts", _fill])
	segments.append(["it fires bolts, calls strikes and hops, each after a tell, and stays in its room", _fights])
	segments.append(["a strike hurts a hero in its column, not one who stepped out", _strike_column])
	segments.append(["shots hurt it; a slide only does a little", _damage])
	segments.append(["it shrugs off hits while it's still flashing", _guard])
	segments.append(["low on health it hops faster and strikes twice", _enrage])
	segments.append(["dying mid-fight calls it off and clears its bolts and lightning", _reset])
	segments.append(["walking back in starts it again from the top", _again])
	segments.append(["balance: a perfect-aim bot that only spaces and hops", _balance])
	segments.append(["beating it reveals the exit, which ends the stage", _beaten])


# ---------------------------------------------------------------------------
# the stage
# ---------------------------------------------------------------------------
func _layout(_t: int) -> String:
	var problems := []
	for thing in get_nodes_in_group(&"civilians") + get_nodes_in_group(&"caches") + [level.get_node(^"PlayerSpawn"), arena.get_node(^"Exit")]:
		if not get_nodes_in_group(&"rooms").any(func(room: Node) -> bool: return room.contains(thing.global_position + Vector2(0, -4))):
			problems.append("%s outside every room" % thing.name)
	var names := get_nodes_in_group(&"civilians").map(func(c: Node) -> String: return c.display_name)
	names.sort()
	if names != ["Ivy", "Rosa", "Theo"]:
		problems.append("civilians %s" % str(names))
	var clocks := get_nodes_in_group(&"civilians").filter(func(c: Node) -> bool: return c.danger_time >= 12.0 and c.danger_time <= 20.0)
	if clocks.is_empty():
		problems.append("nobody on a 12-20 s clock")
	for person in get_nodes_in_group(&"civilians"):
		if arena.rect().has_point(person.global_position):
			problems.append("%s is in the boss room" % person.display_name)
	var caches := get_nodes_in_group(&"caches").map(func(c: Node) -> String: return String(c.upgrade.id) if c.upgrade else c.letter)
	caches.sort()
	if caches != ["U", "air_dash"]:
		problems.append("caches %s" % str(caches))
	if get_nodes_in_group(&"boss").size() != 1:
		problems.append("%d bosses" % get_nodes_in_group(&"boss").size())
	if node("RescueTracker").stage_id != &"rooftops":
		problems.append("tracker stage is %s" % node("RescueTracker").stage_id)
	if level.music == null or level.music.resource_path != "res://assets/audio/music/stage.wav":
		problems.append("music %s" % level.music)
	if arena.get_node(^"Exit").outro != "":
		problems.append("the exit has an outro")
	if get_nodes_in_group(&"stage_goal").size() != 1:
		problems.append("%d stage goals" % get_nodes_in_group(&"stage_goal").size())
	return "PASS" if problems.is_empty() else "FAIL: " + ", ".join(problems)


## Walks to someone from `from` and presses interact beside them.
func _rescue(t: int, who: String, from: Vector2) -> String:
	var person := civilian(who)
	if person == null:
		return "FAIL: no %s" % who
	if t == 0:
		place(from)
		return ""
	var dir := signf(person.global_position.x - player.global_position.x)
	if absf(person.global_position.x - player.global_position.x) > 6.0:
		press(&"move_right" if dir > 0.0 else &"move_left")
	else:
		release(&"move_right")
		release(&"move_left")
	if t % 10 == 5:
		press(&"interact")
	if t % 10 == 6:
		release(&"interact")
	if person.is_saved():
		return "PASS"
	return "FAIL: %s, %s state %d" % [where(), who, person.state] if t > 400 or player.dying else ""


func _first_gap(t: int) -> String:
	match t:
		0: place(px(10, FA))
		2: press(&"move_right")
	if not s.has("jumped") and player.global_position.x >= 12 * T + 12:
		s["jumped"] = true
		press(&"jump")
	if landed() and t > 20:
		return "PASS" if player.global_position.x > 15 * T and absf(player.global_position.y - (FA - 1) * T) < 1.0 else "FAIL: landed " + where()
	return "FAIL: " + where() if t > 300 or player.dying else ""


func _walk_short(t: int) -> String:
	if t == 0:
		place(px(20, FA - 1))
		s["lives"] = state.lives
		return ""
	if t == 2:
		press(&"move_right")
	if not s.has("jumped") and player.global_position.x >= 22 * T + 12:
		s["jumped"] = true
		press(&"jump")
	if s.has("jumped") and player.is_on_floor() and player.global_position.x >= 30 * T:
		return "FAIL: a walking jump made it " + where()
	if state.lives < s["lives"]:
		return "PASS"
	return "FAIL: no death " + where() if t > 400 else ""


func _run_gap(t: int) -> String:
	match t:
		0: place(px(19, FA - 1))
		2:
			press(&"run")
			press(&"move_right")
	if not s.has("jumped") and player.global_position.x >= 22 * T + 12:
		s["jumped"] = true
		press(&"jump")
	if landed() and t > 20:
		return "PASS" if player.global_position.x >= 30 * T and absf(player.global_position.y - FA * T) < 1.0 else "FAIL: landed " + where()
	return "FAIL: " + where() if t > 300 or player.dying else ""


func _hooks(t: int) -> String:
	return hook_chain(t, px(35, FA), &"move_right", 47, FA, 2)


func _balcony(t: int) -> String:
	match t:
		0: place(px(48, FA))
		2: press(&"move_left")
	if state.has_upgrade(&"air_dash") and landed():
		return "PASS" if absf(player.global_position.y - (FA + 2) * T) < 1.0 else "FAIL: landed " + where()
	return "FAIL: " + where() if t > 300 or player.dying else ""


func _balcony_back(t: int) -> String:
	match t:
		0: place(px(46, FA + 2))
		2: press(&"move_right")
		4: press(&"jump")
	if landed() and t > 10:
		return "PASS" if absf(player.global_position.y - FA * T) < 1.0 and player.global_position.x >= 47 * T else "FAIL: landed " + where()
	return "FAIL: " + where() if t > 300 or player.dying else ""


func _into_b(t: int) -> String:
	match t:
		0: place(px(52, FA))
		2: press(&"move_right")
	# On the ground at the foot of the tower, with the camera in its room.
	if camera.current.name == "RoomB" and not camera.transitioning and player.is_on_floor() \
			and absf(player.global_position.y - FB * T) < 1.0:
		return "PASS"
	return "FAIL: " + where() if t > 400 or player.dying else ""


func _ladder(t: int) -> String:
	match t:
		0: place(px(58, FB))
		2: press(&"move_up")
	if not player.climbing and landed() and absf(player.global_position.y - (FB - 5) * T) < 1.0:
		return "PASS"
	return "FAIL: " + where() if t > 600 else ""


func _theo(t: int) -> String:
	var theo := civilian("Theo")
	match t:
		0: place(px(56, FB - 5))
		2: press(&"jump")
	# Jumping into the grating's underside catches it: climb on.
	if player.hanging and not s.has("hung"):
		s["hung"] = true
		press(&"move_up")
	var down := landed()
	if t > 10 and down and not s.has("up"):
		if absf(player.global_position.y - (FB - 8) * T) > 1.0:
			return "FAIL: landed " + where()
		s["up"] = t
		release(&"move_up")
	if s.has("up") and (t - s["up"]) % 10 == 3:
		press(&"interact")
	if s.has("up") and (t - s["up"]) % 10 == 4:
		release(&"interact")
	if theo.is_saved():
		return "PASS"
	return "FAIL: %s, Theo state %d" % [where(), theo.state] if t > 300 or player.dying else ""


func _fire_escape(t: int) -> String:
	match t:
		0: place(px(61, FB - 5))
		2: press(&"move_right")
		4: press(&"jump")
	if player.global_position.x >= 64 * T:
		release(&"move_right")
	if landed() and t > 10:
		return "PASS" if absf(player.global_position.y - (FB - 8) * T) < 1.0 else "FAIL: landed " + where()
	return "FAIL: " + where() if t > 300 else ""


## The lift's top surface, in world pixels.
func _lift_top() -> float:
	return lift.global_position.y - 3.0


## Waits at the end of the fire escape for the lift to come down past it,
## steps off onto it, and rides. Returns true once riding.
func _board_lift(t: int) -> bool:
	if t == 0:
		place(px(65, FB - 8))
		return false
	if not s.has("walking") and _lift_top() > (FB - 8) * T + 4:
		s["walking"] = t
		press(&"move_right")
	if s.has("walking") and not s.has("on") and player.is_on_floor() and player.global_position.x > 66 * T + 6 \
			and player.global_position.y > (FB - 8) * T + 1:
		s["on"] = t
		release(&"move_right")
	return s.has("on")


func _lift_ride(t: int) -> String:
	if _board_lift(t) and not s.has("off") and _lift_top() <= FT * T:
		s["off"] = t
		press(&"move_right")
	if player.dying or player.global_position.y > FB * T - 8:
		return "FAIL: fell " + where()
	if s.has("off") and player.is_on_floor() and player.global_position.x > 69 * T:
		return "PASS" if absf(player.global_position.y - FT * T) < 1.0 else "FAIL: " + where()
	return "FAIL: " + where() if t > 900 else ""


func _letter(t: int) -> String:
	if _board_lift(t) and not s.has("jumped") and _lift_top() <= (FT + 1) * T:
		s["jumped"] = t
		press(&"move_left")
		press(&"jump")
	if state.letters.has("U"):
		return "PASS"
	if s.has("jumped") and t > s["jumped"] + 120:
		return "FAIL: jumped, missed it " + where()
	return "FAIL: " + where() if t > 900 or player.dying else ""


func _tower_to_roof(t: int) -> String:
	match t:
		0: place(px(63, FT - 2))
		2:
			press(&"move_right")
			press(&"run")
	if not s.has("jumped") and player.global_position.x >= 64 * T + 10:
		s["jumped"] = true
		press(&"jump")
	if landed() and t > 10:
		return "PASS" if player.global_position.x >= 68.5 * T and absf(player.global_position.y - FT * T) < 1.0 else "FAIL: landed " + where()
	return "FAIL: " + where() if t > 300 or player.dying else ""


func _corridor(t: int) -> String:
	var door: ShutterDoor = node("CorridorDoor")
	match t:
		0: place(px(76, FT))
		2: press(&"move_right")
	if player.global_position.x > 83 * T and door.is_shut() and camera.current.name == "RoomC":
		return "PASS"
	return "FAIL: %s, door %s" % [where(), door.state] if t > 400 else ""


# ---------------------------------------------------------------------------
# the boss
# ---------------------------------------------------------------------------
func _dormant(_t: int) -> String:
	var problems := []
	var boss: Boss = arena.boss
	if boss == null:
		return "FAIL: the arena has no boss"
	if boss.visible or boss.collision_layer != 0 or boss.get_contact_damage() != 0:
		problems.append("it's out before the fight")
	if boss.take_damage(5):
		problems.append("it can be hurt before the fight")
	var respawner: EnemyRespawner = level.get_node(^"EnemyRespawner")
	respawner.register_all(level)
	if respawner.spawns.any(func(sp) -> bool: return sp.instance is Boss):
		problems.append("the respawner noted it")
	respawner.spawns.clear()
	var exit: Area2D = arena.get_node(^"Exit")
	if exit.visible or exit.monitoring:
		problems.append("the exit is live before the boss is beaten")
	return "PASS" if problems.is_empty() else "FAIL: " + ", ".join(problems)


func _intro(t: int) -> String:
	# From the corridor's checkpoint, so a death later comes back to it.
	match t:
		0: place(px(83, FT))
		2: press(&"move_right")
	if arena.state == BossArena.State.INTRO:
		var door: ShutterDoor = arena.get_node(^"EntryDoor")
		var ok: bool = door.is_shut() and player.frozen and arena.boss.visible and hud.is_showing_boss()
		return "PASS" if ok else "FAIL: door shut %s, frozen %s, boss shown %s, bar %s" % [
			door.is_shut(), player.frozen, arena.boss.visible, hud.is_showing_boss()]
	return "FAIL: arena state %d, %s" % [arena.state, where()] if t > 600 else ""


func _fill(t: int) -> String:
	if arena.state == BossArena.State.INTRO:
		if not player.frozen:
			return "FAIL: the hero could move during the intro"
		if hud._boss_health > 0:
			s["filling"] = true
		return "FAIL: the intro never ended" if t > 600 else ""
	var boss: Boss = arena.boss
	var music: AudioStreamPlayer = level.get_node(^"Music")
	var ok: bool = s.has("filling") and arena.state == BossArena.State.FIGHT and boss.is_fighting() and not player.frozen \
		and boss.displayed_health == boss.max_health and hud._boss_health == boss.max_health \
		and music.stream == arena.music and music.playing
	return "PASS" if ok else "FAIL: state %d, bar %d/%d, music %s" % [arena.state, hud._boss_health, boss.max_health, music.stream]


## The boss's own leftovers in the arena.
func _bolts() -> Array:
	return arena.get_children().filter(func(n: Node) -> bool: return n is Projectile and n.hostile)


func _strikes() -> Array:
	return get_nodes_in_group(&"weathervane_strikes").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())


## Lets it fight a hero who can't be hurt (and keeps moving), and watches.
func _fights(t: int) -> String:
	var boss = arena.boss
	player._invuln = 1.0
	if t == 0:
		s["seen"] = {}
		s["perches"] = {}
		s["prev"] = boss.action
		s["untold"] = []
		s["bolts"] = 0
		s["aim_off"] = 0.0
		s["known"] = []
		s["strikes"] = 0
		s["tells"] = {}
		s["out"] = 0
		press(&"move_right")
	# Pace the floor, so the aimed bolts have somewhere new to aim each time.
	if player.global_position.x > 131 * T:
		release(&"move_right")
		press(&"move_left")
	elif player.global_position.x < 111 * T:
		release(&"move_left")
		press(&"move_right")
	var action: int = boss.action
	s["seen"][action] = true
	if action != s["prev"]:
		var need := {boss.Action.BOLTS: boss.Action.BOLT_TELL, boss.Action.STRIKE_HOLD: boss.Action.STRIKE_TELL,
			boss.Action.HOP: boss.Action.HOP_TELL}
		if need.has(action) and s["prev"] != need[action]:
			s["untold"].append("%d after %d" % [action, s["prev"]])
		s["prev"] = action
	if action == boss.Action.PERCH:
		s["perches"][boss.perch] = true
	# Each new bolt: how far off the line to the hero was it fired?
	for bolt in _bolts():
		if not s["known"].has(bolt):
			s["known"].append(bolt)
			s["bolts"] += 1
			var to_hero: Vector2 = (player.global_position + Enemy.PLAYER_CENTRE - bolt.global_position).normalized()
			s["aim_off"] = maxf(s["aim_off"], rad_to_deg(absf(bolt.direction.angle_to(to_hero))))
	# Each strike: how long did its marker show before the lightning?
	for strike in _strikes():
		if not s["known"].has(strike):
			s["known"].append(strike)
			s["strikes"] += 1
		if strike.striking and not s["tells"].has(strike):
			s["tells"][strike] = strike.age
	if not arena.rect().has_point(boss.global_position):
		s["out"] += 1
	if t < 1500:
		return ""
	var shortest := 99.0
	for age in s["tells"].values():
		shortest = minf(shortest, age)
	var problems := []
	for want in [boss.Action.BOLT_TELL, boss.Action.BOLTS, boss.Action.STRIKE_TELL, boss.Action.HOP_TELL, boss.Action.HOP]:
		if not s["seen"].has(want):
			problems.append("never saw action %d" % want)
	if s["perches"].size() < 3:
		problems.append("only perched on %s" % str(s["perches"].keys()))
	if not s["untold"].is_empty():
		problems.append("attacks without a tell: %s" % str(s["untold"]))
	if s["bolts"] == 0 or s["aim_off"] > 12.0:
		problems.append("%d bolts, up to %.1f deg off the hero" % [s["bolts"], s["aim_off"]])
	if s["strikes"] == 0 or shortest < 0.5:
		problems.append("%d strikes, shortest warning %.2f s" % [s["strikes"], shortest])
	if s["out"] > 0:
		problems.append("%d frames outside its room" % s["out"])
	if not problems.is_empty():
		return "FAIL: " + ", ".join(problems)
	print("      %d bolts (worst aim %.1f deg), %d strikes (shortest warning %.2f s), perches %s" % [
		s["bolts"], s["aim_off"], s["strikes"], shortest, str(s["perches"].keys())])
	return "PASS"


## Stops the boss and its fire, and calls a strike on the hero by hand.
func _strike_column(t: int) -> String:
	var boss = arena.boss
	if t == 0:
		boss.set_physics_process(false)
		for bolt in _bolts():
			bolt.queue_free()
		# Not place(): it says the hero respawned, which calls the fight off.
		player.global_position = px(115, FT)
		player.velocity = Vector2.ZERO
		release(&"move_left")
		release(&"move_right")
	if t == 2:
		player._invuln = 0.0
		player._hurt_timer = 0.0
		s["health"] = player.health
		boss._strike()
	# The first one lands on a hero who stayed put.
	if t == 70:
		if player.health >= s["health"] or _strikes().size() > 0:
			boss.set_physics_process(true)
			return "FAIL: standing in it took %d -> %d, %d strikes left %s" % [s["health"], player.health, _strikes().size(), where()]
		player._invuln = 0.0
		player._hurt_timer = 0.0
		s["health"] = player.health
		boss._strike()
	# The second misses a hero who walked out of it in time.
	if t == 74:
		press(&"move_right")
	if t == 100:
		release(&"move_right")
	if t == 150:
		boss.set_physics_process(true)
		return "PASS" if player.health == s["health"] else "FAIL: stepped out and still got hit (%d -> %d)" % [s["health"], player.health]
	return ""


## A hit, as if the last one had already worn off.
func hit(boss: Boss, amount: int, from: Node = null) -> void:
	boss._guard = 0.0
	boss.take_damage(amount, from)


func _damage(_t: int) -> String:
	var boss: Boss = arena.boss
	var before := boss.health
	hit(boss, 3)
	var shot := before - boss.health
	before = boss.health
	hit(boss, 6, player)
	var slid := before - boss.health
	var ok: bool = shot == 3 and slid == boss.slide_damage and slid == 2 and hud._boss_health == boss.health
	return "PASS" if ok else "FAIL: shot took %d, slide took %d, bar %d vs %d" % [shot, slid, hud._boss_health, boss.health]


func _guard(t: int) -> String:
	var boss: Boss = arena.boss
	if t == 0:
		s["before"] = boss.health
		hit(boss, 1)
		boss.take_damage(1)
		if boss.health != s["before"] - 1:
			return "FAIL: two hits in a row both counted"
	if t == 30:
		boss.take_damage(1)
		return "PASS" if boss.health == s["before"] - 2 else "FAIL: still guarded after half a second"
	return ""


func _enrage(t: int) -> String:
	var boss = arena.boss
	player._invuln = 1.0
	if t == 0:
		hit(boss, boss.health - 6)
		if not boss.enraged or boss.strikes != 2 or not boss.is_fighting():
			return "FAIL: health %d, enraged %s, strikes %d" % [boss.health, boss.enraged, boss.strikes]
		s["most"] = 0
		s["hop"] = 0.0
	s["most"] = maxi(s["most"], _strikes().size())
	if boss.action == boss.Action.HOP:
		s["hop"] = boss._hop_len
	if s["most"] >= 2 and s["hop"] > 0.0:
		return "PASS" if s["hop"] <= boss.timed(boss.enraged_hop_time) + 0.001 else "FAIL: hop took %.2f s" % s["hop"]
	return "FAIL: most strikes at once %d, hop %.2f" % [s["most"], s["hop"]] if t > 900 else ""


func _reset(t: int) -> String:
	var boss = arena.boss
	if t == 0:
		state.lives = 3
		# Make sure there's something of its own in the air to be cleared.
		boss._strike()
		boss._bolt()
	if t == 2:
		if _strikes().is_empty() or _bolts().is_empty():
			return "FAIL: couldn't set up a strike and a bolt"
		player._invuln = 0.0
		player._hurt_timer = 0.0
		player.sliding = false
		if not player.take_damage(999):
			return "FAIL: couldn't kill the hero to test it"
	if t == 4:
		player._on_animated_sprite_animation_finished()
	if t == 8:
		var ok: bool = arena.state == BossArena.State.WAITING and boss.phase == Boss.Phase.DORMANT \
			and boss.health == boss.max_health and not boss.visible and not hud.is_showing_boss() \
			and not boss.enraged and boss.strikes == 1 and player.global_position.x < 108 * T
		if not ok:
			return "FAIL: arena %d, boss phase %d, health %d, %s" % [arena.state, boss.phase, boss.health, where()]
		return "PASS" if _strikes().is_empty() and _bolts().is_empty() else "FAIL: %d strikes and %d bolts left behind" % [_strikes().size(), _bolts().size()]
	return ""


func _again(t: int) -> String:
	if t == 2:
		press(&"move_right")
	if arena.state == BossArena.State.FIGHT:
		var boss = arena.boss
		return "PASS" if boss.health == boss.max_health and not boss.enraged else "FAIL: health %d" % boss.health
	return "FAIL: arena state %d, %s" % [arena.state, where()] if t > 1500 else ""


# ---------------------------------------------------------------------------
# balance
# ---------------------------------------------------------------------------
## A bot with a perfect aim and a quick trigger finger, which dodges only by
## keeping its distance and hopping over bolts. It stays on the floor.
func _balance(t: int) -> String:
	var boss = arena.boss
	if t == 0:
		player.health = player.max_health
		player._invuln = 0.0
		s["start_health"] = player.health
		s["jump_until"] = -1
	if player.dying:
		return "FAIL: the bot lost after %.1f s, boss at %d/%d" % [t / 60.0, boss.health, boss.max_health]
	if boss.is_beaten():
		var taken: int = s["start_health"] - player.health
		print("      BALANCE: beat WEATHERVANE in %.1f s, taking %d of %d damage" % [t / 60.0, taken, player.max_health])
		return "PASS"
	if t > 60 * 120:
		return "FAIL: no result after two minutes, boss at %d" % boss.health
	var hero := player.global_position
	# Aim: the stick, pointed straight at its body.
	var target: Vector2 = boss.global_position + Vector2(0, -20)
	var aim := (target - (hero + Vector2(0, -14))).normalized()
	for a in [&"aim_left", &"aim_right", &"aim_up", &"aim_down"]:
		release(a)
	if aim.x > 0.0:
		press(&"aim_right", aim.x)
	else:
		press(&"aim_left", -aim.x)
	if aim.y > 0.0:
		press(&"aim_down", aim.y)
	else:
		press(&"aim_up", -aim.y)
	if t % 8 == 0:
		shoot_now()
	# Spacing: stay about 80 px to the side of it, away from any marker.
	var want_x: float = boss.global_position.x + (80.0 if hero.x >= boss.global_position.x else -80.0)
	if want_x > 133 * T or want_x < 109.5 * T:
		want_x = boss.global_position.x - signf(want_x - boss.global_position.x) * 80.0
	for strike in _strikes():
		if not strike.striking and absf(strike.global_position.x - hero.x) < 22.0:
			want_x = strike.global_position.x + (40.0 if hero.x >= strike.global_position.x else -40.0)
			if want_x > 133 * T or want_x < 109.5 * T:
				want_x = strike.global_position.x - signf(want_x - strike.global_position.x) * 40.0
	want_x = clampf(want_x, 109.5 * T, 133 * T)
	release(&"move_left")
	release(&"move_right")
	if absf(want_x - hero.x) > 6.0:
		press(&"move_right" if want_x > hero.x else &"move_left")
	# Hopping: jump a bolt that's closing in.
	for bolt in _bolts():
		var to: Vector2 = hero + Vector2(0, -12) - bolt.global_position
		if to.length() < 56.0 and bolt.velocity.dot(to) > 0.0 and player.is_on_floor():
			press(&"jump")
			s["jump_until"] = t + 14
			break
	if t >= s["jump_until"]:
		release(&"jump")
	return ""


func _beaten(t: int) -> String:
	var exit: Node2D = arena.get_node(^"Exit")
	var boss = arena.boss
	if t == 0:
		for a in [&"aim_left", &"aim_right", &"aim_up", &"aim_down"]:
			release(a)
		player._invuln = 9.0
		if not boss.is_beaten():
			hit(boss, 99)
		s["dying_from"] = boss.phase
	if t == 30 and exit.visible:
		return "FAIL: the exit showed during the explosions"
	if exit.visible and not s.has("walking"):
		s["walking"] = true
		if not _strikes().is_empty() or not _bolts().is_empty():
			return "FAIL: its lightning outlived it"
		place(exit.global_position + Vector2(-40.0, 0.0))
		press(&"move_right")
	if exit.get(&"finished"):
		return "PASS" if state.outcome_of(&"rooftops") != "" else "FAIL: no outcome recorded"
	return "FAIL: exit visible %s, %s" % [exit.visible, where()] if t > 600 else ""
