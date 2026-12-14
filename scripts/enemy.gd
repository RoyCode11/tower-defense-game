class_name Enemy
extends PathFollow2D

@export var data: EnemyData
var health: int
var speed: float
var slow_factor := 1.0          
var slow_timer := 0.0
var max_health: int
var scales_with_waves := true
const STUN_IMMUNITY := 2.0          
var min_slow_factor := 0.0         
var stun_immune_timer := 0.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var health_bar: HealthBar = $HealthBar

func _ready() -> void:
	loop = false
	sprite.texture = data.texture
	speed = data.speed
	add_to_group("enemies")
	var mult := GameState.enemy_hp_multiplier if scales_with_waves else 1.0
	max_health = int(round(data.max_health * mult))
	health = max_health
	health_bar.set_health(health, max_health)

func _process(delta: float) -> void:
	_move(delta)

func _move(delta: float) -> void:
	if stun_immune_timer > 0.0:
		stun_immune_timer -= delta
	if slow_timer > 0.0:
		slow_timer -= delta
		if slow_timer <= 0.0:
			slow_factor = 1.0
			sprite.self_modulate = Color.WHITE
	progress += speed * slow_factor * delta
	if progress_ratio >= 1.0:
		Telemetry.record_leak(data.enemy_name)
		var castle = get_tree().get_first_node_in_group("castle")
		if castle:
			castle.take_damage(data.castle_damage)
		queue_free()

func apply_slow(factor: float, duration: float) -> void:
	if factor <= 0.0:                                  
		if stun_immune_timer > 0.0:
			factor = 0.5                               
		else:
			stun_immune_timer = duration + STUN_IMMUNITY
	factor = maxf(factor, min_slow_factor)             

	if factor < slow_factor:                          
		slow_factor = factor
		slow_timer = duration
	elif is_equal_approx(factor, slow_factor):         
		slow_timer = maxf(slow_timer, duration)

	sprite.self_modulate = Color(0.55, 0.8, 1.0)

func take_damage(amount: int, source: String = "", ignore_armor: bool = false) -> void:
	if health <= 0:
		return
	var armor := 0 if ignore_armor else data.armor
	var dealt := mini(maxi(amount - armor, 1), health)
	health -= dealt
	if source != "":
		Telemetry.record_damage(source, dealt)
	var color := Color(0.7, 0.7, 0.7) if armor > 0 else Color.WHITE
	DamageNumber.spawn(get_tree().current_scene, global_position, str(dealt), color)
	health_bar.set_health(health, max_health	)
	modulate = Color(1, 0.4, 0.4)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.1)
	if health <= 0:
		if source != "":
			Telemetry.record_kill(source)
		GameState.gold += data.gold_reward
		DamageNumber.spawn(get_tree().current_scene, global_position + Vector2(0, -14),
			"+%d" % data.gold_reward, Color(1, 0.85, 0.2), 16)
		_die()

func _die() -> void:
	queue_free()
	
func distance_left() -> float:
	return get_parent().curve.get_baked_length() - progress
