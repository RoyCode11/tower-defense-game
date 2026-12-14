extends Control

func _ready() -> void:
	get_tree().paused = false
	$Center/VBox/StartButton.pressed.connect(_on_start)
	$Center/VBox/ExitButton.pressed.connect(_on_exit)

func _on_start() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_exit() -> void:
	get_tree().quit()
