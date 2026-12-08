extends RouteTest
## The boss fights in the Power Plant: the mid-boss HIVE GUARD and the stage
## boss BULWARK. Walking in, the shutter, the intro and the filling bar, that
## each boss actually fights and stays in its room, damage and the slide cap,
## enraging, the win, the way on opening, and a fight called off by a death.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_bosses.gd

const F := 54

var mid: BossArena
var final: BossArena
var hud: Node


func level_path() -> String:
	return "res://levels/power_plant.tscn"


func build_segments() -> void:
	mid = node("MidBossArena")
	final = node("BossArena")
	hud = get_first_node_in_group(&"hud")
	segments.append(["bosses wait out of sight, and aren't respawned like enemies", _dormant])
	segments.append(["walking in shuts the door and starts the mid-boss intro", _mid_intro])
	segments.append(["the hero is held while its bar fills, then the fight starts", _mid_fill])
	segments.append(["the mid-boss stings and dives, and stays in its room", _mid_fights])
	segments.append(["shots hurt it; a slide only does a little", _damage])
	segments.append(["it shrugs off hits while it's still flashing", _guard])
	segments.append(["low on health, it gets meaner", _enrage])
	segments.append(["beaten, it explodes and the way out unlocks", _mid_beaten])
	segments.append(["and the hero can walk on", _walk_on])
	segments.append(["the boss room: two shutters and the fight starts", _boss_intro])
	segments.append(["Bulwark leaps, shoots and slams, and stays in its room", _boss_fights])
	segments.append(["dying mid-fight calls the fight off", _boss_reset])
	segments.append(["walking back in starts it again from the top", _boss_again])
	segments.append(["beating Bulwark reveals the exit, which ends the stage", _boss_beaten])


func _dormant(_t: int) -> String:
	var problems := []
	for arena in [mid, final]:
		var boss: Boss = arena.boss
		if boss == null:
			problems.append("%s has no boss" % arena.name)
			continue
		if boss.visible or boss.collision_layer != 0 or boss.get_contact_damage() != 0:
			problems.append("%s is out before the fight" % boss.name)
		if boss.take_damage(5):
			problems.append("%s can be hurt before the fight" % boss.name)
	var respawner: EnemyRespawner = level.get_node(^"EnemyRespawner")
	# setup() cleared the list; build it again to check what it notes.
	respawner.register_all(level)
	if respawner.spawns.any(func(sp) -> bool: return sp.instance is Boss):
		problems.append("the respawner noted a boss")
	respawner.spawns.clear()
	if final.get_node(^"Exit").visible:
		problems.append("the exit shows before the boss is beaten")
	return "PASS" if problems.is_empty() else "FAIL: " + ", ".join(problems)


func _mid_intro(t: int) -> String:
	match t:
		0: place(px(156, F))
		2: press(&"move_right")
	if mid.state == BossArena.State.INTRO:
		var door: ShutterDoor = mid.get_node(^"EntryDoor")
		var ok: bool = door.is_shut() and player.frozen and mid.boss.visible and hud.is_showing_boss()
		return "PASS" if ok else "FAIL: door shut %s, frozen %s, boss shown %s, bar %s" % [
			door.is_shut(), player.frozen, mid.boss.visible, hud.is_showing_boss()]
	return "FAIL: arena state %d, %s" % [mid.state, where()] if t > 600 else ""


func _mid_fill(t: int) -> String:
	if mid.state == BossArena.State.INTRO:
		if not player.frozen:
			return "FAIL: the hero could move during the intro"
		return "FAIL: the intro never ended" if t > 600 else ""
	var boss: Boss = mid.boss
	var music: AudioStreamPlayer = level.get_node(^"Music")
	var ok: bool = mid.state == BossArena.State.FIGHT and boss.is_fighting() and not player.frozen \
		and boss.displayed_health == boss.max_health and hud._boss_health == boss.max_health \
		and music.stream == mid.music and music.playing
	return "PASS" if ok else "FAIL: state %d, bar %d/%d, music %s" % [mid.state, hud._boss_health, boss.max_health, music.stream]


## Lets it fight a hero who can't be hurt, and watches what it does.
func _mid_fights(t: int) -> String:
	var boss = mid.boss
	player._invuln = 1.0
	if t == 0:
		s["seen"] = {}
		s["shots"] = 0
		s["out"] = 0
	s["seen"][boss.action] = true
	s["shots"] = maxi(s["shots"], _hostile_shots())
	if not mid.rect().has_point(boss.global_position):
		s["out"] += 1
	if t < 900:
		return ""
	var stung: bool = s["seen"].has(boss.Action.STING_TELL)
	var dived: bool = s["seen"].has(boss.Action.DIVE)
	var ok: bool = stung and dived and s["shots"] > 0 and s["out"] == 0
	return "PASS" if ok else "FAIL: stung %s, dived %s, shots %d, frames outside %d" % [stung, dived, s["shots"], s["out"]]


## Enemy fire in the air. A boss's shots are added beside it, in its arena.
func _hostile_shots() -> int:
	var n := 0
	for holder in [level, mid, final]:
		for child in holder.get_children():
			if child is Projectile and child.hostile:
				n += 1
	return n


