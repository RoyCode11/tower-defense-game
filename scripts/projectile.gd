extends Node2D

var target: Node2D
var target_pos: Vector2          # last known target position
var speed := 300.0
var damage := 1
var splash_radius := 0.0
var source := ""                 # tower name, for telemetry
var slow_factor := 1.0
var slow_duration := 0.0

func setup(t: Node2D, tower: Tower) -> void:
	target = t
	target_pos = t.global_position
	var s: Dictionary = tower.stats
	speed = tower.data.projectile_speed
	damage = s["damage"]
	splash_radius = tower.data.splash_radius
	source = tower.data.tower_name
	slow_factor = s["slow"]
	slow_duration = s["slow_time"]
	$Sprite2D.texture = tower.data.projectile_texture

func _process(delta: float) -> void:
	if is_instance_valid(target):
		target_pos = target.global_position      # home in while the target is alive
	var to_target := target_pos - global_position
	var step := speed * delta
	if to_target.length() <= step:               # close enough this frame: hit
		global_position = target_pos
		_hit()
		return
	global_position += to_target.normalized() * step
	rotation = to_target.angle()                 # point the sprite along its path

func _hit() -> void:
	var victims := []
	if splash_radius > 0.0:
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if target_pos.distance_to(enemy.global_position) <= splash_radius:
				victims.append(enemy)
	elif is_instance_valid(target):
		victims.append(target)
	for enemy in victims:
		enemy.take_damage(damage, source)
		if slow_factor < 1.0:
			enemy.apply_slow(slow_factor, slow_duration)
	queue_free()
