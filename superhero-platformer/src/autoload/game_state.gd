extends Node
## What survives leaving a stage: who you rescued, the letters they carried, and
## the upgrades those earned you. Autoloaded as `GameState`.
##
## Saved as plain JSON in `user://` so it's easy to read while developing. On
## Windows that's %APPDATA%/Godot/app_userdata/Superhero Platformer/progress.json.
##
## Replaying a stage can only ever improve your record -- a worse run doesn't
## take anything away, so going back for someone you missed is never a risk.

signal rescues_changed(stage_id: StringName)
## A stage was finished and counted as hero, neutral or dark.
signal stage_finished(stage_id: StringName, code: String)
signal upgrade_unlocked(upgrade: Upgrade)
signal word_completed(word: String)
## Progress was wiped -- anything holding earned state should rebuild from here.
signal progress_reset
## A letter of the word was picked up for the first time.
signal letter_collected(letter: String)
## Lives or energy tanks changed.
signal lives_changed(lives: int)
signal tanks_changed(tanks: int)

const DEFAULT_SAVE_PATH := "user://progress.json"
const SAVE_VERSION := 1
## Where progress is written. A var rather than a const so tests (and, later, a
## file-select screen) can point it somewhere else.
var save_path := DEFAULT_SAVE_PATH
## The letters hidden across the stages, one each, spell this.
const WORD := "GUARDIAN"
## The upgrade handed over when the word is complete, if it exists.
const WORD_REWARD_ID := &"word_reward"

const UPGRADE_DIR := "res://src/rescue/upgrades"
## The shape of the game: which stage follows which, per outcome. The prototype
## is two stages a run; the full game is four. Switching is this one line.
const FULL_GRAPH_PATH := "res://src/core/stage_graph.tres"
const PROTOTYPE_GRAPH_PATH := "res://src/core/prototype_graph.tres"
const GRAPH_PATH := PROTOTYPE_GRAPH_PATH

## stage_id -> {"saved": int, "total": int, "lost": int}
var stages: Dictionary = {}
## Letters collected so far, in the order they were found.
var letters: Array[String] = []
## stage_id -> "H" / "N" / "D", the way that stage was LAST finished. The latest
## run owns the branch, unlike `stages` below, which keeps your best rescue
## count: a player who first cleared a stage as a hero has to be able to go back
## and take the dark route afterwards.
var outcomes: Dictionary = {}
## How each stage of this run was finished, in order: ["H", "N"]. The ending
## reads this -- see ending_code().
var path_history: Array[String] = []
## The stage behind each entry of `path_history`. Finishing one of them a second
## time rewinds the run to there, so a replay never counts as an extra stage.
var path_stages: Array[StringName] = []
## A run is under way, so the title screen can offer CONTINUE. Where it stands
## follows from `path_stages`; see resume_stage().
var run_active := false
## The endings reached so far, "H" and "D". Permanent, like upgrades.
var endings_seen: Array[String] = []
## How the stage you're in now was reached: the outcome of the stage before it.
## Levels read this to decide which population to spawn. Empty on the first
## stage of a run, or when a level is played on its own.
var arrived_as := ""
## Upgrade ids earned. The resources themselves live in `library`.
var unlocked: Array[StringName] = []
## id -> Upgrade, every upgrade resource on disk.
var library: Dictionary = {}
## The stage graph, loaded once at startup.
var graph: StageGraph
## The stage being played, for reloads and for the next lookup.
var current_stage_id: StringName = &""

## Tries left before game over. Not saved: a fresh session, or a continue,
## starts you back on START_LIVES, as on the NES.
const START_LIVES := 3
const MAX_LIVES := 9
var lives := START_LIVES
## Energy tanks carried: each refills the health bar from the pause menu. Kept
## in the save file, like the upgrades.
const MAX_TANKS := 4
var tanks := 0
## The special weapon carried, Darkwing Duck style: one at a time, found in
## canisters, with limited ammo. It follows you from stage to stage and through
## deaths, but not into a new run, and isn't saved -- like lives, it belongs to
## the session. Empty when you only have the main gun.
var special_weapon: StringName = &""
var special_energy := 0
## id -> Weapon, every weapon .tres on disk with an id.
var weapon_library: Dictionary = {}
const WEAPON_DIR := "res://src/weapons"

## Write the save file whenever something worth keeping changes. The test
## suites turn this off so they never touch a real save.
var autosave := true


func _ready() -> void:
	_load_library()
	_load_weapons()
	graph = load(GRAPH_PATH) as StageGraph
	if graph == null:
		push_warning("GameState: no stage graph at %s; stages won't link up." % GRAPH_PATH)
	load_game()


