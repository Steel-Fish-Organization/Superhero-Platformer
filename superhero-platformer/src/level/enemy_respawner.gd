class_name EnemyRespawner
extends Node
## Brings enemies back the way Mega Man does.
##
## Every enemy in the level is noted when the stage loads: which scene it is,
## where it stands, and the values it was placed with. Kill one, and it comes
## back once its starting point has left the screen and come back into view --
## so walking away and returning repopulates a room, but an enemy never pops
## back in right in front of you. Dying resets every enemy in the stage.
##
## The Level makes one of these; nothing needs placing by hand.

## A spawn point within this many pixels of the screen edge counts as on screen.
@export var view_margin := 8.0

## One entry per enemy placed in the level.
class Spawn:
	var scene: PackedScene
	var parent: Node
	var node_name: StringName
	var position: Vector2
	## Exported values as placed in the level, re-applied to every respawn.
	var properties: Dictionary
	var instance: Node2D
	## Set once the spawn point has been off screen since the enemy died.
	var armed := false

var spawns: Array[Spawn] = []


## Notes every enemy under `root`. Call before anything has moved.
func register_all(root: Node) -> void:
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		# A boss is its arena's business: it resets with the fight, and a
		# beaten one stays beaten.
		if enemy is Node2D and root.is_ancestor_of(enemy) and not enemy.is_in_group(&"boss"):
			register(enemy)


func register(enemy: Node2D) -> void:
	if enemy.scene_file_path == "":
		return          # built in code, nothing to rebuild it from
	var spawn := Spawn.new()
	spawn.scene = load(enemy.scene_file_path)
	spawn.parent = enemy.get_parent()
	spawn.node_name = enemy.name
	spawn.position = enemy.position
	spawn.properties = _exported_values(enemy)
	spawn.instance = enemy
	spawns.append(spawn)
	_watch(spawn, enemy)


func _physics_process(_delta: float) -> void:
	for spawn in spawns:
		if _alive(spawn):
			continue
		var visible := _point_on_screen(spawn.parent, spawn.position)
		if not visible:
			spawn.armed = true
		elif spawn.armed:
			_respawn(spawn)


## Every enemy back to how the stage started: the dead return, the living go
## back to their posts with full health. Called when the hero loses a life.
func reset_all() -> void:
	for spawn in spawns:
		_respawn(spawn)


func _alive(spawn: Spawn) -> bool:
	return is_instance_valid(spawn.instance) and not spawn.instance.get(&"_dead")


func _respawn(spawn: Spawn) -> void:
	spawn.armed = false
	if not is_instance_valid(spawn.parent):
		return
	# A dying one still playing its death animation makes way for the new one,
	# and gives up its name so the new one can have it.
	if is_instance_valid(spawn.instance):
		if spawn.instance.get_parent():
			spawn.instance.get_parent().remove_child(spawn.instance)
		spawn.instance.queue_free()
	var enemy := spawn.scene.instantiate() as Node2D
	for property in spawn.properties:
		enemy.set(property, spawn.properties[property])
	enemy.position = spawn.position
	enemy.name = spawn.node_name
	spawn.parent.add_child(enemy, true)
	spawn.instance = enemy
	_watch(spawn, enemy)


## A carried item (Enemy.carries) drops once per level visit: the first time
## this spawn dies it stops carrying, so whatever comes back -- after you leave
## and return, or after you lose a life -- rolls for drops like any other.
func _watch(spawn: Spawn, enemy: Node) -> void:
	if enemy.has_signal(&"died"):
		enemy.connect(&"died", _on_died.bind(spawn))


func _on_died(_enemy: Node, spawn: Spawn) -> void:
	# Keys are property names as get_property_list() gives them: Strings.
	if spawn.properties.get("carries", -1) != -1:
		spawn.properties["carries"] = -1
		spawn.properties["carries_special"] = null


## Script variables saved with the scene, which is what a level designer can
## have changed on this particular enemy.
func _exported_values(node: Node) -> Dictionary:
	var out := {}
	for info in node.get_property_list():
		var usage: int = info["usage"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE:
			var value: Variant = node.get(info["name"])
			# Resources and nodes are shared, not copied; plain values are fine.
			out[info["name"]] = value
	return out


func _point_on_screen(parent: Node, local: Vector2) -> bool:
	var world: Vector2 = (parent as Node2D).to_global(local) if parent is Node2D else local
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
	return view.grow(view_margin).has_point(world)
