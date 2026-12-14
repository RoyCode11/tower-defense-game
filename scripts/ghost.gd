extends Node2D

var radius := 0.0
var valid := true
@onready var sprite: Sprite2D = $Sprite2D

func show_at(pos: Vector2, texture: Texture2D, tower_range: float, is_valid: bool) -> void:
	visible = true
	global_position = pos
	sprite.texture = texture
	radius = tower_range
	valid = is_valid
	sprite.modulate = Color(0.6, 1.0, 0.6, 0.6) if is_valid else Color(1.0, 0.4, 0.4, 0.6)
	queue_redraw()

func _draw() -> void:
	if radius > 0.0:
		var col := Color(1, 1, 1, 0.5) if valid else Color(1, 0.4, 0.4, 0.5)
		draw_arc(Vector2.ZERO, radius, 0, TAU, 48, col, 1.5)
