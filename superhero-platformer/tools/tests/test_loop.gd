extends GameTest
## The Capcom gameplay loop and the level contract: what a stage builds for
## itself, lives and game over, enemies that come back, weapon energy, pickups
## and drops, the pause menu, and hazards.
##
##     godot --headless --fixed-fps 60 --path . --script tools/tests/test_loop.gd

var state: Node
var router: Node
var menu: Node
var walker: Node
var lives_before := 0
var shots_before := 0
var item: Node2D
var hazard: Node2D


func setup() -> void:
	state = root.get_node_or_null(^"GameState")
	router = root.get_node_or_null(^"SceneRouter")
	menu = level.get_node_or_null(^"PauseMenu")
	# Drops are checked on their own; everywhere else they'd only get in the way.
	for enemy in get_nodes_in_group(&"enemies"):
		enemy.drop_chance = 0.0


func step(f: int) -> bool:
	match f:
		# ---- the level contract --------------------------------------------
		2:
			var spawn: Node2D = level.get_node_or_null(^"PlayerSpawn")
			check("the level spawned the hero", player != null and player.is_in_group(&"player"))
			check("at its PlayerSpawn marker", spawn != null and player._spawn_point == spawn.position,
				"spawn=%s" % (player._spawn_point if player else Vector2.ZERO))
			check("with a room camera following them", camera != null and camera.get(&"target") == player)
			check("and a HUD", get_first_node_in_group(&"hud") != null)
			check("and a pause menu", menu != null)
			check("the tracker knows the stage", node("RescueTracker").stage_id == &"greybox")
			var respawner: Node = level.get_node_or_null(^"EnemyRespawner")
			check("every placed enemy is noted for respawning",
				respawner != null and respawner.spawns.size() == get_nodes_in_group(&"enemies").size(),
				"%d noted, %d enemies" % [respawner.spawns.size() if respawner else -1, get_nodes_in_group(&"enemies").size()])
			check("the hero starts with a full stock of lives", state.lives == state.START_LIVES)

		# ---- enemies come back once their spot has left the screen --------
		10:
			place(Vector2(1320.0, 432.0))
			walker = node("Walker1")
			walker.take_damage(99)
		12:
			check("the walker is dead", walker._dead)
		14:
			place(Vector2(100.0, 432.0))       # far away, back in room A
		18:
			check("it doesn't come back while you're away", not is_instance_valid(walker) or walker._dead)
			place(Vector2(1320.0, 432.0))
		22:
			var back: Node = node("Walker1")
			check("walking back in brings it back", back != null and is_instance_valid(back) and not back._dead,
				"%s" % back)
			check("at full health", back != null and back.health == back.max_health)
			# It has had a frame or two to start walking.
			check("where it started", back != null and back.position.distance_to(Vector2(1412, 432)) < 8.0,
				"%s" % (back.position if back else Vector2.ZERO))

		# ---- dying spends a life and resets the stage ----------------------
		30:
			node("Walker1").take_damage(99)
			lives_before = state.lives
		32:
			player.take_damage(999)
		34:
			check("a fatal hit starts the death", player.dying)
			# Skip to the end of the death animation.
			player._on_animated_sprite_animation_finished()
		36:
			check("dying spends a life", state.lives == lives_before - 1, "%d -> %d" % [lives_before, state.lives])
			check("and brings you back", not player.dying and player.health == player.max_health)
			check("at the checkpoint", player.global_position.is_equal_approx(player._spawn_point))
			var back: Node = node("Walker1")
			check("every enemy is reset", back != null and not back._dead)

		# ---- a pit costs a life too ---------------------------------------
		40:
			lives_before = state.lives
			player.fall_into_pit()
		42:
			check("falling in a pit spends a life", state.lives == lives_before - 1)
			check("and puts you back on your feet", not player.dying and player.anim_spr.visible)

		# ---- specials: Darkwing Duck canisters -----------------------------
		46:
			check("you start with the main gun only", player.weapons.size() == 1 and player.special_weapon() == null)
			check("and it never runs dry", not player.weapon_uses_energy(0))
			place(Vector2(1180.0, 432.0))           # on the bomb canister in room B
		49:
			check("a canister hands over its special", player.special_weapon() != null
				and player.special_weapon().id == &"bomb")
			check("and equips it", player.weapon_index == 1)
			check("with a full load of ammo", player.energy_of(1) == 28, "ammo=%d" % player.energy_of(1))
			check("GameState carries it to the next stage", state.special_weapon == &"bomb" and state.special_energy == 28)
			player.next_weapon()
			check("Q switches back to the main gun", player.weapon_index == 0)
			player.next_weapon()
			check("and to the special again", player.weapon_index == 1)

		# ---- weapon energy ------------------------------------------------
		50:
			place(Vector2(100.0, 432.0))
			check("the bomb has an energy bar", player.weapon_uses_energy(1) and player.energy_of(1) == 28)
			shoot_now()
		52:
			check("each bomb costs its energy", player.energy_of(1) == 26, "energy=%d" % player.energy_of(1))
			check("the HUD shows the bar", get_first_node_in_group(&"hud")._show_energy)
			player.energy[1] = 2                    # one bomb left
			for s in live_shots():
				s.queue_free()
		54:
			shots_before = live_shots().size()
			shoot_now()
		56:
			check("the last bomb still goes off",
				live_shots().size() == shots_before + 1 and player.energy_of(1) == 0,
				"shots %d -> %d, energy=%d" % [shots_before, live_shots().size(), player.energy_of(1)])
			check("then the main gun comes back out by itself", player.weapon_index == 0,
				"slot=%d" % player.weapon_index)
			player.next_weapon()
			check("Q skips a special with no ammo", player.weapon_index == 0)
			player.select_weapon(1)                 # as the pause menu can
			player.energy[1] = 1                    # less than a bomb costs
			for s in live_shots():
				s.queue_free()
		57:
			shots_before = live_shots().size()
			shoot_now()
			var shot := newest_shot()
			check("firing an empty special fires the main gun instead",
				live_shots().size() == shots_before + 1 and shot != null
				and shot.get_meta(&"weapon") == player.weapons[0] and player.weapon_index == 0,
				"shots %d -> %d, slot=%d" % [shots_before, live_shots().size(), player.weapon_index])
			check("and spends no special ammo", player.energy_of(1) == 1)
			player.restore_energy(10)
			check("energy capsules refill the special", player.energy_of(1) == 11, "energy=%d" % player.energy_of(1))
			player.select_weapon(0)
			player.restore_energy(5)
			check("even with the main gun out", player.energy_of(1) == 16, "bomb=%d" % player.energy_of(1))
			check("and GameState keeps count", state.special_energy == 16, "state=%d" % state.special_energy)
			player.respawn()
			check("ammo is scarce: losing a life doesn't refill it", player.energy_of(1) == 16)
			# the same canister again tops it up; a different one swaps it out
			player.give_special(load("res://src/weapons/bomb.tres"), 5)
			check("the same special's canister adds ammo", player.energy_of(1) == 21 and player.weapon_index == 0,
				"ammo=%d slot=%d" % [player.energy_of(1), player.weapon_index])
			player.give_special(load("res://src/weapons/ricochet.tres"), 28)
			check("a different special replaces the one you hold", player.weapons.size() == 2
				and player.special_weapon().id == &"ricochet" and player.energy_of(1) == 28)
			check("GameState follows the swap", state.special_weapon == &"ricochet")
			state.start_new_run()
			check("a new run starts without a special", state.special_weapon == &"")
			state.set_special(player.special_weapon(), player.energy_of(1))

		# ---- pickups ------------------------------------------------------
		60:
			player.health = 10
			var pickup: Pickup = load("res://src/items/pickup.tscn").instantiate()
			pickup.kind = Pickup.Kind.HEALTH_SMALL
			pickup.apply_to(player)
			check("a small capsule heals 2", player.health == 12, "hp=%d" % player.health)
			pickup.kind = Pickup.Kind.HEALTH_LARGE
			pickup.apply_to(player)
			check("a large one heals 10", player.health == 22, "hp=%d" % player.health)
			lives_before = state.lives
			pickup.kind = Pickup.Kind.EXTRA_LIFE
			pickup.apply_to(player)
			check("a 1-up adds a life", state.lives == lives_before + 1)
			pickup.kind = Pickup.Kind.TANK
			pickup.apply_to(player)
			check("a tank goes in your stock", state.tanks == 1, "tanks=%d" % state.tanks)
			pickup.free()
			# and one placed in the world, picked up by walking into it
			item = load("res://src/items/pickup.tscn").instantiate()
			item.kind = Pickup.Kind.HEALTH_LARGE
			item.position = player.global_position
			level.add_child(item)
		64:
			check("walking into a pickup takes it", not is_instance_valid(item))
			check("and it works", player.health == 28, "hp=%d" % player.health)
		# a drop falls to the floor, then times out
		66:
			item = Pickup.make_drop(Pickup.Kind.ENERGY_SMALL, Vector2(150.0, 380.0))
			item.lifetime = 1.0
			level.add_child(item)
		110:
			check("a drop falls to the floor", is_instance_valid(item) and absf(item.global_position.y - 432.0) < 1.0,
				"y=%.1f" % (item.global_position.y if is_instance_valid(item) else -1.0))
		140:
			check("and vanishes if you leave it", not is_instance_valid(item))
		# enemies drop things
		142:
			place(Vector2(1320.0, 432.0))
			var w: Node = node("Walker2")
			w.drop_chance = 1.0
			w.take_damage(99)
		145:
			check("a killed enemy can leave a drop", get_nodes_in_group(&"pickups").size() > 0)
			for p in get_nodes_in_group(&"pickups"):
				p.queue_free()

		# ---- the pause menu -------------------------------------------------
		150:
			place(Vector2(100.0, 432.0))
			check("Escape pauses", _action_has_key(&"pause", KEY_ESCAPE))
			check("P no longer does", not _action_has_key(&"pause", KEY_P))
			check("and there's no separate quit key any more", not InputMap.has_action(&"quit"))
			player.health = 5
			state.tanks = 1
			player.select_weapon(0)
			menu.open()
			check("pausing stops the game", paused)
			check("it lists both weapons, the tanks, options, the title and quit", menu.rows.size() == player.weapons.size() + 4
				and menu.rows[-3]["kind"] == "options" and menu.rows[-2]["kind"] == "title"
				and menu.rows[-1]["kind"] == "quit")
			menu.cursor = menu.rows.size() - 4
			menu.choose()
			check("a tank refills health", player.health == player.max_health, "hp=%d" % player.health)
			check("and is used up", state.tanks == 0)
			check("the menu stays open after a tank", menu.is_open and paused)
			check("a tank isn't wasted on full health", not menu.use_tank())
			# quitting asks twice; stop at the first ask, or the suite would quit
			menu.cursor = menu.rows.size() - 1
			menu.choose()
			check("QUIT GAME asks before it quits", menu.quit_armed and menu.is_open)
			menu.move_cursor(-1)
			check("moving away calls it off", not menu.quit_armed)
			menu.choose()
			check("so does TITLE SCREEN", menu.quit_armed and menu.is_open and not router.is_busy())
			menu.move_cursor(-1)
			menu.cursor = 1
			menu.choose()
			check("picking the special equips it", player.weapon_index == 1)
			check("and resumes", not menu.is_open and not paused)
			player.select_weapon(0)
			# a new stage's hero arrives carrying the same special
			var fresh: Node = load("res://src/player.tscn").instantiate()
			fresh.name = "FreshHero"
			level.add_child(fresh)
			check("the next stage hands the special back", fresh.special_weapon() != null
				and fresh.special_weapon().id == state.special_weapon and fresh.energy_of(1) == state.special_energy)
			level.remove_child(fresh)
			fresh.free()

		# ---- hazards --------------------------------------------------------
		160:
			hazard = load("res://src/level/hazard.tscn").instantiate()
			hazard.position = Vector2(80.0, 424.0)
			level.add_child(hazard)
			player._invuln = 1.0
			place(Vector2(96.0, 432.0))
		163:
			check("spikes don't kill you while you're still flashing", not player.dying)
			player._invuln = 0.0
		166:
			check("otherwise they kill outright", player.dying)
			player.respawn()
			hazard.position = Vector2(500.0, 420.0)    # over Dex, in the tunnel
			hazard.size = Vector2(32.0, 12.0)
		170:
			var dex: Node = civilian("Dex")
			check("a hazard kills civilians caught in it", dex.state == dex.State.LOST)
			check("and says so", dex.cause == dex.Cause.HAZARD)
			hazard.queue_free()
			# a cycling one is off part of the time
			var jet: Hazard = load("res://src/level/hazard.tscn").instantiate()
			jet.on_time = 1.0
			jet.off_time = 1.0
			jet.phase = 0.6
			level.add_child(jet)
			check("a cycling hazard starts where its phase says", not jet.active)
			jet.queue_free()

		# ---- game over -----------------------------------------------------
		180:
			state.lives = 0
			level.on_player_died(player)
			check("dying with no lives left goes to game over", router.is_busy())
		260:
			var over := root.get_children().any(func(n: Node) -> bool: return n.name == "GameOver")
			check("the game over screen is up", over)
			return true
	return false


func _action_has_key(action: StringName, key: Key) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and ((event as InputEventKey).physical_keycode == key or (event as InputEventKey).keycode == key):
			return true
	return false
