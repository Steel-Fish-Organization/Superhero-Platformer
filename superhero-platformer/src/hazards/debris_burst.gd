class_name DebrisBurst
extends Node2D
## A short burst of specks: a splash of water, shards of ice, bits of rock.
## Drawn in code, frees itself. Nothing collides with it.
##
##     DebrisBurst.spawn(parent, where, [Color.WHITE, Color.SKY_BLUE], 8)

const GRAVITY := 500.0

var colours: Array[Color] = [Color.WHITE]
var lifetime := 0.45
var _bits: Array = []      # [position, velocity, colour, size]
var _age := 0.0


## Adds a burst to `parent` at the global point `where`. `up` throws the bits
## upward (a splash); otherwise they fly every way (a shatter).
static func spawn(parent: Node, where: Vector2, tints: Array[Color], count := 8, speed := 70.0, up := false) -> DebrisBurst:
	var burst := DebrisBurst.new()
	burst.colours = tints
	burst.z_index = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(where)
	for i in count:
		var angle := rng.randf_range(-PI * 0.85, -PI * 0.15) if up else rng.randf_range(-PI, 0.2)
		var v := Vector2.from_angle(angle) * speed * rng.randf_range(0.5, 1.0)
		burst._bits.append([Vector2(rng.randf_range(-3.0, 3.0), 0.0), v, tints[i % tints.size()], 1.0 + float(i % 2)])
	parent.add_child(burst)
	burst.global_position = where
	return burst


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	for bit in _bits:
		bit[1].y += GRAVITY * delta
		bit[0] += bit[1] * delta
	queue_redraw()


func _draw() -> void:
	for bit in _bits:
		var s: float = bit[3]
		draw_rect(Rect2((bit[0] as Vector2).round(), Vector2(s, s)), bit[2], true)
