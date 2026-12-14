class_name HealthBar
extends Node2D

@export var bar_width: float = 24.0
@export var bar_height: float = 4.0
@export var hide_when_full: bool = false

var ratio := 1.0

func set_health(current: int, maximum: int) -> void:
	ratio = clampf(float(current) / maximum, 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	if hide_when_full and ratio >= 1.0:
		return
	var left := -bar_width / 2
	draw_rect(Rect2(left, 0, bar_width, bar_height), Color(0.15, 0.1, 0.1))
	draw_rect(Rect2(left, 0, bar_width * ratio, bar_height), Color.RED.lerp(Color.GREEN, ratio))
