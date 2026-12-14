extends CanvasLayer

@onready var gold_label: Label = $GoldLabel
@onready var castle_label: Label = $CastleLabel
@onready var wave_label: Label = $WaveLabel
@onready var shop: VBoxContainer = $Shop
@onready var telemetry_label: Label = $TelemetryLabel
@onready var coin_icon: AnimatedSprite2D = $CoinIcon
@onready var banner: Label = $BannerLabel
var banner_tween: Tween
var shop_group: ButtonGroup

func _ready() -> void:
	GameState.gold_changed.connect(_on_gold_changed)
	GameState.castle_health_changed.connect(_on_castle_health_changed)
	GameState.wave_changed.connect(_on_wave_changed)
	GameState.announcement.connect(_on_announcement)
	_on_gold_changed(GameState.gold)
	_on_castle_health_changed(GameState.castle_health, GameState.castle_max)
	_on_wave_changed(GameState.wave, GameState.total_waves)
	banner.modulate.a = 0.0
	shop_group = ButtonGroup.new()
	shop_group.allow_unpress = true          # clicking the pressed button un-presses it
	

	
	for data in GameState.tower_types:
		var button := Button.new()
		button.text = "%s  (%d)" % [data.tower_name, data.cost]
		button.icon = data.icon if data.icon else data.texture
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE           # no extra focus outline; Space/Enter won't trigger it
		button.add_theme_stylebox_override("pressed", _selected_style())
		button.add_theme_stylebox_override("hover_pressed", _selected_style())
		button.button_group = shop_group
		button.toggled.connect(_on_tower_toggled.bind(data))
		shop.add_child(button)

func _on_gold_changed(amount: int) -> void:
	gold_label.text = "Gold: %d" % amount
	coin_icon.scale = Vector2(1.9, 1.9)
	create_tween().tween_property(coin_icon, "scale", Vector2(1.5, 1.5), 0.15)

func _on_castle_health_changed(current: int, maximum: int) -> void:
	castle_label.text = "Castle: %d / %d" % [current, maximum]

func _on_wave_changed(current: int, total: int) -> void:
	wave_label.text = "Wave: %d / %d" % [current, total]

func _on_tower_toggled(on: bool, data: TowerData) -> void:
	if on:
		GameState.selected_tower = data
	elif GameState.selected_tower == data:
		GameState.selected_tower = null

func _process(_delta: float) -> void:
	if telemetry_label.visible:
		telemetry_label.text = Telemetry.report()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_T:
		telemetry_label.visible = not telemetry_label.visible
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		var pressed := shop_group.get_pressed_button()
		if pressed:
			pressed.button_pressed = false

func _selected_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.28, 0.24, 0.10)             # warm dark background
	style.border_color = Color(1.0, 0.85, 0.2)           # gold border, matching the coin
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(6)
	return style

func _on_announcement(text: String) -> void:
	if banner_tween:
		banner_tween.kill()                  # a new banner replaces the old one
	banner.text = text
	banner.modulate.a = 1.0
	banner_tween = create_tween()
	banner_tween.tween_interval(1.5)
	banner_tween.tween_property(banner, "modulate:a", 0.0, 0.5)
