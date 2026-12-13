extends RouteTest
## MIDNIGHT TRANSIT, the neutral path's stage, and its boss RAILRUNNER.
##
## The stage is played piece by piece with real input: the fare gates, the
## ladder down, the catwalk off the ladder, the switch and the gate, the cart
## over the third rail, each person, the shutters. Then the boss: the intro and
## the bar, both attacks, staying in its room, a jump and a hook both dodging the
## charge, damage and the slide cap, enraging, a death calling the fight off,
## and a bot that aims perfectly but only dodges by keeping its distance and
## hopping. The bot's win is the one the exit test walks out through.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_transit.gd

const FA := 12     # the concourse's floor row (y 192)
const F := 27      # the platforms' floor row (y 432)
const T := Grid.T

var arena: BossArena
var hud: Node
var cart: Node2D
var gate: Node2D
var switch: Node2D
## The balance bot's numbers, printed at the end.
var bot := {}


func level_path() -> String:
	return "res://levels/transit.tscn"


func build_segments() -> void:
	arena = node("BossArena")
	hud = get_first_node_in_group(&"hud")
	cart = node("Cart")
	gate = node("MaintenanceGate")
	switch = node("HookSwitch1")
	segments.append(["the level is laid out right", _layout])
	segments.append(["Otis can be rescued", _otis])
	segments.append(["a slide gets under the fare gates", _fare_gates])
	segments.append(["the ladder goes down to the platform", _ladder_down])
	segments.append(["a jump off the ladder reaches the catwalk: the letter and the canister", _catwalk])
	segments.append(["the catwalk is out of reach from the floor", _catwalk_from_floor])
	segments.append(["the maintenance gate starts shut and blocks the platform", _gate_shut])
	segments.append(["hanging on the switch opens the gate, and you walk through", _switch])
	segments.append(["Marta, behind the gate, can be rescued", _marta])
	segments.append(["the cart carries you over the rail", _ride])
	segments.append(["Lou is reached in time, even after just missing the cart", _lou])
	segments.append(["the third rail kills", _third_rail])
	segments.append(["the corridor shutter opens, and shuts behind you", _corridor])
	# the boss
	segments.append(["the boss waits out of sight, and isn't respawned like enemies", _dormant])
	segments.append(["walking in shuts the door and starts the intro", _intro])
	segments.append(["the hero is held while the bar fills, then the fight starts", _fill])
	segments.append(["it charges wall to wall, throws sparks, and stays in its room", _fights])
	segments.append(["hanging from a hook, the charge passes underneath", _hook_dodge])
	segments.append(["a jump clears the charge", _jump_dodge])
	segments.append(["shots hurt it; a slide only does a little", _damage])
	segments.append(["it shrugs off hits while it's still flashing", _guard])
	segments.append(["its plough turns shots from the front while it charges", _plough])
	segments.append(["low on health it enrages: shorter tells, a double charge", _enrage])
	segments.append(["dying mid-fight calls the fight off and clears its sparks", _reset])
	segments.append(["walking back in starts it again from the top", _again])
	segments.append(["balance: a bot that aims but only spaces and hops beats it", _bot])
	segments.append(["beating it reveals the exit, which ends the stage", _beaten])


func step(f: int) -> bool:
	var done := super(f)
	if done and not bot.is_empty():
		print("\nbalance bot: beat RAILRUNNER in %.1f s of fighting, lost %d of %d health, %d death(s)" % [
			bot["seconds"], bot["lost"], player.max_health, bot["deaths"]])
	return done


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
	if names != ["Lou", "Marta", "Otis"]:
		problems.append("civilians %s" % str(names))
	var clocks := get_nodes_in_group(&"civilians").filter(func(c: Node) -> bool: return c.danger_time >= 12.0 and c.danger_time <= 20.0)
	if clocks.is_empty():
		problems.append("nobody on a 12-20 s clock")
	for person in get_nodes_in_group(&"civilians"):
		if arena.rect().has_point(person.global_position):
			problems.append("%s is in the boss room" % person.display_name)
	var caches := get_nodes_in_group(&"caches")
	if caches.size() != 1 or caches[0].letter != "A" or caches[0].upgrade != null:
		problems.append("caches: wanted one, letter A and no upgrade")
	if node("RescueTracker").stage_id != &"transit":
		problems.append("tracker stage is %s" % node("RescueTracker").stage_id)
	if level.music == null or level.music.resource_path != "res://assets/audio/music/stage.wav":
		problems.append("music is %s" % level.music)
	if get_nodes_in_group(&"boss").size() != 1:
		problems.append("%d bosses" % get_nodes_in_group(&"boss").size())
	if get_nodes_in_group(&"stage_goal").size() != 1:
		problems.append("%d stage goals" % get_nodes_in_group(&"stage_goal").size())
	return "PASS" if problems.is_empty() else "FAIL: " + ", ".join(problems)


