extends CanvasLayer
## Mega Man style health bar, top-left, fed by the Player's health_changed
## signal, plus the rescue readout on the right. Drawn with draw_rect rather
## than Control nodes so every unit lands on a whole pixel at 432x240.

const BAR_POS := Vector2(10, 14)
const BAR_WIDTH := 6
const UNIT_HEIGHT := 2
const BORDER := Color(0.06, 0.06, 0.12)
const EMPTY := Color(0.16, 0.16, 0.26)
const LIGHT := Color(0.85, 0.95, 1.0)
const DARK := Color(0.3, 0.75, 1.0)

const RESCUE_POS := Vector2(340, 20)
## The three outcomes, bottom-right, so you always know which way this run is going.
const OBJECTIVES_POS := Vector2(329, 150)
const PATH_HERO := Color(0.45, 0.8, 1.0)
const PATH_NEUTRAL := Color(0.95, 0.8, 0.35)
const PATH_DARK := Color(0.9, 0.42, 0.38)
## An outcome you can no longer reach.
const RULED_OUT := Color(0.38, 0.4, 0.5)
const SAVED_COLOUR := Color(0.45, 0.95, 0.55)
const LOST_COLOUR := Color(0.9, 0.4, 0.4)
const ALERT_COLOUR := Color(1.0, 0.55, 0.3)
## How long a "letter found" banner stays up.
const LETTER_BANNER_TIME := 3.0

var _health := 0
var _max_health := 1
var _saved := 0
var _total := 0
var _lost := 0
var _alert := 0
var _max_alert := 3
var _letters: Array[String] = []
var _upgrades: Array[String] = []
var _banner := ""
var _banner_timer := 0.0
var _tracker: Node
var _result := ""
var _player: Node
var _lives := 0
## The equipped weapon's bar, when it has one: [current, max, colour].
var _energy := 0
var _max_energy := 28
var _energy_colour := Color.WHITE
var _show_energy := false
## The boss being fought, whose bar sits beside yours, Mega Man style.
var _boss: Node
var _boss_health := 0
var _boss_max := 28
var _boss_colour := Color.WHITE

@onready var _canvas: Control = $Draw


func _ready() -> void:
	add_to_group(&"hud")
	_canvas.draw.connect(_draw_hud)
	Settings.changed.connect(_canvas.queue_redraw)
	# Deferred so the player, tracker and alert have all run _ready, whatever
	# the scene order.
	_hook_player.call_deferred()
	_hook_rescue.call_deferred()
	_hook_state.call_deferred()


func _process(delta: float) -> void:
	if _banner_timer <= 0.0:
		return
	_banner_timer -= delta
	if _banner_timer <= 0.0:
		_banner = ""
	_canvas.queue_redraw()


func _hook_state() -> void:
	var state := get_node_or_null(^"/root/GameState")
	if state == null:
		return
	state.upgrade_unlocked.connect(_on_upgrade_unlocked)
	state.progress_reset.connect(_on_progress_reset)
	state.letter_collected.connect(_on_letter_collected)
	state.lives_changed.connect(_on_lives_changed)
	_on_lives_changed(state.lives)
	_refresh_upgrades(state)


func _on_lives_changed(lives: int) -> void:
	_lives = lives
	_canvas.queue_redraw()


func _on_letter_collected(letter: String) -> void:
	_banner = "LETTER %s FOUND" % letter
	_banner_timer = LETTER_BANNER_TIME
	_canvas.queue_redraw()


func _on_upgrade_unlocked(upgrade: Upgrade) -> void:
	_banner = "%s EARNED" % upgrade.display_name.to_upper()
	_banner_timer = LETTER_BANNER_TIME
	_refresh_upgrades(get_node_or_null(^"/root/GameState"))


func _on_progress_reset() -> void:
	_banner = ""
	_refresh_upgrades(get_node_or_null(^"/root/GameState"))


func _refresh_upgrades(state: Node) -> void:
	_upgrades.clear()
	if state:
		for upgrade in state.unlocked_upgrades():
			_upgrades.append(upgrade.display_name)
		_letters = state.letters
	_canvas.queue_redraw()


func _hook_rescue() -> void:
	var tracker := get_tree().get_first_node_in_group(&"rescue_tracker")
	if tracker:
		_tracker = tracker
		tracker.changed.connect(_on_rescue_changed)
		tracker.survivor_rescued.connect(_on_survivor_rescued)
		_on_rescue_changed(tracker.saved, tracker.total, tracker.lost)
	var goal := get_tree().get_first_node_in_group(&"stage_goal")
	if goal:
		goal.stage_finished.connect(_on_stage_finished)
	var alert := get_tree().get_first_node_in_group(&"alert")
	if alert:
		alert.level_changed.connect(_on_alert_changed)
		_max_alert = alert.max_level
		_on_alert_changed(alert.level)


