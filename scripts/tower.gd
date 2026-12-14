class_name Tower
extends Node2D

enum Priority { FIRST, LAST, STRONGEST, WEAKEST, CLOSEST, FARTHEST }

const PROJECTILE_SCENE := preload("res://scenes/projectile.tscn")
const TURN_SPEED := 10.0
const SELL_RATIO := 0.5

@export var data: TowerData
var cooldown := 0.0
var level := 1
var stats: Dictionary = {}          # this tower's CURRENT numbers (data is shared, so levels live here)
var priority: int = Priority.FIRST
var total_spent := 0
var cell := Vector2i.ZERO
var show_range := false

@onready var sprite: Sprite2D = $Sprite2D
@onready var head: Sprite2D = $Head

func _ready() -> void:
	if data == null:
		set_process(false)
		push_warning("%s has no TowerData; was it run on its own (F6) or placed by hand?" % name)
		return
	add_to_group("towers")
	stats = stats_at(level)
	total_spent = data.cost
	sprite.texture = data.texture
	if data.head_texture:
		head.texture = data.head_texture
	else:
		head.hide()
	queue_redraw()

# ---------------- stats and upgrades ----------------

func stats_at(lvl: int) -> Dictionary:
	var n := lvl - 1                                 # number of upgrades bought
	return {
		"damage": data.damage + data.damage_per_level * n,
		"fire_rate": data.fire_rate + data.fire_rate_per_level * n,
		"range": data.tower_range + data.range_per_level * n,
		"chain": data.chain_count + data.chain_per_level * n,
		"slow": maxf(data.slow_factor - data.slow_per_level * n, 0.0),
		"slow_time": data.slow_duration + data.slow_duration_per_level * n,
		"income": data.income + data.income_per_level * n,
	}

func max_level() -> int:
	return data.upgrade_costs.size() + 1

func upgrade_cost() -> int:
	if level >= max_level():
		return 0
	return data.upgrade_costs[level - 1]

func upgrade() -> bool:
	if level >= max_level():
		return false
	var cost := upgrade_cost()
	if not GameState.spend(cost):
		return false
	level += 1
	stats = stats_at(level)
	total_spent += cost
	Telemetry.record_upgrade(data.tower_name, cost)
	scale = Vector2(1.2, 1.2)                        # little "pop" so the upgrade feels good
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.15)
	queue_redraw()
	return true

func sell_value() -> int:
	return int(total_spent * SELL_RATIO)

# ---------------- combat ----------------

func _process(delta: float) -> void:
	cooldown -= delta
	var target = _find_target()
	if target == null:
		return
	if data.head_texture:
		var desired: float = (target.global_position - head.global_position).angle()
		head.rotation = rotate_toward(head.rotation, desired, TURN_SPEED * delta)
	if cooldown <= 0.0:
		_attack(target)
		cooldown = 1.0 / stats["fire_rate"]

func _attack(target) -> void:
	var p = PROJECTILE_SCENE.instantiate()
	p.setup(target, self)
	get_tree().current_scene.add_child(p)
	p.global_position = _muzzle_position()

func _muzzle_position() -> Vector2:
	if data.head_texture:
		return head.global_position + Vector2.RIGHT.rotated(head.rotation) * 10.0
	return global_position + Vector2(0, -10)

func _find_target():
	# Give every enemy in range a score for the current priority; shoot the highest score.
	var best = null
	var best_score := -INF
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var dist := global_position.distance_to(enemy.global_position)
		if dist > stats["range"]:
			continue
		var score := _score(enemy, dist)
		if score > best_score:
			best = enemy
			best_score = score
	return best

func _score(enemy, dist: float) -> float:
	match priority:
		Priority.FIRST:
			return -enemy.distance_left()            # least distance left to the castle wins
		Priority.LAST:
			return enemy.distance_left()             # most distance left (closest to spawn) wins
		Priority.STRONGEST:
			return float(enemy.health)
		Priority.WEAKEST:
			return -float(enemy.health)
		Priority.CLOSEST:
			return -dist
		Priority.FARTHEST:
			return dist
	return 0.0

# ---------------- selection, disabling, drawing ----------------

func set_selected(on: bool) -> void:
	show_range = on
	queue_redraw()

func disable(duration: float) -> void:
	set_process(false)
	modulate = Color(0.4, 0.4, 0.4)
	get_tree().create_timer(duration, false).timeout.connect(_enable)

func _enable() -> void:
	set_process(true)
	modulate = Color.WHITE

func _draw() -> void:
	if data == null:
		return
	if show_range and stats["range"] > 0.0:
		draw_arc(Vector2.ZERO, stats["range"], 0, TAU, 48, Color(1, 1, 1, 0.4), 1.5)
	for i in level - 1:                              # gold pips under upgraded towers
		var pip := Vector2((i - (level - 2) / 2.0) * 7.0, 15)
		draw_circle(pip, 3.0, Color.BLACK)
		draw_circle(pip, 2.0, Color(1, 0.85, 0.2))
