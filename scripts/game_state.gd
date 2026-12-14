extends Node


signal game_over(won: bool)
signal gold_changed(amount: int)
signal wave_changed(current: int, total: int)
signal castle_health_changed(current: int, maximum: int)
signal announcement(text: String)
signal wave_completed(wave: int)

const STARTING_GOLD := 100

var enemy_hp_multiplier := 1.0

var gold: int = STARTING_GOLD:
	set(value):
		gold = value
		gold_changed.emit(gold)
var wave_running := false
var wave := 0
var total_waves := 0
var castle_health := 0
var castle_max := 0

var tower_types := [
	preload("res://data/gunner.tres"),
	preload("res://data/cannon.tres"),
	preload("res://data/frost.tres"),
	preload("res://data/tesla.tres"),
	preload("res://data/goldmine.tres"),
]
var selected_tower: TowerData = null

func reset() -> void:
	gold = STARTING_GOLD
	wave = 0
	wave_running = false
	selected_tower = null
	enemy_hp_multiplier = 1.0
	
func spend(amount: int) -> bool:
	if gold < amount:
		return false
	gold -= amount
	return true

func set_wave(current: int, total: int) -> void:
	wave = current
	total_waves = total
	wave_changed.emit(current, total)

func set_castle_health(current: int, maximum: int) -> void:
	castle_health = current
	castle_max = maximum
	castle_health_changed.emit(current, maximum)
	
func announce(text: String) -> void:
	announcement.emit(text)
