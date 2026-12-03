extends Control
## Out of lives. CONTINUE replays the stage you fell in from its start, with a
## full stock of lives -- the NES deal. RESTART RUN goes back to the first
## stage and forgets the path walked so far; upgrades, letters and tanks are
## permanent and stay either way. QUIT GAME saves and closes the game.
##
## Loaded by Level.on_player_died through the SceneRouter.

const OPTIONS := ["CONTINUE", "RESTART RUN", "QUIT GAME"]
const TEXT := Color(0.85, 0.95, 1.0)
const DIM := Color(0.42, 0.45, 0.58)
const CURSOR := Color(1.0, 0.85, 0.35)
const CONFIRM: Array[StringName] = [&"jump", &"fire", &"interact", &"ui_accept"]

var cursor := 0
var _chosen := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	queue_redraw()


func _process(_delta: float) -> void:
	if _chosen:
		return
	if Input.is_action_just_pressed(&"move_up") or Input.is_action_just_pressed(&"ui_up"):
		cursor = wrapi(cursor - 1, 0, OPTIONS.size())
		queue_redraw()
	elif Input.is_action_just_pressed(&"move_down") or Input.is_action_just_pressed(&"ui_down"):
		cursor = wrapi(cursor + 1, 0, OPTIONS.size())
		queue_redraw()
	else:
		for action in CONFIRM:
			if InputMap.has_action(action) and Input.is_action_just_pressed(action):
				choose(cursor)
				return


func choose(index: int) -> void:
	var state := get_node_or_null(^"/root/GameState")
	var router := get_node_or_null(^"/root/SceneRouter")
	if state == null or router == null:
		return
	_chosen = true
	match index:
		0:
			state.refill_lives()
			var stage: StringName = state.current_stage_id
			if stage == &"" and state.graph:
				stage = state.graph.first_stage
			router.goto_stage(stage)
		1:
			state.start_new_run()
			router.goto_stage(state.current_stage_id)
		2:
			state.quit_game()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.06), true)
	draw_string(font, Vector2(0, 92), "GAME OVER", HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Color(0.95, 0.42, 0.38))
	for i in OPTIONS.size():
		var y := 136.0 + i * 16.0
		var selected := i == cursor
		draw_string(font, Vector2(0, y), ("> " if selected else "  ") + OPTIONS[i],
			HORIZONTAL_ALIGNMENT_CENTER, size.x, 8, CURSOR if selected else TEXT)
	draw_string(font, Vector2(0, 220), "upgrades, letters and tanks are kept",
		HORIZONTAL_ALIGNMENT_CENTER, size.x, 7, DIM)