## Dev keys, debug builds only, so they can't reach a player:
##   F1  grant every upgrade        F2  wipe progress
##   F3  save now                   F4  list what you have in the console
##   F6 / F7 / F8  replay this stage as if you'd arrived on the hero / neutral /
##                 dark path, which is how you see M3's populations without
##                 playing a whole run to get here
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	# Escape is the pause button now; quitting lives in the pause menu.
	match (event as InputEventKey).keycode:
		KEY_F1:
			grant_all()
			print("[GameState] granted every upgrade: ", unlocked)
		KEY_F2:
			reset(true)
			print("[GameState] progress wiped")
		KEY_F3:
			print("[GameState] saved: ", save_game(), " -> ", save_path)
		KEY_F4:
			print("[GameState] upgrades=", unlocked, " letters=", word_progress(),
				" stages=", stages, " arrived_as='", arrived_as, "'")
		KEY_F6:
			_replay_as("H")
		KEY_F7:
			_replay_as("N")
		KEY_F8:
			_replay_as("D")


## Reloads the stage you're in as though you'd walked in off that path.
func _replay_as(code: String) -> void:
	arrived_as = code
	var router := get_node_or_null(^"/root/SceneRouter")
	var stage := current_stage_id if current_stage_id != &"" else (graph.first_stage if graph else &"")
	print("[GameState] replaying %s as a %s arrival" % [stage, code])
	if router and stage != &"":
		router.goto_stage(stage)


func _load_weapons() -> void:
	var dir := DirAccess.open(WEAPON_DIR)
	if dir == null:
		return
	for file in dir.get_files():
		var name := file.trim_suffix(".remap")
		if not name.ends_with(".tres"):
			continue
		var weapon := load("%s/%s" % [WEAPON_DIR, name]) as Weapon
		if weapon and weapon.id != &"":
			weapon_library[weapon.id] = weapon


## The special weapon being carried, or null.
func special() -> Weapon:
	return weapon_library.get(special_weapon) if special_weapon != &"" else null


## Remembers what the hero is carrying, so the next stage hands it back.
func set_special(weapon: Weapon, energy: int) -> void:
	special_weapon = weapon.id if weapon else &""
	special_energy = energy if weapon else 0
	if weapon and weapon.id != &"" and not weapon_library.has(weapon.id):
		weapon_library[weapon.id] = weapon


## Every upgrade on disk at once, for testing.
func grant_all() -> void:
	for id in library:
		unlock(library[id])


func _load_library() -> void:
	var dir := DirAccess.open(UPGRADE_DIR)
	if dir == null:
		push_warning("GameState: no upgrade folder at %s" % UPGRADE_DIR)
		return
	for file in dir.get_files():
		# Exported projects serve .tres as .remap, so strip that first.
		var name := file.trim_suffix(".remap")
		if not name.ends_with(".tres"):
			continue
		var upgrade := load("%s/%s" % [UPGRADE_DIR, name]) as Upgrade
		if upgrade and upgrade.id != &"":
			library[upgrade.id] = upgrade


# ---------------------------------------------------------------------------
# rescues
# ---------------------------------------------------------------------------
## Records how a stage went. Only improvements are kept.
func record_stage(stage_id: StringName, saved: int, total: int, lost: int) -> void:
	var best: Dictionary = stages.get(stage_id, {"saved": 0, "total": 0, "lost": 0})
	stages[stage_id] = {
		"saved": maxi(int(best["saved"]), saved),
		"total": maxi(int(best["total"]), total),
		"lost": lost if saved >= int(best["saved"]) else int(best["lost"]),
	}
	rescues_changed.emit(stage_id)


func stage_record(stage_id: StringName) -> Dictionary:
	return stages.get(stage_id, {"saved": 0, "total": 0, "lost": 0})


## Settles how a stage was finished. Always overwrites: the most recent run is
## the one the stage graph follows.
func record_outcome(stage_id: StringName, code: String) -> void:
	outcomes[stage_id] = code
	# A level that isn't in the graph (a test room) is no part of the run.
	if graph == null or graph.has_stage(stage_id):
		var again := path_stages.find(stage_id)
		if again >= 0:
			path_stages.resize(again)
			path_history.resize(again)
		path_stages.append(stage_id)
		path_history.append(code)
		run_active = true
	# Whatever you did here is how you'll arrive wherever you go next.
	arrived_as = code
	stage_finished.emit(stage_id, code)
	_autosave()