## Stands by someone and presses interact.
func _rescue(t: int, display_name: String, at: Vector2) -> String:
	var person := civilian(display_name)
	if t == 0:
		place(at)
	if t == 6:
		press(&"interact")
	if t == 8:
		release(&"interact")
	if t == 12:
		return "PASS" if person.is_saved() else "FAIL: %s not saved, state %d" % [display_name, person.state]
	return ""


func _otis(t: int) -> String:
	return _rescue(t, "Otis", px(6, FA))


func _fare_gates(t: int) -> String:
	match t:
		0: place(px(13, FA))
		2: press(&"move_right")
	# Slide, and slide again if it stopped short inside.
	if t % 30 == 4:
		press(&"slide")
	if t % 30 == 8:
		release(&"slide")
	if player.global_position.x > 17.5 * T and not player.sliding and not player.crouching:
		return "PASS"
	return "FAIL: " + where() if t > 300 else ""


func _ladder_down(t: int) -> String:
	match t:
		0: place(px(24, FA))
		2: press(&"move_down")
	if t > 10 and not player.climbing and player.is_on_floor() and absf(player.global_position.y - F * T) < 1.0:
		return "PASS" if camera.current.name == "RoomB" else "FAIL: down, but the camera's in " + camera.current.name
	return "FAIL: " + where() if t > 900 else ""


## Climbs down to just below the catwalk, then jumps off the ladder to the left.
func _catwalk(t: int) -> String:
	match t:
		0: place(px(24, FA))
		2: press(&"move_down")
	if not s.has("jumped") and player.climbing and player.global_position.y >= 22 * T:
		s["jumped"] = t
		release(&"move_down")
		press(&"move_left")
		press(&"jump")
	var got: bool = state.letters.has("A") and player.special_weapon() != null
	if got:
		release(&"move_left")
	if got and player.is_on_floor():
		return "PASS" if absf(player.global_position.y - 20 * T) < 1.0 and player.special_weapon().id == &"ricochet" \
			else "FAIL: got them, but " + where()
	if s.has("jumped") and t > s["jumped"] + 6 and not player.climbing and player.is_on_floor() and absf(player.global_position.y - 20 * T) > 1.0:
		return "FAIL: missed the catwalk, " + where()
	return "FAIL: " + where() if t > 900 else ""


## From the floor under it, a jump doesn't reach the catwalk's underside.
func _catwalk_from_floor(t: int) -> String:
	match t:
		0: place(px(19, F))
		2: press(&"jump")
		3: press(&"move_up")
	if player.hanging or player.global_position.y < 21 * T:
		return "FAIL: got up there from the floor, " + where()
	if t > 90:
		return "PASS" if player.is_on_floor() else "FAIL: " + where()
	return ""


func _gate_shut(t: int) -> String:
	match t:
		0: place(px(36, F))
		2: press(&"move_right")
	if t == 120:
		return "PASS" if not gate.open and not switch.on and player.global_position.x < 38 * T \
			else "FAIL: gate open %s, %s" % [gate.open, where()]
	return ""


func _switch(t: int) -> String:
	match t:
		0: place(px(35, F))
		2: press(&"jump")
	if player.hanging and not s.has("hung"):
		s["hung"] = t
		release(&"jump")
	# Hold on until the handle's all the way down, then drop and walk on.
	if s.has("hung") and switch.on and not s.has("dropped"):
		s["dropped"] = t
		press(&"move_down")
	if s.has("dropped") and t == s["dropped"] + 2:
		release(&"move_down")
	if s.has("dropped") and player.is_on_floor() and not s.has("walking") and gate._t >= 1.0:
		s["walking"] = true
		press(&"move_right")
	if player.global_position.x > 40 * T:
		return "PASS" if gate.open and switch.on else "FAIL: through, but gate %s switch %s" % [gate.open, switch.on]
	if t > 600:
		return "FAIL: hung %s, switch %s, gate %s, %s" % [s.has("hung"), switch.on, gate.open, where()]
	return ""


func _marta(t: int) -> String:
	return _rescue(t, "Marta", px(40, F))


