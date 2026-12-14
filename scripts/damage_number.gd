class_name DamageNumber
extends Label

# Call from anywhere: DamageNumber.spawn(parent, position, "12", Color.WHITE)
static func spawn(parent: Node, pos: Vector2, msg: String, color: Color = Color.WHITE, font_size: int = 14) -> void:
	var n := DamageNumber.new()
	n.text = msg
	n.size = Vector2(48, 20)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.position = pos - Vector2(24, 34) + Vector2(randf_range(-6, 6), 0)   # centered above the target, slight jitter
	n.add_theme_color_override("font_color", color)
	n.add_theme_color_override("font_outline_color", Color.BLACK)
	n.add_theme_constant_override("outline_size", 4)
	n.add_theme_font_size_override("font_size", font_size)
	n.z_index = 10                      # draw above enemies and towers
	parent.add_child(n)

func _ready() -> void:
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "position:y", position.y - 24, 0.6)             # float up
	tween.tween_property(self, "modulate:a", 0.0, 0.4).set_delay(0.2)          # fade out
	tween.chain().tween_callback(queue_free)                                   # then delete itself