## "H", "N", "D", or "" for a stage that has never been finished.
func outcome_of(stage_id: StringName) -> String:
	return outcomes.get(stage_id, "")


## Where an outcome leads. Empty when the run ends here.
func next_stage_after(stage_id: StringName, code: String) -> StringName:
	return graph.next_stage(stage_id, code) if graph else &""


## Everyone saved, across every stage played so far.
func total_saved() -> int:
	var sum := 0
	for record in stages.values():
		sum += int(record["saved"])
	return sum


func collect_letter(letter: String) -> void:
	if letter == "" or letters.has(letter):
		return
	letters.append(letter)
	letter_collected.emit(letter)
	_autosave()
	if is_word_complete():
		word_completed.emit(WORD)
		if library.has(WORD_REWARD_ID):
			unlock(library[WORD_REWARD_ID])


## The word so far, with blanks for what's still missing: "G_A___A_".
func word_progress() -> String:
	var out := ""
	for i in WORD.length():
		var letter := WORD[i]
		out += letter if letters.has(letter) else "_"
	return out


func is_word_complete() -> bool:
	for i in WORD.length():
		if not letters.has(WORD[i]):
			return false
	return true


# ---------------------------------------------------------------------------
# upgrades
# ---------------------------------------------------------------------------
## Returns false if it was already earned, so callers can skip the fanfare.
func unlock(upgrade: Upgrade) -> bool:
	if upgrade == null or upgrade.id == &"" or unlocked.has(upgrade.id):
		return false
	unlocked.append(upgrade.id)
	library[upgrade.id] = upgrade
	upgrade_unlocked.emit(upgrade)
	_autosave()
	return true


func has_upgrade(id: StringName) -> bool:
	return unlocked.has(id)


## The earned upgrades, in the order they were earned.
func unlocked_upgrades() -> Array[Upgrade]:
	var out: Array[Upgrade] = []
	for id in unlocked:
		if library.has(id):
			out.append(library[id])
	return out


# ---------------------------------------------------------------------------
# lives and tanks
# ---------------------------------------------------------------------------
## Spends a life. False when there was none left to spend: game over.
func lose_life() -> bool:
	if lives <= 0:
		return false
	lives -= 1
	lives_changed.emit(lives)
	return true


## A 1-up. False when already at the cap.
func add_life() -> bool:
	if lives >= MAX_LIVES:
		return false
	lives += 1
	lives_changed.emit(lives)
	return true


## Back to a full stock, for a continue or a new session.
func refill_lives() -> void:
	lives = START_LIVES
	lives_changed.emit(lives)


func add_tank() -> bool:
	if tanks >= MAX_TANKS:
		return false
	tanks += 1
	tanks_changed.emit(tanks)
	_autosave()
	return true


## Takes one tank out of stock. The caller does the healing.
func use_tank() -> bool:
	if tanks <= 0:
		return false
	tanks -= 1
	tanks_changed.emit(tanks)
	_autosave()
	return true


## Starts a run from the first stage: the path walked so far is forgotten, so
## the ending reads only this run. Upgrades, letters, tanks and each stage's
## best record are permanent and stay.
func start_new_run() -> void:
	_clear_path()
	run_active = true
	current_stage_id = graph.first_stage if graph else &""
	set_special(null, 0)
	refill_lives()
	_autosave()


func _clear_path() -> void:
	path_history.clear()
	path_stages.clear()
	arrived_as = ""
	run_active = false


## The stage a continued run picks up at: the one after the last stage finished.
## Empty when the run has nowhere left to go, and only its ending to show.
func resume_stage() -> StringName:
	if path_stages.is_empty():
		return graph.first_stage if graph else &""
	return next_stage_after(path_stages[-1], path_history[-1])


## Every stage of this run is finished; what's left is the ending.
func run_is_over() -> bool:
	return run_active and not path_stages.is_empty() and resume_stage() == &""


## Gets ready to pick the run back up, with a full stock of lives, and returns
## the stage to load. Empty means the ending is next.
func resume_run() -> StringName:
	arrived_as = path_history[-1] if not path_history.is_empty() else ""
	refill_lives()
	return resume_stage()


## Which ending this run has earned, "H" or "D". The last stage decides it, so
## there's always a way back, and always a way to fall. A neutral finish settles
## nothing: it keeps the path you came in on. Neutral all the way is dark -- you
## could have helped every time, and walked past.
func ending_code() -> String:
	for i in range(path_history.size() - 1, -1, -1):
		if path_history[i] != "N":
			return path_history[i]
	return "D"


