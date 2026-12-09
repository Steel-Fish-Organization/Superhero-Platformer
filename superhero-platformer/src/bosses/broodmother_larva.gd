extends Enemy
## One of BROODMOTHER's brood: a grub that wriggles in place for a moment after
## it's laid -- long enough to see it coming -- then crawls at the hero. One
## hit kills it, and it never drops anything.
##
## It belongs to the fight, not the stage. The queen keeps track of every one
## and clears them when the fight is reset or won, and since it's built with no
## scene path, the EnemyRespawner never notes it.

@export var speed := 40.0
## Wriggling in place before it sets off.
@export var hatch_time := 0.4

var _hatch := 0.0
var _anim := 0.0


func _on_spawn() -> void:
	add_to_group(&"brood")
	drop_chance = 0.0
	only_active_on_screen = false
	_hatch = hatch_time


func _behaviour(delta: float) -> void:
	_anim += delta
	if not is_on_floor():
		_frame(int(_anim * 8.0))
		return
	if _hatch > 0.0:
		_hatch -= delta
		velocity.x = 0.0
		_frame(int(_anim * 6.0))
		return
	# After the hero, without twitching back and forth under them.
	if player and is_instance_valid(player) and absf(player.global_position.x - global_position.x) > 4.0:
		face_player()
	velocity.x = speed * facing
	_frame(int(_anim * 10.0))


func _frame(index: int) -> void:
	if sprite:
		sprite.frame = index % 4
