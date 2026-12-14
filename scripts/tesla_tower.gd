class_name TeslaTower
extends Tower

func _attack(target) -> void:
	# Build the chain: first target, then the nearest un-hit enemy, and so on
	var chain := [target]
	var current = target
	for i in stats["chain"]:
		var next = _nearest_unhit(current.global_position, chain)
		if next == null:
			break
		chain.append(next)
		current = next
	_draw_bolt(chain)
	for enemy in chain:
		enemy.take_damage(stats["damage"], data.tower_name, data.ignores_armor)

func _nearest_unhit(from: Vector2, chain: Array):
	var best = null
	var best_dist := data.chain_range
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy in chain:
			continue
		var dist := from.distance_to(enemy.global_position)
		if dist <= best_dist:
			best = enemy
			best_dist = dist
	return best

func _draw_bolt(chain: Array) -> void:
	var line := Line2D.new()
	line.width = 2.0
	line.default_color = Color(0.75, 0.55, 1.0)
	line.z_index = 6
	var pts := PackedVector2Array([_muzzle_position()])
	for enemy in chain:
		var a: Vector2 = pts[pts.size() - 1]
		var b: Vector2 = enemy.global_position
		pts.append((a + b) / 2 + Vector2(randf_range(-6, 6), randf_range(-6, 6)))   # zigzag
		pts.append(b)
	line.points = pts
	get_tree().current_scene.add_child(line)
	var tween := line.create_tween()
	tween.tween_property(line, "modulate:a", 0.0, 0.15)
	tween.tween_callback(line.queue_free)
