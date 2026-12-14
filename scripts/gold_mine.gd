class_name GoldMine
extends Tower

func _ready() -> void:
	super._ready()
	GameState.wave_completed.connect(_on_wave_completed)

func _process(_delta: float) -> void:
	pass                                          # mines never target or shoot

func _on_wave_completed(_wave: int) -> void:
	var amount: int = stats["income"]
	GameState.gold += amount
	Telemetry.record_income(data.tower_name, amount)
	DamageNumber.spawn(get_tree().current_scene, global_position,
		"+%d" % amount, Color(1, 0.85, 0.2), 16)