## The ending has been shown: remember it, and close the run.
func finish_run() -> void:
	var code := ending_code()
	if not endings_seen.has(code):
		endings_seen.append(code)
	_clear_path()
	set_special(null, 0)
	_autosave()


# ---------------------------------------------------------------------------
# saving
# ---------------------------------------------------------------------------
func _autosave() -> void:
	if autosave:
		save_game()


func save_game() -> bool:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_error("GameState: can't write %s (%s)" % [save_path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify({
		"version": SAVE_VERSION,
		"saved_at": Time.get_unix_time_from_system(),
		"stages": stages,
		"outcomes": outcomes,
		"path_history": path_history,
		"path_stages": path_stages.map(func(id: StringName) -> String: return String(id)),
		"run_active": run_active,
		"endings_seen": endings_seen,
		"arrived_as": arrived_as,
		"current_stage": String(current_stage_id),
		"letters": letters,
		"unlocked": unlocked.map(func(id: StringName) -> String: return String(id)),
		"tanks": tanks,
	}, "\t"))
	file.close()
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameState: %s is corrupt; starting fresh." % save_path)
		return false

	var data: Dictionary = parsed
	stages = {}
	for key in data.get("stages", {}):
		var record: Dictionary = data["stages"][key]
		stages[StringName(key)] = {
			"saved": int(record.get("saved", 0)),
			"total": int(record.get("total", 0)),
			"lost": int(record.get("lost", 0)),
		}
	outcomes = {}
	for key in data.get("outcomes", {}):
		outcomes[StringName(key)] = String(data["outcomes"][key])
	path_history.assign(data.get("path_history", []))
	path_stages.clear()
	for id in data.get("path_stages", []):
		path_stages.append(StringName(id))
	arrived_as = String(data.get("arrived_as", ""))
	run_active = bool(data.get("run_active", false))
	endings_seen.assign(data.get("endings_seen", []))
	# A run this build can't follow -- saved before stages were noted, or on a
	# graph with other stages -- is dropped. Everything earned stays.
	if path_stages.size() != path_history.size() or (graph and not path_stages.all(graph.has_stage)):
		_clear_path()
	current_stage_id = StringName(data.get("current_stage", ""))
	letters.assign(data.get("letters", []))
	unlocked.clear()
	for id in data.get("unlocked", []):
		unlocked.append(StringName(id))
	tanks = clampi(int(data.get("tanks", 0)), 0, MAX_TANKS)
	return true


## Everything a stage can change, in memory, for the level editor: a playtest
## takes a snapshot first and puts it back after, so testing a level never
## touches the player's progress. Add a field here when you add one above.
func snapshot() -> Dictionary:
	return {
		"stages": stages.duplicate(true), "outcomes": outcomes.duplicate(true),
		"letters": letters.duplicate(), "path_history": path_history.duplicate(),
		"path_stages": path_stages.duplicate(), "run_active": run_active,
		"endings_seen": endings_seen.duplicate(), "arrived_as": arrived_as,
		"unlocked": unlocked.duplicate(), "current_stage_id": current_stage_id,
		"lives": lives, "tanks": tanks, "special_weapon": special_weapon,
		"special_energy": special_energy, "autosave": autosave,
	}


func restore(snap: Dictionary) -> void:
	stages = (snap["stages"] as Dictionary).duplicate(true)
	outcomes = (snap["outcomes"] as Dictionary).duplicate(true)
	letters.assign(snap["letters"])
	path_history.assign(snap["path_history"])
	path_stages.assign(snap["path_stages"])
	run_active = snap["run_active"]
	endings_seen.assign(snap["endings_seen"])
	arrived_as = snap["arrived_as"]
	unlocked.assign(snap["unlocked"])
	current_stage_id = snap["current_stage_id"]
	lives = snap["lives"]
	tanks = snap["tanks"]
	special_weapon = snap["special_weapon"]
	special_energy = snap["special_energy"]
	autosave = snap["autosave"]
	lives_changed.emit(lives)
	tanks_changed.emit(tanks)


## Saves what's worth keeping and closes the game. The pause menu and the game
## over screen call this.
func quit_game() -> void:
	_autosave()
	get_tree().quit()


## Wipes progress, in memory and on disk. Handy while testing.
func reset(erase_file := false) -> void:
	stages.clear()
	outcomes.clear()
	_clear_path()
	endings_seen.clear()
	letters.clear()
	unlocked.clear()
	tanks = 0
	lives = START_LIVES
	set_special(null, 0)
	if erase_file and FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	progress_reset.emit()
