class_name EditorSample
extends RefCounted
## The sample level the editor ships with (res://levels/editor/sample.json),
## built with the editor's own edit calls. The UI suite and the screenshots use
## it too.
##
##   lower row:  [ A start .. hooks over spikes .. pool ][ shaft ]
##   upper row:                                          [ shaft ][ boss ]

static func build() -> EditorLevel:
	var level := EditorLevel.new()
	level.name = "Sample"
	level.id = "sample"
	level.theme = "city"
	level.music = "res://assets/audio/music/stage.wav"
	level.size = Vector2i(4, 2)
	var d := EditorDocument.new(level)
	const F1 := 54
	const F0 := 24
	d.fill_screen_background(Vector2i(0, 1), Vector2i(5, 1))
	d.fill_screen_background(Vector2i(1, 1), Vector2i(5, 1))
	d.fill_screen_background(Vector2i(2, 1), Vector2i(8, 1))
	d.fill_screen_background(Vector2i(2, 0), Vector2i(8, 1))
	d.fill_screen_background(Vector2i(3, 0), Vector2i(5, 1))
	# The lower floor, a spike pit, a pool.
	d.fill_rect("ground", Rect2i(0, F1, 60, 6))
	d.fill_rect("ground", Rect2i(60, 57, 16, 3))
	d.fill_rect("spikes", Rect2i(60, 56, 16, 1))
	d.fill_rect("ground", Rect2i(76, F1, 19, 6))
	d.fill_rect("ground", Rect2i(95, 58, 11, 2))
	d.fill_rect("water", Rect2i(95, F1, 11, 4))
	d.fill_rect("ground", Rect2i(106, F1, 56, 6))
	d.fill_rect("solid", Rect2i(0, 30, 1, 24))
	# The shaft: a ladder up to the boss floor.
	d.fill_rect("solid", Rect2i(161, 30, 1, 24))
	d.fill_rect("solid", Rect2i(108, 0, 1, 30))
	d.fill_rect("ground", Rect2i(140, F0, 22, 6))
	d.fill_rect("ladder", Rect2i(150, F0, 1, F1 - F0))
	d.fill_rect("oneway", Rect2i(118, 44, 8, 1))
	# The boss room.
	d.fill_rect("ground", Rect2i(162, F0, 54, 6))
	d.fill_rect("ground", Rect2i(162, 0, 2, 18))
	d.fill_rect("ground", Rect2i(214, 0, 2, 24))
	d.fill_rect("oneway", Rect2i(170, 16, 8, 1))
	d.fill_rect("oneway", Rect2i(200, 16, 8, 1))
	# Things.
	d.place("start", Vector2i(4, F1 - 1))
	var walker := d.place("walker", Vector2i(22, F1 - 1))
	d.put_item_in(walker["uid"], "health_large")
	d.place("civilian", Vector2i(32, F1 - 1), {"display_name": "Milo"})
	d.place("hopper", Vector2i(46, F1 - 1))
	d.place("sign", Vector2i(52, 40), {"text": "JUMP INTO HOOKS"})
	d.place("hook", Vector2i(63, 46))
	d.place("hook", Vector2i(73, 46))
	d.place("checkpoint", Vector2i(82, F1 - 1))
	var drone := d.place("drone", Vector2i(90, 44))
	d.put_item_in(drone["uid"], "bomb")
	d.place("letter_cache", Vector2i(121, 43), {"letter": "G"})
	d.place("civilian", Vector2i(130, F1 - 1), {"display_name": "Pia", "danger_time": 20.0})
	d.place("turret", Vector2i(155, F0 - 1))
	d.place("energy_large", Vector2i(145, F0 - 1))
	d.place("bulwark", Vector2i(205, F0 - 1))
	d.place("goal", Vector2i(188, F0 - 1))
	d.draw_room(Rect2i(2, 0, 1, 2))
	level.view = {"camera": [300, 330], "zoom": 1.5}
	return level
