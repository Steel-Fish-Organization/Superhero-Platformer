extends RouteTest
## HIVE GUARD, the Foundry's boss: walking in, the shutter, the intro and the
## filling bar, that it stings and dives and stays in its room, damage and the
## slide cap, the hit guard, enraging, and the win revealing the stage's exit.
## (A fight called off by a death is in test_bosses, against Bulwark.)
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_hive_guard.gd

const FC := 12

var arena: BossArena
var hud: Node


func level_path() -> String:
	return "res://levels/foundry.tscn"


func build_segments() -> void:
	arena = node("BossArena")
	hud = get_first_node_in_group(&"hud")
	segments.append(["it waits out of sight, with the exit hidden", _dormant])
	segments.append(["walking in shuts the door and starts the intro", _intro])
	segments.append(["the hero is held while its bar fills, then the fight starts", _fill])
	segments.append(["it stings and dives, and stays in its room", _fights])
	segments.append(["left off to one side by a dive, it flies back to its post", _strays])
	segments.append(["shots hurt it; a slide only does a little", _damage])
	segments.append(["it shrugs off hits while it's still flashing", _guard])
	segments.append(["low on health, it gets meaner", _enrage])
	segments.append(["beaten, it reveals the exit, which ends the stage", _beaten])


func _dormant(_t: int) -> String:
	var boss: Boss = arena.boss
	if boss == null:
		return "FAIL: no boss in the arena"
	if boss.visible or boss.collision_layer != 0 or boss.take_damage(5):
		return "FAIL: it's out before the fight"
	if arena.get_node(^"Exit").visible:
		return "FAIL: the exit shows before the boss is beaten"
	if get_nodes_in_group(&"stage_goal").size() != 1:
		return "FAIL: %d exits, wanted only the arena's" % get_nodes_in_group(&"stage_goal").size()
	return "PASS"


func _intro(t: int) -> String:
	match t:
		0: place(px(105, FC))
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
		return "FAIL: the intro never ended" if t > 600 else ""
	var boss: Boss = arena.boss
	var music: AudioStreamPlayer = level.get_node(^"Music")
	var ok: bool = arena.state == BossArena.State.FIGHT and boss.is_fighting() and not player.frozen \
		and boss.displayed_health == boss.max_health and hud._boss_health == boss.max_health \
		and music.stream == arena.music and music.playing
	return "PASS" if ok else "FAIL: state %d, bar %d/%d, music %s" % [arena.state, hud._boss_health, boss.max_health, music.stream]


## Lets it fight a hero who can't be hurt, and watches what it does.
func _fights(t: int) -> String:
	var boss = arena.boss
	player._invuln = 1.0
	if t == 0:
		s["seen"] = {}
		s["shots"] = 0
		s["out"] = 0
	s["seen"][boss.action] = true
	s["shots"] = maxi(s["shots"], _hostile_shots())
	if not arena.rect().has_point(boss.global_position):
		s["out"] += 1
	if t < 900:
		return ""
	var stung: bool = s["seen"].has(boss.Action.STING_TELL)
	var dived: bool = s["seen"].has(boss.Action.DIVE)
	var ok: bool = stung and dived and s["shots"] > 0 and s["out"] == 0
	return "PASS" if ok else "FAIL: stung %s, dived %s, shots %d, frames outside %d" % [stung, dived, s["shots"], s["out"]]


## The old bug: a dive at a hero jumping high on the right ended above its
## patrol height, the climb stopped there, and patrolling from outside its band
## flipped direction every frame -- pinned to the right wall for good. Both
## ways in: patrolling from out there, and climbing from up there.
func _strays(t: int) -> String:
	var boss = arena.boss
	player._invuln = 1.0
	var out_right: Vector2 = boss.home + Vector2(boss.patrol_width + 60.0, -12.0)
	if t == 0:
		boss.position = out_right
		boss._enter(boss.Action.PATROL, 99.0)
	if t == 150:
		if absf(boss.position.x - boss.home.x) > boss.patrol_width + 1.0:
			return "FAIL: patrolling from outside its band, it stayed %.0f px out" % (boss.position.x - boss.home.x)
		boss.position = out_right
		boss._enter(boss.Action.CLIMB, boss.climb_time)
	if t > 150 and boss.action != boss.Action.CLIMB:
		var off: float = boss.position.distance_to(boss.home)
		return "PASS" if off < 8.0 else "FAIL: the climb ended %.0f px from home" % off
	return "FAIL: the climb never ended" if t > 600 else ""


## Enemy fire in the air. A boss's shots are added beside it, in its arena.
func _hostile_shots() -> int:
	var n := 0
	for holder in [level, arena]:
		for child in holder.get_children():
			if child is Projectile and child.hostile:
				n += 1
	return n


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
	var ok: bool = shot == 3 and slid == boss.slide_damage and hud._boss_health == boss.health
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


func _enrage(_t: int) -> String:
	var boss = arena.boss
	hit(boss, boss.health - 4)
	return "PASS" if boss.enraged and boss.stings == 5 and boss.is_fighting() else "FAIL: health %d, enraged %s" % [boss.health, boss.enraged]


func _beaten(t: int) -> String:
	var exit: Node2D = arena.get_node(^"Exit")
	if t == 0:
		player._invuln = 9.0
		hit(arena.boss, 99)
		if arena.boss.phase != Boss.Phase.DYING:
			return "FAIL: not dying after a fatal hit"
	if t == 30 and exit.visible:
		return "FAIL: the exit showed during the explosions"
	if exit.visible and not s.has("walking"):
		s["walking"] = true
		var music: AudioStreamPlayer = level.get_node(^"Music")
		if hud.is_showing_boss() or (music.playing and music.stream == arena.music):
			return "FAIL: the bar or the boss music outlasted the boss"
		place(exit.global_position + Vector2(-40.0, 0.0))
		press(&"move_right")
	if exit.get(&"finished"):
		return "PASS" if state.outcome_of(&"foundry") != "" else "FAIL: no outcome recorded"
	return "FAIL: exit visible %s, %s" % [exit.visible, where()] if t > 600 else ""
