extends Control

const ABILITY_NAMES := {
	"summon": "Summon minions",
	"speed_burst": "Speed burst",
	"disable_towers": "Jam towers",
	"resist": "Resist",
}
const MAX_WHY_LINES := 5
const REPORT_WIDTH := 640.0
const REPORT_MAX_HEIGHT := 340.0          # longer reports scroll inside the box
const GOLD := "#ffd94a"                   # BBCode color for headings, same gold as the HUD coin
const VICTORY_ART := preload("res://assets/adaptive_siege_art/backgrounds/victory_bg.png")
const DEFEAT_ART := preload("res://assets/adaptive_siege_art/backgrounds/defeat_bg.png")
const ART_HOLD_TIME := 2.0                # seconds the art is shown on its own before the panel appears
const PANEL_FADE_TIME := 1.2              # seconds the dim and the panel take to fade in

@onready var end_art: TextureRect = %EndArt                # full-screen picture behind everything else
@onready var dim: ColorRect = $Dim
@onready var panel: PanelContainer = $Center/Panel
@onready var title_label: Label = $Center/Panel/VBox/TitleLabel
@onready var subtitle_label: Label = $Center/Panel/VBox/SubtitleLabel
@onready var report_label: RichTextLabel = %ReportLabel   # % = a node marked "Access as Unique Name" in this scene
@onready var buttons: HBoxContainer = $Center/Panel/VBox/Buttons
@onready var restart_button: Button = $Center/Panel/VBox/Buttons/RestartButton
@onready var menu_button: Button = %MenuButton
@onready var exit_button: Button = $Center/Panel/VBox/Buttons/ExitButton

func _ready() -> void:
	hide()
	process_mode = Node.PROCESS_MODE_ALWAYS       # keeps working while the game is paused
	GameState.game_over.connect(_on_game_over)
	restart_button.pressed.connect(_on_restart)
	menu_button.pressed.connect(_on_menu)
	exit_button.pressed.connect(_on_exit)
	_apply_style()

func _on_game_over(won: bool) -> void:
	end_art.texture = VICTORY_ART if won else DEFEAT_ART
	title_label.text = "You Win!" if won else "You Lose!"
	title_label.modulate = Color(1, 0.85, 0.2) if won else Color(1, 0.35, 0.35)
	subtitle_label.text = "The Amalgam has fallen." if won else "Your castle fell on wave %d." % GameState.wave
	report_label.text = _build_report()
	report_label.custom_minimum_size = Vector2(REPORT_WIDTH, REPORT_MAX_HEIGHT)

	# Shrink the report box to fit its text. The label only knows its text height after it has
	# been laid out on screen, so show the screen with the panel invisible, wait one frame, measure.
	panel.modulate.a = 0.0
	dim.modulate.a = 0.0                         # the art shows clean at first, then darkens with the panel
	_set_buttons_disabled(true)                  # an invisible panel must not take clicks
	show()
	await get_tree().process_frame               # still fires while the game is paused
	var height := clampf(report_label.get_content_height(), 40.0, REPORT_MAX_HEIGHT)
	report_label.custom_minimum_size.y = height
	report_label.scroll_to_line(0)

	# Hold the art on its own, then slowly fade in the dim and the panel together
	var tween := create_tween()
	tween.tween_interval(ART_HOLD_TIME)
	tween.tween_callback(_set_buttons_disabled.bind(false))
	tween.tween_property(dim, "modulate:a", 1.0, PANEL_FADE_TIME)
	tween.parallel().tween_property(panel, "modulate:a", 1.0, PANEL_FADE_TIME)   # parallel = same time as the line above

func _set_buttons_disabled(disabled: bool) -> void:
	for button in [restart_button, menu_button, exit_button]:
		button.disabled = disabled

# ---------------- look ----------------
# Styles are built in code, like in hud.gd and tower_menu.gd, so the scene file stays simple.

func _apply_style() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.11, 0.09, 0.07, 0.96)     # dark brown, nearly opaque so the map doesn't show through
	box.border_color = Color(1.0, 0.85, 0.2)         # gold border, matching the coin and the shop
	box.set_border_width_all(3)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", box)
	$Center/Panel/VBox.add_theme_constant_override("separation", 12)

	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 44)
	title_label.add_theme_color_override("font_outline_color", Color.BLACK)
	title_label.add_theme_constant_override("outline_size", 6)
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.add_theme_font_size_override("font_size", 18)
	subtitle_label.modulate = Color(0.85, 0.85, 0.85)

	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	_paint(restart_button, Color(0.15, 0.5, 0.2))   # green, like Upgrade in the tower menu
	_paint(menu_button, Color(0.25, 0.32, 0.45))    # slate blue
	_paint(exit_button, Color(0.6, 0.15, 0.15))     # red, like Sell

func _paint(button: Button, color: Color) -> void:
	button.custom_minimum_size = Vector2(130, 42)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 18)
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = color
		if state == "hover":
			style.bg_color = color.lightened(0.15)
		elif state == "pressed":
			style.bg_color = color.darkened(0.2)
		style.set_corner_radius_all(6)
		style.set_content_margin_all(8)
		button.add_theme_stylebox_override(state, style)

func _on_restart() -> void:
	get_tree().paused = false                     # pausing belongs to the SceneTree, so it survives a reload
	get_tree().reload_current_scene()

func _on_menu() -> void:
	get_tree().paused = false                     # same reason as Restart: the pause would carry over
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _on_exit() -> void:
	get_tree().quit()

