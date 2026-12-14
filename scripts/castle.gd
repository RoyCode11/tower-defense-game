extends Sprite2D

@export var max_health: int = 20
var health: int
@onready var health_bar: HealthBar = $HealthBar

func _ready() -> void:
	health = max_health
	health_bar.set_health(health, max_health)
	GameState.set_castle_health(health, max_health)
	add_to_group("castle")

func take_damage(amount: int) -> void:
	if health <= 0:
		return
	health -= amount
	DamageNumber.spawn(get_tree().current_scene, global_position, "-%d" % amount, Color(1, 0.3, 0.3), 22)
	health_bar.set_health(health, max_health)
	GameState.set_castle_health(health, max_health)
	modulate = Color(1, 0.4, 0.4)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.15)
	if health <= 0:
		GameState.game_over.emit(false)
		get_tree().paused = true