## A hit, as if the last one had already worn off.
func hit(boss: Boss, amount: int, from: Node = null) -> void:
	boss._guard = 0.0
	boss.take_damage(amount, from)


func _damage(_t: int) -> String:
	var boss: Boss = mid.boss
	var before := boss.health
	hit(boss, 3)
	var shot := before - boss.health
	before = boss.health
	hit(boss, 6, player)
	var slid := before - boss.health
	var ok: bool = shot == 3 and slid == boss.slide_damage and hud._boss_health == boss.health
	return "PASS" if ok else "FAIL: shot took %d, slide took %d, bar %d vs %d" % [shot, slid, hud._boss_health, boss.health]


func _guard(t: int) -> String:
	var boss: Boss = mid.boss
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


func _enrage(_t: int) -> String:
	var boss = mid.boss
	hit(boss, boss.health - 4)
	return "PASS" if boss.enraged and boss.stings == 5 and boss.is_fighting() else "FAIL: health %d, enraged %s" % [boss.health, boss.enraged]


func _mid_beaten(t: int) -> String:
	var boss: Boss = mid.boss
	var door: ShutterDoor = mid.get_node(^"ExitDoor")
	if t == 0:
		player._invuln = 2.0
		hit(boss, 99)
		if boss.phase != Boss.Phase.DYING:
			return "FAIL: not dying after a fatal hit"
		if not door.locked:
			return "FAIL: the door unlocked before the explosions were done"
	if not door.locked:
		var music: AudioStreamPlayer = level.get_node(^"Music")
		var ok: bool = boss.phase == Boss.Phase.DEFEATED and not boss.visible and not hud.is_showing_boss() \
			and music.stream == level.music
		return "PASS" if ok else "FAIL: phase %d, bar up %s, music %s" % [boss.phase, hud.is_showing_boss(), music.stream]
	return "FAIL: the door stayed locked" if t > 400 else ""


func _walk_on(t: int) -> String:
	match t:
		0: place(px(208, F))
		2: press(&"move_right")
	if camera.current.name == "RoomD" and not camera.transitioning:
		return "PASS" if mid.get_node(^"ExitDoor").locked == false else "FAIL: relocked"
	return "FAIL: " + where() if t > 400 else ""


func _boss_intro(t: int) -> String:
	match t:
		0: place(px(266, F))
		2: press(&"move_right")
	if final.state == BossArena.State.FIGHT:
		var ok: bool = final.boss.is_fighting() and node("CorridorDoor").is_shut() and final.get_node(^"EntryDoor").is_shut()
		return "PASS" if ok else "FAIL: a door's open"
	return "FAIL: arena state %d, %s" % [final.state, where()] if t > 1500 else ""


func _boss_fights(t: int) -> String:
	var boss = final.boss
	player._invuln = 1.0
	if t == 0:
		s["seen"] = {}
		s["shots"] = 0
		s["out"] = 0
	s["seen"][boss.action] = true
	s["shots"] = maxi(s["shots"], _hostile_shots())
	if not final.rect().grow(4).has_point(boss.global_position):
		s["out"] += 1
	if t < 1200:
		return ""
	var leapt: bool = s["seen"].has(boss.Action.LEAP)
	var slammed: bool = s["seen"].has(boss.Action.SLAM)
	var ok: bool = leapt and slammed and s["shots"] > 0 and s["out"] == 0
	return "PASS" if ok else "FAIL: leapt %s, slammed %s, shots %d, frames outside %d" % [leapt, slammed, s["shots"], s["out"]]


func _boss_reset(t: int) -> String:
	var boss: Boss = final.boss
	if t == 0:
		hit(boss, 5)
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
		var ok: bool = final.state == BossArena.State.WAITING and boss.phase == Boss.Phase.DORMANT \
			and boss.health == boss.max_health and not boss.visible and not hud.is_showing_boss() \
			and player.global_position.x < 324 * 8
		return "PASS" if ok else "FAIL: arena %d, boss phase %d, health %d, %s" % [final.state, boss.phase, boss.health, where()]
	return ""


func _boss_again(t: int) -> String:
	if t == 2:
		press(&"move_right")
	if final.state == BossArena.State.FIGHT:
		return "PASS" if final.boss.health == final.boss.max_health else "FAIL: health %d" % final.boss.health
	return "FAIL: arena state %d, %s" % [final.state, where()] if t > 1500 else ""


func _boss_beaten(t: int) -> String:
	var exit: Node2D = final.get_node(^"Exit")
	if t == 0:
		player._invuln = 9.0
		hit(final.boss, 99)
	if t == 30 and exit.visible:
		return "FAIL: the exit showed during the explosions"
	if exit.visible and not s.has("walking"):
		s["walking"] = true
		place(exit.global_position + Vector2(-40.0, 0.0))
		press(&"move_right")
	if exit.get(&"finished"):
		return "PASS" if state.outcome_of(&"power_plant") != "" else "FAIL: no outcome recorded"
	return "FAIL: exit visible %s, %s" % [exit.visible, where()] if t > 600 else ""