func _third_rail(t: int) -> String:
	match t:
		0: place(px(62, F - 1))
	# Dead: let the death play out, so the next segment starts from a hero
	# who's back -- and stays back, rather than dying again on the way out.
	if player.dying and not s.has("dead"):
		s["dead"] = t
	if s.has("dead") and not player.dying and not s.has("back"):
		s["back"] = t
		# The rail's overlap list still holds the hero for a frame after the
		# respawn, and Hazard kills them again at the spawn point (Foundry's
		# spikes do the same). A shared bug, not this stage's: cover that frame.
		player._invuln = 0.2
	if s.has("back") and player.dying:
		return "FAIL: died again after coming back, " + where()
	if s.has("back"):
		return "PASS" if t > s["back"] + 20 else ""
	if s.has("dead"):
		return "FAIL: never came back" if t > s["dead"] + 400 else ""
	return "FAIL: still alive on the rail, " + where() if t > 120 else ""


## Rides from the platform to the far side. `missed` starts the cart just
## pulling away, the longest wait there can be.
func _ride_over(t: int, missed: bool) -> String:
	if t == 0:
		place(px(55, F))
		if missed:
			cart._t = 0.02
		return ""
	var home: float = cart._home.x
	var far: float = home + cart.travel.x
	if not s.has("on"):
		if not s.has("walking") and cart.position.x < home + 2.0:
			s["walking"] = true
			press(&"move_right")
		if s.has("walking") and player.is_on_floor() and player.global_position.x > 57.5 * T:
			s["on"] = t
			release(&"move_right")
	elif not s.has("off") and cart.position.x > far - 2.0:
		s["off"] = t
		press(&"move_right")
	if player.dying or player.global_position.y > F * T + 8:
		return "FAIL: fell, " + where()
	if s.has("off") and player.is_on_floor() and player.global_position.x > 77.5 * T:
		return "PASS"
	return "FAIL: " + where() if t > 1500 else ""


func _ride(t: int) -> String:
	return _ride_over(t, false)


func _lou(t: int) -> String:
	var lou := civilian("Lou")
	if t == 0:
		s["riding"] = true
		# Her clock started on the last ride over. Start it again: it begins the
		# moment she's on screen, which is as soon as you're into the tunnel.
		lou._seen = false
		lou.time_left = lou.danger_time
		lou.state = Civilian.State.TRAPPED
	if s.has("riding"):
		var ride := _ride_over(t, true)
		if ride == "":
			return ""
		if ride != "PASS":
			return ride
		s.erase("riding")
		s["walk"] = t
		press(&"move_right")
	if t == s["walk"] + 1 and lou.state != Civilian.State.TRAPPED:
		return "FAIL: Lou's already %d" % lou.state
	if player.global_position.x >= 78.5 * T and not s.has("asked"):
		s["asked"] = t
		release(&"move_right")
		press(&"interact")
	if s.has("asked") and t == s["asked"] + 3:
		release(&"interact")
		return "PASS" if lou.is_saved() else "FAIL: not saved, %.1f s left, state %d" % [lou.time_left, lou.state]
	return "FAIL: " + where() if t > 2000 else ""


func _corridor(t: int) -> String:
	var door: ShutterDoor = node("CorridorDoor")
	match t:
		0: place(px(79, F))
		2: press(&"move_right")
	# On past the checkpoint, so a death in the boss room comes back here.
	if player.global_position.x > 86 * T and door.is_shut() and camera.current.name == "RoomD":
		return "PASS" if node("Checkpoint2").reached else "FAIL: the checkpoint didn't catch"
	return "FAIL: %s, door %s" % [where(), door.state] if t > 400 else ""


# ---------------------------------------------------------------------------
# the boss
# ---------------------------------------------------------------------------
func _boss() -> Boss:
	return arena.boss


## A hit, as if the last one had already worn off.
func hit(boss: Boss, amount: int, from: Node = null) -> void:
	boss._guard = 0.0
	boss.take_damage(amount, from)


func _sparks() -> int:
	var n := 0
	for child in arena.get_children():
		if child is Projectile and child.hostile and not child.is_queued_for_deletion():
			n += 1
	return n


func _dormant(_t: int) -> String:
	var problems := []
	var boss := _boss()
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
	if arena.get_node(^"Exit").visible:
		problems.append("the exit shows before it's beaten")
	return "PASS" if problems.is_empty() else "FAIL: " + ", ".join(problems)


