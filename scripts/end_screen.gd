extends Control

@onready var title_label: Label = $Center/Panel/VBox/TitleLabel
@onready var subtitle_label: Label = $Center/Panel/VBox/SubtitleLabel

func _ready() -> void:
	hide()
	process_mode = Node.PROCESS_MODE_ALWAYS       # keeps working while the game is paused
	GameState.game_over.connect(_on_game_over)
	$Center/Panel/VBox/Buttons/RestartButton.pressed.connect(_on_restart)
	$Center/Panel/VBox/Buttons/ExitButton.pressed.connect(_on_exit)

func _on_game_over(won: bool) -> void:
	title_label.text = "You Win!" if won else "You Lose!"
	title_label.modulate = Color(1, 0.85, 0.2) if won else Color(1, 0.35, 0.35)
	subtitle_label.text = "The Amalgam has fallen." if won else "Your castle fell on wave %d." % GameState.wave
	show()

func _on_restart() -> void:
	get_tree().paused = false                     # pausing belongs to the SceneTree, so it survives a reload
	get_tree().reload_current_scene()

func _on_exit() -> void:
	get_tree().quit()
