extends Node

var damage_by_tower := {}
var kills_by_tower := {}
var built_by_tower := {}
var gold_by_tower := {}
var leaks_by_enemy := {}
var sold_by_tower := {}
var income_by_tower := {}
var boss_log: PackedStringArray = []         # readable one-line version of every boss decision
var boss_events: Array[Dictionary] = []      # the same decisions as data, for the end-screen report
var boss_appeared := false

# Every boss decision goes through here, so the text log and the structured log never disagree.
func record_boss_event(entry: Dictionary) -> void:
	boss_events.append(entry)
	boss_log.append(entry["text"])

# Gold sunk into the towers still standing (build cost + upgrades), by tower name.
# Sold towers are left out, unlike gold_by_tower, which counts everything ever spent.
func investment_by_tower() -> Dictionary:
	var result := {}
	for tower in get_tree().get_nodes_in_group("towers"):
		if tower.is_queued_for_deletion():
			continue                                 # sold this frame, about to disappear
		var tower_name: String = tower.data.tower_name
		result[tower_name] = result.get(tower_name, 0) + tower.total_spent
	return result

func top_investment() -> String:
	var invested := investment_by_tower()
	var best := "none"
	var best_gold := 0
	for tower_name in invested:
		if invested[tower_name] > best_gold:
			best = tower_name
			best_gold = invested[tower_name]
	return best

func investment_share(tower_name: String) -> float:
	var invested := investment_by_tower()
	var total := 0
	for gold in invested.values():
		total += gold
	if total == 0:
		return 0.0
	return float(invested.get(tower_name, 0)) / total

func record_income(tower: String, amount: int) -> void:
	income_by_tower[tower] = income_by_tower.get(tower, 0) + amount

func record_sell(tower: String, _refund: int) -> void:
	sold_by_tower[tower] = sold_by_tower.get(tower, 0) + 1

func record_damage(tower: String, amount: int) -> void:
	damage_by_tower[tower] = damage_by_tower.get(tower, 0) + amount

func record_kill(tower: String) -> void:
	kills_by_tower[tower] = kills_by_tower.get(tower, 0) + 1

func record_build(tower: String, cost: int) -> void:
	built_by_tower[tower] = built_by_tower.get(tower, 0) + 1
	gold_by_tower[tower] = gold_by_tower.get(tower, 0) + cost

func record_leak(enemy: String) -> void:
	leaks_by_enemy[enemy] = leaks_by_enemy.get(enemy, 0) + 1

func total_damage() -> int:
	var total := 0
	for value in damage_by_tower.values():
		total += value
	return total

func dominant_tower() -> String:
	var best := "none"
	var best_damage := 0
	for tower in damage_by_tower:
		if damage_by_tower[tower] > best_damage:
			best = tower
			best_damage = damage_by_tower[tower]
	return best

func report() -> String:
	var lines: PackedStringArray = ["== TELEMETRY (T to hide) =="]
	var total := total_damage()
	var towers := built_by_tower.keys()
	for tower in damage_by_tower:
		if tower not in towers:
			towers.append(tower)
	for tower in towers:
		var dmg: int = damage_by_tower.get(tower, 0)
		var pct := 100.0 * dmg / maxi(total, 1)
		lines.append("%s: %d dmg (%.0f%%)  %d kills  %d built  %d sold  %dg spent" % [
			tower, dmg, pct, kills_by_tower.get(tower, 0),
			built_by_tower.get(tower, 0), sold_by_tower.get(tower, 0), gold_by_tower.get(tower, 0)])
	var leaks: PackedStringArray = []
	for enemy in leaks_by_enemy:
		leaks.append("%s x%d" % [enemy, leaks_by_enemy[enemy]])
	lines.append("Leaks: " + (", ".join(leaks) if not leaks.is_empty() else "none"))
	for tower in income_by_tower:
		lines.append("%s income: %dg" % [tower, income_by_tower[tower]])
	lines.append("Dominant: " + dominant_tower())
	return "\n".join(lines)

var upgrades_by_tower := {}

func record_upgrade(tower: String, cost: int) -> void:
	upgrades_by_tower[tower] = upgrades_by_tower.get(tower, 0) + 1
	gold_by_tower[tower] = gold_by_tower.get(tower, 0) + cost     # "spent" now includes upgrades

func reset() -> void:
	for d in [damage_by_tower, kills_by_tower, built_by_tower, gold_by_tower,
			leaks_by_enemy, sold_by_tower, income_by_tower, upgrades_by_tower]:
		d.clear()
	boss_log.clear()
	boss_events.clear()
	boss_appeared = false