func _on_rescue_changed(saved: int, total: int, lost: int) -> void:
	_saved = saved
	_total = total
	_lost = lost
	_canvas.queue_redraw()


func _on_survivor_rescued(who: String) -> void:
	_banner = "%s IS SAFE" % who.to_upper()
	_banner_timer = LETTER_BANNER_TIME
	_canvas.queue_redraw()


func _on_stage_finished(_code: String, outcome_name: String) -> void:
	_result = outcome_name
	_canvas.queue_redraw()


func _on_alert_changed(level: int) -> void:
	_alert = level
	_canvas.queue_redraw()


func _hook_player() -> void:
	var player := get_tree().get_first_node_in_group(&"player")
	if player == null or not player.has_signal(&"health_changed"):
		push_warning("HUD: no player with a health_changed signal found.")
		return
	_player = player
	player.health_changed.connect(_on_health_changed)
	_on_health_changed(player.health, player.max_health)
	if player.has_signal(&"energy_changed"):
		player.energy_changed.connect(func(_i: int, _c: int, _m: int) -> void: _refresh_energy())
		player.weapon_changed.connect(func(_i: int) -> void: _refresh_energy())
		_refresh_energy()


func _on_health_changed(current: int, maximum: int) -> void:
	_health = current
	_max_health = maxi(maximum, 1)
	_canvas.queue_redraw()


## The equipped weapon's energy, or no bar at all for a free weapon.
func _refresh_energy() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var index: int = _player.weapon_index
	_show_energy = _player.weapon_uses_energy(index)
	if _show_energy:
		_energy = _player.energy_of(index)
		_max_energy = _player.max_energy
		_energy_colour = _player.weapons[index].bar_color
	_canvas.queue_redraw()


## A BossArena calls this as the boss drops in. Its bar fills as the boss's
## does, and stays up until hide_boss().
func show_boss(boss: Node) -> void:
	hide_boss()
	_boss = boss
	_boss_health = boss.get(&"displayed_health")
	_boss_max = boss.get(&"max_health")
	_boss_colour = boss.get(&"bar_color")
	boss.connect(&"bar_changed", _on_boss_bar)
	_canvas.queue_redraw()


func hide_boss() -> void:
	if _boss and is_instance_valid(_boss) and _boss.is_connected(&"bar_changed", _on_boss_bar):
		_boss.disconnect(&"bar_changed", _on_boss_bar)
	_boss = null
	_canvas.queue_redraw()


func is_showing_boss() -> bool:
	return _boss != null


func _on_boss_bar(current: int, maximum: int) -> void:
	_boss_health = current
	_boss_max = maximum
	_canvas.queue_redraw()


func _draw_hud() -> void:
	_draw_bar(BAR_POS, _health, _max_health, LIGHT, DARK)
	if _show_energy:
		_draw_bar(BAR_POS + Vector2(BAR_WIDTH + 3, 0), _energy, _max_energy,
			_energy_colour.lightened(0.4), _energy_colour)
	if _boss:
		_draw_bar(BAR_POS + Vector2((BAR_WIDTH + 3) * 2, 0), _boss_health, _boss_max,
			_boss_colour.lightened(0.45), _boss_colour)
	# Lives under the bars, as a small "x3".
	_canvas.draw_string(ThemeDB.fallback_font, BAR_POS + Vector2(-2, _max_health * UNIT_HEIGHT + 11),
		"x%d" % _lives, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, LIGHT)

	_draw_rescue()
	# The hero / neutral / dark panel is a debug readout now, off unless it's
	# switched on in the options. Never in a boss room: nobody to save there, and
	# it would hide the boss.
	if _boss == null and Settings.route_panel:
		_draw_objectives()
	_draw_upgrades()
	_draw_result()


## A Mega Man bar: units fill from the bottom up, alternating two shades.
func _draw_bar(pos: Vector2, current: int, maximum: int, light: Color, dark: Color) -> void:
	maximum = maxi(maximum, 1)
	var height := maximum * UNIT_HEIGHT + 2
	_canvas.draw_rect(Rect2(pos - Vector2(1, 1), Vector2(BAR_WIDTH + 2, height)), BORDER, true)
	for i in maximum:
		var y := pos.y + float((maximum - 1 - i) * UNIT_HEIGHT)
		var col := EMPTY
		if i < current:
			col = light if i % 2 == 0 else dark
		_canvas.draw_rect(Rect2(Vector2(pos.x, y), Vector2(BAR_WIDTH, UNIT_HEIGHT)), col, true)