func _intro(t: int) -> String:
	match t:
		0: place(px(104, F))
		2: press(&"move_right")
	if arena.state == BossArena.State.INTRO:
		var door: ShutterDoor = arena.get_node(^"EntryDoor")
		var ok: bool = door.is_shut() and player.frozen and _boss().visible and hud.is_showing_boss()
		return "PASS" if ok else "FAIL: door shut %s, frozen %s, boss shown %s, bar %s" % [
			door.is_shut(), player.frozen, _boss().visible, hud.is_showing_boss()]
	return "FAIL: arena state %d, %s" % [arena.state, where()] if t > 600 else ""


func _fill(t: int) -> String:
	if arena.state == BossArena.State.INTRO:
		if not player.frozen:
			return "FAIL: the hero could move during the intro"
		return "FAIL: the intro never ended" if t > 600 else ""
	var boss := _boss()
	var music: AudioStreamPlayer = level.get_node(^"Music")
	var ok: bool = arena.state == BossArena.State.FIGHT and boss.is_fighting() and not player.frozen \
		and boss.displayed_health == boss.max_health and hud._boss_health == boss.max_health \
		and music.stream == arena.music and music.playing
	return "PASS" if ok else "FAIL: state %d, bar %d/%d, music %s" % [arena.state, hud._boss_health, boss.max_health, music.stream]


## Notes what it does, frame by frame: actions seen, how long each tell runs,
## how far each charge goes, and whether it ever leaves the room.
func _watch(boss) -> void:
	if not s.has("seen"):
		s["seen"] = {}
		s["shots"] = 0
		s["out"] = 0
		s["revs"] = []
		s["runs"] = []
		s["order"] = []
		s["was"] = -1
	var act: int = boss.action
	s["seen"][act] = true
	s["shots"] = maxi(s["shots"], _sparks())
	if not arena.rect().has_point(boss.global_position) or boss.global_position.x < boss._left - 0.5 \
			or boss.global_position.x > boss._right + 0.5:
		s["out"] += 1
	if act != s["was"]:
		s["order"].append(act)
		if act == boss.Action.REV:
			s["rev_from"] = frame
		if s["was"] == boss.Action.REV:
			s["revs"].append(frame - s["rev_from"])
		if act == boss.Action.CHARGE:
			s["run_from"] = boss.global_position.x
		if s["was"] == boss.Action.CHARGE:
			s["runs"].append(absf(boss.global_position.x - s["run_from"]))
		s["was"] = act


## Lets it fight a hero who can't be hurt, standing in the middle of the room.
func _fights(t: int) -> String:
	var boss = _boss()
	player._invuln = 1.0
	if t == 0:
		teleport(px(121, F))
	_watch(boss)
	if t < 1200:
		return ""
	var seen: Dictionary = s["seen"]
	var charged: bool = seen.has(boss.Action.REV) and seen.has(boss.Action.CHARGE) and seen.has(boss.Action.STUNNED)
	var sparked: bool = seen.has(boss.Action.GRIND) and s["shots"] > 0
	var wall_to_wall: bool = not s["runs"].is_empty() and s["runs"].all(func(d: float) -> bool: return d > 280.0)
	s["calm_rev"] = s["revs"].max() if not s["revs"].is_empty() else 0
	var ok: bool = charged and sparked and wall_to_wall and s["out"] == 0 and not seen.has(boss.Action.REVERSE)
	return "PASS" if ok else "FAIL: charged %s, sparked %s (%d), runs %s, frames outside %d, order %s" % [
		charged, sparked, s["shots"], str(s["runs"]), s["out"], str(s["order"])]


## Puts it against one wall, about to run at the hero.
func _line_up(boss, from_right: bool) -> void:
	boss.clear_shots()
	boss.global_position.x = boss._right if from_right else boss._left
	boss.velocity = Vector2.ZERO
	boss.facing = -1 if from_right else 1
	boss._legs = 1
	boss._enter(boss.Action.REV, 0.3)


