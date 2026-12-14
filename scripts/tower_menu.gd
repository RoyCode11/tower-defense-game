extends PanelContainer

signal sell_requested(tower)

const PRIORITY_NAMES := ["First", "Last", "Strongest", "Weakest", "Closest", "Farthest"]

var tower: Tower = null

@onready var portrait: TextureRect = $VBox/Header/Portrait
@onready var name_label: Label = $VBox/Header/TitleBox/NameLabel
@onready var level_label: Label = $VBox/Header/TitleBox/LevelLabel
@onready var stats_label: RichTextLabel = $VBox/StatsLabel
@onready var priority_row: HBoxContainer = $VBox/PriorityRow
@onready var priority_label: Label = $VBox/PriorityRow/PriorityLabel
@onready var prev_button: Button = $VBox/PriorityRow/PrevButton
@onready var next_button: Button = $VBox/PriorityRow/NextButton
@onready var upgrade_button: Button = $VBox/ButtonsRow/UpgradeButton
@onready var sell_button: Button = $VBox/ButtonsRow/SellButton

func _ready() -> void:
	hide()
	prev_button.pressed.connect(_cycle_priority.bind(-1))
	next_button.pressed.connect(_cycle_priority.bind(1))
	upgrade_button.pressed.connect(_on_upgrade)
	sell_button.pressed.connect(_on_sell)
	GameState.gold_changed.connect(func(_g): refresh())      # re-check affordability live
	for b in [prev_button, next_button, upgrade_button, sell_button]:
		b.focus_mode = Control.FOCUS_NONE
	_paint(upgrade_button, Color(0.15, 0.5, 0.2))             # green (disabled = default gray)
	_paint(sell_button, Color(0.6, 0.15, 0.15))               # red, always

func open(t: Tower) -> void:
	tower = t
	refresh()
	show()
	reset_size()
	var pos := t.global_position + Vector2(28, -size.y / 2)
	if pos.x + size.x > 960:                                 # near the right edge: open on the left
		pos.x = t.global_position.x - 28 - size.x
	pos.y = clampf(pos.y, 4, 640 - size.y - 4)
	position = pos

func close() -> void:
	tower = null
	hide()

func refresh() -> void:
	if tower == null or not is_instance_valid(tower):
		close()
		return
	var d := tower.data
	var maxed := tower.level >= tower.max_level()
	portrait.texture = d.icon if d.icon else d.texture
	name_label.text = d.tower_name
	level_label.text = "Level %d / %d" % [tower.level, tower.max_level()]
	var now: Dictionary = tower.stats
	var nxt: Dictionary = now if maxed else tower.stats_at(tower.level + 1)
	stats_label.text = _stats_text(d, now, nxt, maxed)
	priority_row.visible = d.tower_range > 0.0               # gold mines don't target
	priority_label.text = PRIORITY_NAMES[tower.priority]
	if maxed:
		upgrade_button.text = "MAX"
		upgrade_button.disabled = true
	else:
		var cost := tower.upgrade_cost()
		upgrade_button.text = "Upgrade (%dg)" % cost
		upgrade_button.disabled = GameState.gold < cost
	sell_button.text = "Sell (+%dg)" % tower.sell_value()

func _stats_text(d: TowerData, now: Dictionary, nxt: Dictionary, maxed: bool) -> String:
	var lines: PackedStringArray = []
	if d.income > 0:
		lines.append(_line("Income", "%dg" % now["income"], "%dg" % nxt["income"], maxed))
		lines.append("Paid after each cleared wave" % d.income_interval)
		return "\n".join(lines)
	lines.append(_line("Damage", str(now["damage"]), str(nxt["damage"]), maxed))
	lines.append(_line("Fire rate", "%.1f/s" % now["fire_rate"], "%.1f/s" % nxt["fire_rate"], maxed))
	lines.append(_line("Range", str(int(now["range"])), str(int(nxt["range"])), maxed))
	if d.chain_count > 0:
		lines.append(_line("Targets", str(now["chain"] + 1), str(nxt["chain"] + 1), maxed))
	if d.slow_factor < 1.0:
		lines.append(_line("Effect", _slow_text(now), _slow_text(nxt), maxed))
	if d.ignores_armor:
		lines.append("Ignores armor")
	return "\n".join(lines)

func _slow_text(s: Dictionary) -> String:
	if s["slow"] <= 0.0:
		return "Stun %.1fs (bosses: slow)" % s["slow_time"]
	return "Slow %d%% %.1fs" % [int((1.0 - s["slow"]) * 100), s["slow_time"]]

func _line(label: String, cur: String, nxt: String, maxed: bool) -> String:
	if maxed or cur == nxt:
		return "%s: %s" % [label, cur]
	return "%s: %s → [color=#7CFC7C]%s[/color]" % [label, cur, nxt]

func _cycle_priority(dir: int) -> void:
	tower.priority = (tower.priority + dir + PRIORITY_NAMES.size()) % PRIORITY_NAMES.size()
	refresh()

func _on_upgrade() -> void:
	if tower.upgrade():
		refresh()

func _on_sell() -> void:
	var t := tower
	close()
	sell_requested.emit(t)

func _paint(button: Button, color: Color) -> void:
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = color.lightened(0.15) if state == "hover" else color
		style.set_corner_radius_all(4)
		style.set_content_margin_all(6)
		button.add_theme_stylebox_override(state, style)