# ---------------- the post-game report ----------------
# Everything below reads Telemetry; the boss sentences come from Telemetry.boss_events,
# which boss.gd fills in as it makes each decision.

func _build_report() -> String:
	var lines: PackedStringArray = ["[center][font_size=20][b]How the boss adapted to you[/b][/font_size][/center]"]
	lines.append_array(_strategy_section())
	lines.append("")
	if not Telemetry.boss_appeared:
		lines.append("[i][color=#aaaaaa]The boss never appeared.[/color][/i]")
		return "\n".join(lines)
	lines.append_array(_boss_section())
	lines.append("")
	lines.append_array(_why_section())
	return "\n".join(lines)

func _strategy_section() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray([_heading("Your strategy")])

	var top := Telemetry.dominant_tower()
	if top == "none":
		lines.append("• Top damage: none of your towers dealt damage")
	else:
		var share := float(Telemetry.damage_by_tower[top]) / Telemetry.total_damage()
		lines.append("• Top damage: %s, %d%% of all damage" % [top, _pct(share)])

	var invested := Telemetry.top_investment()
	if invested == "none":
		lines.append("• Most gold on the field: no towers standing")
	else:
		lines.append("• Most gold on the field: %s, %dg (%d%% of the gold in your towers)" % [
			invested, Telemetry.investment_by_tower()[invested], _pct(Telemetry.investment_share(invested))])

	var leaks: PackedStringArray = []
	for enemy in Telemetry.leaks_by_enemy:
		leaks.append("%s ×%d" % [enemy, Telemetry.leaks_by_enemy[enemy]])
	lines.append("• Leaks: " + (", ".join(leaks) if not leaks.is_empty() else "none"))

	lines.append("• Gold mine income: %dg" % _sum(Telemetry.income_by_tower))   # only mines record income
	return lines

func _boss_section() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray([_heading("What the boss did")])
	var abilities := {}
	var summons := {}
	var resisted := {}
	for entry in Telemetry.boss_events:
		match entry["type"]:
			"ability":
				if entry["used"]:                     # skip casts that a phase change cancelled
					_count(abilities, entry["choice"])
			"summon":
				_count(summons, entry["choice"])
			"resist":
				_count(resisted, entry["choice"])
			"route":
				lines.append("• Route: the %s route (chosen by threat-weighted A*)" % entry["choice"])

	if abilities.is_empty():
		lines.append("• It never got to use an ability.")
		return lines
	var parts: PackedStringArray = []
	for ability in abilities:
		parts.append("%s ×%d" % [ABILITY_NAMES.get(ability, ability), abilities[ability]])
	lines.append("• Abilities used: " + ", ".join(parts))

	if not summons.is_empty():
		var favorite := _top_key(summons)
		lines.append("• Favorite summon: %s (%d of %d summons)" % [favorite, summons[favorite], _sum(summons)])

	if resisted.is_empty():
		lines.append("• Resisted: never")
	else:
		parts = []
		for tower in resisted:
			parts.append("%s ×%d" % [tower, resisted[tower]])
		lines.append("• Resisted: " + ", ".join(parts))
	return lines

func _why_section() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray([_heading("Why")])
	# Group identical decisions ("type:choice:cause") so a repeated move becomes one line with a count.
	var groups := {}
	for entry in Telemetry.boss_events:
		match entry["type"]:
			"ability":
				# Summon and resist have their own, more specific entries below
				if entry["used"] and entry["choice"] not in ["summon", "resist"]:
					_add_reason(groups, "ability:%s:%s" % [entry["choice"], entry["cause"]], entry["reason"])
			"summon":
				_add_reason(groups, "summon:%s:%s" % [entry["choice"], entry["cause"]], entry["reason"])
				if entry["greedy"]:
					_add_reason(groups, "summon:greedy",
						"Your gold mines earned %dg -> the boss summoned a bigger horde (+2 minions)." % entry["mine_income"])
			"resist":
				_add_reason(groups, "resist:%s" % entry["choice"], entry["reason"])
			"route":
				_add_reason(groups, "route", entry["reason"])

	if groups.is_empty():
		lines.append("• The boss had no time to react.")
		return lines
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return groups[a]["count"] > groups[b]["count"])   # most frequent first
	for key in keys.slice(0, MAX_WHY_LINES):
		var group: Dictionary = groups[key]
		var times: String = " (×%d)" % group["count"] if group["count"] > 1 else ""
		lines.append("• " + group["reason"] + times)
	return lines

# ---------------- small helpers ----------------

func _heading(text: String) -> String:
	return "[color=%s][b]%s[/b][/color]" % [GOLD, text]

func _add_reason(groups: Dictionary, key: String, reason: String) -> void:
	if not groups.has(key):
		groups[key] = {"reason": reason, "count": 0}
	groups[key]["reason"] = reason                # keep the latest numbers
	groups[key]["count"] += 1

func _count(counts: Dictionary, key: String) -> void:
	counts[key] = counts.get(key, 0) + 1

func _sum(counts: Dictionary) -> int:
	var total := 0
	for value in counts.values():
		total += value
	return total

func _top_key(counts: Dictionary) -> String:
	var best := ""
	var best_count := -1
	for key in counts:
		if counts[key] > best_count:
			best = key
			best_count = counts[key]
	return best

func _pct(share: float) -> int:
	return int(round(share * 100.0))