## Rescue count, the letters found so far, and how far the villain's plan has
## got. Deliberately plain text for now -- a prototype readout, not final UI.
func _draw_rescue() -> void:
	if _total <= 0:
		return
	var font := ThemeDB.fallback_font
	var pos := RESCUE_POS
	_canvas.draw_string(font, pos, "SAVED %d/%d" % [_saved, _total],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 8, SAVED_COLOUR)
	if _lost > 0:
		pos.y += 10.0
		_canvas.draw_string(font, pos, "LOST %d" % _lost, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, LOST_COLOUR)
	if not _letters.is_empty():
		pos.y += 10.0
		_canvas.draw_string(font, pos, " ".join(_letters), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, LIGHT)

	# alert pips: the villain's head start
	pos.y += 10.0
	for i in _max_alert:
		var filled := i < _alert
		_canvas.draw_rect(Rect2(pos + Vector2(float(i) * 7.0, -4.0), Vector2(5.0, 4.0)),
			ALERT_COLOUR if filled else EMPTY, true)

	if _banner != "":
		_canvas.draw_string(font, Vector2(RESCUE_POS.x - 220.0, 20.0), _banner,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 8, SAVED_COLOUR)


## All three outcomes at once, with the one this run is currently heading for
## marked and anything already out of reach greyed out. A branch the player
## can't see coming is a lottery.
func _draw_objectives() -> void:
	if _tracker == null or _total <= 0:
		return
	var font := ThemeDB.fallback_font
	var pos := OBJECTIVES_POS
	_canvas.draw_rect(Rect2(pos, Vector2(94, 52)), Color(0.08, 0.09, 0.14, 0.85), true)
	_canvas.draw_rect(Rect2(pos, Vector2(94, 52)), BORDER, false, 1.0)
	_canvas.draw_string(font, pos + Vector2(6, 13), "THIS RUN", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, EMPTY)

	var here: int = _tracker.outcome()
	var rows := [
		["HERO", "%d/%d" % [_saved, _total], PATH_HERO, _tracker.hero_possible()],
		["NEUTRAL", "", PATH_NEUTRAL, _tracker.neutral_possible()],
		["DARK", "%d/%d" % [_lost, _tracker.deaths_for_dark()], PATH_DARK, _tracker.dark_possible()],
	]
	for i in rows.size():
		var row: Array = rows[i]
		var live: bool = row[3]
		var colour: Color = row[2] if live else RULED_OUT
		var y := pos.y + 25.0 + float(i) * 12.0
		_canvas.draw_rect(Rect2(pos.x + 6.0, y - 7.0, 3.0, 8.0), colour, true)
		_canvas.draw_string(font, Vector2(pos.x + 13.0, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, colour)
		if row[1] != "":
			_canvas.draw_string(font, Vector2(pos.x + 60.0, y), row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, colour)
		if i == here:
			_canvas.draw_string(font, Vector2(pos.x + 84.0, y), "<", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, LIGHT)


## The stage's verdict, once you've reached the exit.
func _draw_result() -> void:
	if _result == "":
		return
	var font := ThemeDB.fallback_font
	var colour := PATH_NEUTRAL
	if _result == "HERO":
		colour = PATH_HERO
	elif _result == "DARK":
		colour = PATH_DARK
	_canvas.draw_rect(Rect2(96, 96, 240, 46), Color(0.08, 0.09, 0.14, 0.92), true)
	_canvas.draw_rect(Rect2(96, 96, 240, 46), colour, false, 1.0)
	_canvas.draw_string(font, Vector2(112, 118), "STAGE CLEARED", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, LIGHT)
	_canvas.draw_string(font, Vector2(112, 133), "%s PATH   SAVED %d/%d   LOST %d" % [_result, _saved, _total, _lost],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 8, colour)


## What you've earned so far, bottom-left. A prototype readout -- a real one
## would use icons.
func _draw_upgrades() -> void:
	var font := ThemeDB.fallback_font
	for i in _upgrades.size():
		_canvas.draw_string(font, Vector2(10.0, 196.0 + float(i) * 9.0), _upgrades[i],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 7, LIGHT)
