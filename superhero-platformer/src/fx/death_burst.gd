extends Node2D
## The Mega Man death burst: two rings of orbs flying outward from where a boss
## (or the hero) blew up. Frees itself once they're off screen.

@export var colour := Color(0.85, 0.4, 1.0)
@export var orbs := 8
@export var speeds := PackedFloat32Array([110.0, 55.0])
@export var lifetime := 2.0

var _age := 0.0


func _process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	# Pulses between the boss's colour and white, like the NES palette cycling.
	var pulse := colour.lerp(Color.WHITE, 0.5 + 0.5 * sin(_age * 30.0))
	for speed in speeds:
		for i in orbs:
			var dir := Vector2.RIGHT.rotated(TAU * float(i) / float(orbs))
			var at := dir * speed * _age
			draw_circle(at, 4.0, pulse)
			draw_circle(at, 2.0, Color.WHITE)
