extends Level
## The Level script a level editor playtest runs with. It's the real Level
## (hero, camera, HUD, pause menu, resets on death); the only difference is
## what running out of lives does: with infinite lives you never do, and
## without, the playtest ends and you're back in the editor instead of at the
## game over screen.

signal out_of_lives

var infinite_lives := true


func _ready() -> void:
	add_to_group(&"editor_playtest_level")
	super()


func on_player_died(hero: Node) -> void:
	var state := get_node_or_null(^"/root/GameState")
	if state and state.lives <= 0:
		if infinite_lives:
			state.lives = 1
		else:
			hero.set(&"frozen", true)
			out_of_lives.emit()
			return
	super(hero)