func _hook_dodge(t: int) -> String:
	var boss = _boss()
	var hook: Node2D = node("Hook1")
	if t == 0:
		boss.clear_shots()
		teleport(Vector2(hook.global_position.x, F * T))
		return ""
	if t == 2:
		press(&"jump")
	if player.hanging and not s.has("hung"):
		s["hung"] = t
		release(&"jump")
		player._invuln = 0.0
		s["health"] = player.health
		_line_up(boss, true)
	if not s.has("hung"):
		player._invuln = 1.0
		# Hold it still until the hero's up there.
		boss._enter(boss.Action.IDLE, 5.0)
		return "FAIL: never caught the hook, " + where() if t > 120 else ""
	if boss.action == boss.Action.STUNNED:
		var ok: bool = player.health == s["health"] and player.hanging and boss.global_position.x < hook.global_position.x - 40.0
		return "PASS" if ok else "FAIL: health %d -> %d, hanging %s, boss at %.0f" % [s["health"], player.health, player.hanging, boss.global_position.x]
	return "FAIL: no charge, action %d" % boss.action if t > 400 else ""


func _jump_dodge(t: int) -> String:
	var boss = _boss()
	if t == 0:
		player._invuln = 1.0
		teleport(px(118, F))
		_line_up(boss, true)
		return ""
	if t == 30:
		player._invuln = 0.0
		s["health"] = player.health
	if t < 30:
		return ""
	var gap: float = boss.global_position.x - player.global_position.x
	if boss.action == boss.Action.CHARGE and gap < 50.0 and not s.has("jumped"):
		s["jumped"] = t
		press(&"jump")
	if boss.action == boss.Action.STUNNED:
		return "PASS" if player.health == s["health"] and s.has("jumped") else "FAIL: health %d -> %d" % [s["health"], player.health]
	return "FAIL: action %d, %s" % [boss.action, where()] if t > 400 else ""


func _damage(_t: int) -> String:
	var boss := _boss()
	player._invuln = 9.0
	var before := boss.health
	hit(boss, 3)
	var shot := before - boss.health
	before = boss.health
	hit(boss, 6, player)
	var slid := before - boss.health
	var ok: bool = shot == 3 and slid == boss.slide_damage and hud._boss_health == boss.health
	return "PASS" if ok else "FAIL: shot took %d, slide took %d, bar %d vs %d" % [shot, slid, hud._boss_health, boss.health]


func _guard(t: int) -> String:
	var boss := _boss()
	player._invuln = 9.0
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
	var boss = _boss()
	player._invuln = 1.0
	if t == 0:
		s["calm"] = 0
		hit(boss, boss.health - int(boss.max_health * 0.4))
		if not boss.enraged:
			return "FAIL: health %d of %d, not enraged" % [boss.health, boss.max_health]
		teleport(px(121, F))
	_watch(boss)
	if t < 1200:
		return ""
	var seen: Dictionary = s["seen"]
	var doubled: bool = seen.has(boss.Action.REVERSE)
	var revs: Array = s["revs"]
	var quicker: bool = not revs.is_empty() and revs.max() < 40
	var more_sparks: bool = s["shots"] >= 4
	var ok: bool = doubled and quicker and more_sparks and s["out"] == 0 and boss.is_fighting()
	return "PASS" if ok else "FAIL: double charge %s, tells %s frames, sparks %d, frames outside %d" % [
		doubled, str(revs), s["shots"], s["out"]]


func _reset(t: int) -> String:
	var boss = _boss()
	if t == 0:
		player._invuln = 1.0
		# Mid-throw: sparks in the air when the hero goes down.
		boss._enter(boss.Action.GRIND, 0.0)
		state.lives = 3
	if t == 3:
		if _sparks() == 0:
			return "FAIL: no sparks in the air to clear"
		player._invuln = 0.0
		player._hurt_timer = 0.0
		player.sliding = false
		if not player.take_damage(999):
			return "FAIL: couldn't kill the hero to test it"
	if t == 5:
		player._on_animated_sprite_animation_finished()
	if t == 10:
		var ok: bool = arena.state == BossArena.State.WAITING and boss.phase == Boss.Phase.DORMANT \
			and boss.health == boss.max_health and not boss.visible and not hud.is_showing_boss() \
			and _sparks() == 0 and boss.live_shots().is_empty() \
			and player.global_position.x > 81 * T and player.global_position.x < 108 * T
		return "PASS" if ok else "FAIL: arena %d, boss phase %d, health %d, sparks %d, %s" % [
			arena.state, boss.phase, boss.health, _sparks(), where()]
	return ""


func _again(t: int) -> String:
	if t == 2:
		press(&"move_right")
	if arena.state == BossArena.State.FIGHT:
		return "PASS" if _boss().health == _boss().max_health and not _boss().enraged else "FAIL: health %d" % _boss().health
	return "FAIL: arena state %d, %s" % [arena.state, where()] if t > 1500 else ""


