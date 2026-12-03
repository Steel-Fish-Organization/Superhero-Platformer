extends Node
## Counts the civilians in a level: saved, lost, and still waiting.
##
## The Level makes one if the scene doesn't have it; either way it finds every
## Civilian by itself. The HUD reads it, the StageGoal turns its numbers into
## hero / neutral / dark, and GameState keeps the best record per stage.
##
## Rescues give nothing mechanical -- no upgrade, no letter. Those live in
## UpgradeCaches, so the hero path is a choice rather than the strong build.

signal changed(saved: int, total: int, lost: int)
## A named survivor was rescued. The HUD says who.
signal survivor_rescued(who: String)

## How a run through this stage is counted when you reach the exit. See
## docs/three-paths.md.
enum Outcome { HERO, NEUTRAL, DARK }

## Hero needs everyone out alive. Dark needs this share of them dead; anything
## in between is neutral, including walking past everyone without a scratch.
@export_range(0.1, 1.0, 0.05) var dark_share := 0.5

## Which stage this is, for the save file. The Level sets it from its own.
@export var stage_id: StringName = &"greybox"

var total := 0
var saved := 0
var lost := 0


func _ready() -> void:
	add_to_group(&"rescue_tracker")
	# Deferred so every civilian has run _ready and joined the group first.
	_gather.call_deferred()


## The autoload, or null when a level is run on its own without it.
func _state() -> Node:
	return get_node_or_null(^"/root/GameState")


func _gather() -> void:
	for node in get_tree().get_nodes_in_group(&"civilians"):
		var civilian := node as Civilian
		if civilian == null:
			continue
		total += 1
		civilian.rescued.connect(_on_rescued)
		civilian.lost.connect(_on_lost)
	changed.emit(saved, total, lost)


func _on_rescued(civilian: Civilian) -> void:
	saved += 1
	if civilian.display_name != "":
		survivor_rescued.emit(civilian.display_name)
	_publish()


func _on_lost(_civilian: Civilian) -> void:
	lost += 1
	_publish()


func _publish() -> void:
	changed.emit(saved, total, lost)
	var state := _state()
	if state:
		state.record_stage(stage_id, saved, total, lost)


## Everyone accounted for, one way or the other.
func all_resolved() -> bool:
	return saved + lost >= total


# ---------------------------------------------------------------------------
# the outcome
# ---------------------------------------------------------------------------
## People still alive and unhelped. Neither saved nor dead: a neutral run leaves
## the stage full of them.
func untouched() -> int:
	return maxi(total - saved - lost, 0)


## Deaths needed for a dark run.
func deaths_for_dark() -> int:
	return maxi(int(ceil(float(total) * dark_share)), 1)


func outcome() -> Outcome:
	if total <= 0:
		return Outcome.NEUTRAL
	if saved >= total:
		return Outcome.HERO
	if lost >= deaths_for_dark():
		return Outcome.DARK
	return Outcome.NEUTRAL


## One letter, which is what the save file and the stage graph key off.
func outcome_code() -> String:
	match outcome():
		Outcome.HERO:
			return "H"
		Outcome.DARK:
			return "D"
		_:
			return "N"


func outcome_name() -> String:
	return ["HERO", "NEUTRAL", "DARK"][outcome()]


## False once the first person dies: hero needs everyone. The HUD greys the line
## out the moment this turns false, because that's when the player decides
## whether to go back for the last one or write the run off.
func hero_possible() -> bool:
	return total > 0 and lost == 0


func dark_possible() -> bool:
	return total > 0 and lost + untouched() >= deaths_for_dark()


## Neutral stops being reachable once one of the other two is already settled.
func neutral_possible() -> bool:
	return not (saved >= total and total > 0) and lost < deaths_for_dark()