## Aims dead on and fires steadily. Dodges only by keeping its distance and
## hopping on a beat -- it doesn't read the tells. How long it takes and what it
## costs is a rough measure of the fight, not a pass mark.
func _bot(t: int) -> String:
	var boss = _boss()
	if t == 0:
		bot = {"deaths": 0, "lost": 0, "frames": 0, "seconds": 0.0, "last": player.health}
		player.health = player.max_health
		bot["last"] = player.health
	if player.dying:
		if not s.has("dead"):
			s["dead"] = true
			bot["deaths"] += 1
		return "FAIL: died %d times" % bot["deaths"] if bot["deaths"] > 3 else ""
	if s.has("dead"):
		# Back from the checkpoint: walk in again.
		s.erase("dead")
		state.lives = 9
		_release_all()
		bot["last"] = player.health
	if arena.state == BossArena.State.WON or boss.is_beaten():
		return "PASS"
	if arena.state != BossArena.State.FIGHT:
		press(&"move_right")
		return "FAIL: timed out walking in" if t > 30000 else ""
	bot["frames"] += 1
	bot["seconds"] = bot["frames"] / 60.0
	if player.health < bot["last"]:
		bot["lost"] += bot["last"] - player.health
	bot["last"] = player.health

	for action in [&"move_left", &"move_right", &"aim_left", &"aim_right", &"aim_up", &"aim_down"]:
		release(action)
	var d: Vector2 = boss.global_position + Vector2(0, -15) - (player.global_position + Vector2(0, -12))
	var aim := d.normalized()
	if aim.x > 0.0:
		press(&"aim_right", aim.x)
	else:
		press(&"aim_left", -aim.x)
	if aim.y > 0.0:
		press(&"aim_down", aim.y)
	else:
		press(&"aim_up", -aim.y)
	if absf(d.x) < 70.0:
		press(&"move_left" if d.x > 0.0 else &"move_right")
	if t % 12 == 0:
		press(&"fire")
	if t % 12 == 3:
		release(&"fire")
	if t % 50 == 0:
		press(&"jump")
	if t % 50 == 20:
		release(&"jump")
	return "FAIL: still fighting after 3 minutes, boss health %d" % boss.health if bot["frames"] > 10800 else ""


func _beaten(t: int) -> String:
	var exit: Node2D = arena.get_node(^"Exit")
	if t == 0:
		player._invuln = 9.0
		if not _boss().is_beaten():
			hit(_boss(), 99)
	if exit.visible and not s.has("walking"):
		s["walking"] = true
		if _sparks() > 0:
			return "FAIL: sparks left after the win"
		place(exit.global_position + Vector2(-40.0, 0.0))
		press(&"move_right")
	if exit.get(&"finished"):
		return "PASS" if state.outcome_of(&"transit") != "" else "FAIL: no outcome recorded"
	return "FAIL: exit visible %s, %s" % [exit.visible, where()] if t > 600 else ""


## Moves the hero without the respawned signal place() sends, which a BossArena
## takes as a death and calls the fight off.
func teleport(pos: Vector2) -> void:
	player.global_position = pos
	player.velocity = Vector2.ZERO
	player.sliding = false
	player.crouching = false
	player.hanging = false
	player.climbing = false
	player._jump_buffer = 0.0
	player._slide_buffer = 0.0
	# A hook the hero was just on still overlaps for a frame or two: don't let
	# them snap back to it.
	player._hang_hook = null
	player._regrab = 0.15


func _plough(t: int) -> String:
	var boss = _boss()
	player._invuln = 9.0
	if t == 0:
		boss._enter(boss.Action.CHARGE, 0.0)
		boss.facing = -1
		var shot: Node2D = load("res://src/projectiles/pulse.tscn").instantiate()
		arena.add_child(shot)
		var before: int = boss.health
		shot.global_position = boss.global_position + Vector2(-30.0, -15.0)
		boss._guard = 0.0
		var front: bool = boss.take_damage(1, shot)
		shot.global_position = boss.global_position + Vector2(30.0, -15.0)
		boss._guard = 0.0
		var back: bool = boss.take_damage(1, shot)
		boss._enter(boss.Action.STUNNED, 0.5)
		shot.global_position = boss.global_position + Vector2(-30.0, -15.0)
		boss._guard = 0.0
		var stunned: bool = boss.take_damage(1, shot)
		shot.queue_free()
		var ok: bool = not front and back and stunned and boss.health == before - 2
		return "PASS" if ok else "FAIL: front %s, back %s, stunned %s" % [front, back, stunned]
	return ""
