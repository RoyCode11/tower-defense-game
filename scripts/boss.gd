class_name Boss
extends Enemy

enum State { ENTERING, ADVANCING, CASTING, PHASE_TRANSITION, ENRAGED, DEAD }

const ABILITIES := ["summon", "speed_burst", "disable_towers", "resist"]
const RESIST_DURATION := 6.0
const RESIST_FACTOR := 0.5        
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const SUMMON_POOL := {
	"Slime": preload("res://data/slime.tres"),
	"Runner": preload("res://data/runner.tres"),
	"Armored": preload("res://data/armored.tres"),
	"Swarm": preload("res://data/swarm.tres"),
}
const SUMMON_MESSAGES := {
	"Armored": "Armored slimes shrug off your rapid fire!",
	"Runner": "Runners scatter to dodge your blasts!",
	"Swarm": "A swarm floods past your slowing towers!",
	"Slime": "The Amalgam splits apart!",
}
# The second half of the "behaviour -> response" sentences in the end-screen report
const ABILITY_RESPONSES := {
	"summon": "called in minions",
	"speed_burst": "surged forward to outrun your towers",
	"disable_towers": "jammed your nearest towers",
	"resist": "hardened against them",
}
const SUMMON_RESPONSES := {
	"Armored": "Armored slimes that shrug off weak hits",
	"Runner": "spread-out Runners to dodge splash and chains",
	"Swarm": "a Swarm to flood past your slowing towers",
	"Slime": "extra Slimes",
}
const ENEMY_PLURALS := {"Slime": "Slimes", "Runner": "Runners", "Armored": "Armored slimes", "Swarm": "Swarm slimes"}


@export var ability_cooldown := 6.0
@export var cast_time := 1.0
@export var force_ability := ""          
@onready var state_label: Label = $StateLabel

var state: State = State.ENTERING
var state_timer := 0.0
var ability_timer := 0.0
var phase := 1
var pending_ability := ""
var invulnerable := false
var boost_timer := 0.0
var last_ability := ""
var resist_timer := 0.0
var resisted_tower := ""
var damage_taken := {}                   # damage by tower name, THIS fight only
var pending_entry: Dictionary = {}       # log entry of the ability being cast, marked "used" when it fires

func _ready() -> void:
	scales_with_waves = false
	super._ready()
	Telemetry.boss_appeared = true
	min_slow_factor = 0.5

# ---------------- the state machine ----------------

func _process(delta: float) -> void:
	state_label.text = "%s  P%d" % [State.keys()[state], phase]
	state_timer -= delta

	if boost_timer > 0.0:
		boost_timer -= delta
		if boost_timer <= 0.0:
			speed = _base_speed()

	if resist_timer > 0.0:
		resist_timer -= delta
		if resist_timer <= 0.0:
			resisted_tower = ""
			queue_redraw()

	match state:
		State.ENTERING:
			if state_timer <= 0.0:
				_enter_state(State.ADVANCING)
		State.ADVANCING, State.ENRAGED:
			_move(delta)
			ability_timer -= delta
			if ability_timer <= 0.0:
				_enter_state(State.CASTING)
		State.CASTING:
			if state_timer <= 0.0:
				_use_ability(pending_ability)
				_enter_state(_moving_state())
		State.PHASE_TRANSITION:
			if state_timer <= 0.0:
				_enter_state(_moving_state())
		State.DEAD:
			pass

func _enter_state(new_state: State) -> void:
	print("[Boss] -> %s  | phase %d | hp %d/%d" % [State.keys()[new_state], phase, health, max_health])
	state = new_state
	invulnerable = (new_state == State.PHASE_TRANSITION)
	match new_state:
		State.ENTERING:
			state_timer = 2.0
			GameState.announce("The Amalgam has arrived!")
		State.CASTING:
			state_timer = cast_time
			pending_ability = _choose_ability()
			ability_timer = ability_cooldown * (0.5 if phase == 3 else 1.0)
			var pulse := create_tween()              # telegraph: swell up before acting
			pulse.tween_property(sprite, "scale", Vector2(1.25, 1.25), cast_time / 2)
			pulse.tween_property(sprite, "scale", Vector2.ONE, cast_time / 2)
		State.PHASE_TRANSITION:
			state_timer = 1.5
			GameState.announce("The Amalgam grows stronger!" if phase == 2 else "The Amalgam is enraged!")
		State.DEAD:
			remove_from_group("enemies")             # towers stop targeting it immediately
			GameState.announce("The Amalgam is defeated!")
			var fade := create_tween()
			fade.tween_property(self, "modulate:a", 0.0, 1.0)
			fade.tween_callback(queue_free)

func _moving_state() -> State:
	return State.ENRAGED if phase == 3 else State.ADVANCING

func _base_speed() -> float:
	return data.speed * (1.5 if phase == 3 else 1.0)

# ---------------- damage and phases ----------------

func take_damage(amount: int, source: String = "", ignore_armor: bool = false) -> void:
	if invulnerable or state == State.DEAD:
		return
	if source != "":
		damage_taken[source] = damage_taken.get(source, 0) + amount
	if resist_timer > 0.0 and source == resisted_tower:
		amount = maxi(int(amount * RESIST_FACTOR), 1)
	super.take_damage(amount, source, ignore_armor)
	_check_phase()

func _check_phase() -> void:
	if health <= 0:
		return
	var ratio := float(health) / max_health
	var new_phase := 1
	if ratio <= 0.33:
		new_phase = 3
	elif ratio <= 0.66:
		new_phase = 2
	if new_phase > phase:
		phase = new_phase
		speed = _base_speed()
		_enter_state(State.PHASE_TRANSITION)

func _die() -> void:
	_enter_state(State.DEAD)                     # instead of vanishing instantly like a normal enemy

# ---------------- abilities ----------------

func _choose_ability() -> String:
	var choice := force_ability
	var scores := {}
	var cause := "forced"
	var reason := "force_ability was set, so the boss used %s (testing only)." % choice
	if choice == "":
		scores = _ability_scores()
		if scores.has(last_ability):
			scores[last_ability] *= 0.5              # avoid the same move twice in a row
		choice = _top_key(scores)
		cause = _biggest_term(_ability_terms()[choice])
		reason = _ability_reason(choice, cause)
	last_ability = choice
	var parts: PackedStringArray = []
	for k in scores:
		parts.append("%s %.1f" % [k, scores[k]])
	pending_entry = {
		"phase": phase, "type": "ability", "choice": choice, "scores": scores,
		"cause": cause, "reason": reason,
		"used": false,                               # a phase change can cancel the cast; _use_ability flips this
		"text": "Phase %d: chose %s (%s)" % [phase, choice, ", ".join(parts)],
	}
	_record(pending_entry)
	return choice

# What each player behaviour adds to each ability's score. Kept apart from _ability_scores
# so the report can tell WHICH behaviour made the boss pick an ability.
func _ability_terms() -> Dictionary:
	var top := _top_attacker()
	return {
		"summon": {"Gunner": 2.0 * _damage_share("Gunner"), "mines": 1.0 if _mine_income() >= 200 else 0.0},
		"speed_burst": {
			"Frost Tower": 3.0 * _damage_share("Frost Tower"),
			"Runner leaks": 2.0 * _leak_share("Runner"),
			"slowed": 1.5 if slow_factor < 1.0 else 0.0,
		},
		"disable_towers": {"clustered": 0.4 * _towers_near(160.0)},
		"resist": {top: 4.0 * maxf(_fight_share(top) - 0.4, 0.0)},
	}

func _ability_scores() -> Dictionary:
	var terms := _ability_terms()
	var scores := {}
	for ability in terms:
		scores[ability] = 1.0 + _sum(terms[ability])     # every ability starts from a base of 1
	if resist_timer > 0.0 or _top_attacker() == "":
		scores["resist"] = 0.0                       # already resisting, or nobody to resist yet
	return scores

func _ability_reason(choice: String, cause: String) -> String:
	var response: String = ABILITY_RESPONSES[choice]
	match cause:
		"":
			return "Nothing in your defense stood out yet -> the boss %s." % response
		"mines":
			return "Your gold mines earned %dg -> the boss %s." % [_mine_income(), response]
		"Runner leaks":
			return "Runners made up %d%% of your leaks -> the boss %s." % [_pct(_leak_share("Runner")), response]
		"slowed":
			return "Your towers had the boss slowed -> it %s." % response
		"clustered":
			return "%d of your towers were packed near the boss -> it %s." % [_towers_near(160.0), response]
	# Anything else is a tower name
	if choice == "resist":
		return "%ss dealt %d%% of the damage to the boss -> it %s." % [cause, _pct(_fight_share(cause)), response]
	return "%ss dealt %d%% of your damage -> the boss %s." % [cause, _pct(_damage_share(cause)), response]

func _record(entry: Dictionary) -> void:
	Telemetry.record_boss_event(entry)
	print("[Boss] ", entry["text"])

func _use_ability(ability: String) -> void:
	pending_entry["used"] = true                     # same Dictionary as in Telemetry.boss_events
	match ability:
		"summon":
			_summon_minions(3 + phase)
		"speed_burst":
			_speed_burst(3.0)
		"disable_towers":
			_disable_towers(phase, 4.0)
		"resist":
			_resist()

func _resist() -> void:
	resisted_tower = _top_attacker()
	if resisted_tower == "":
		return
	resist_timer = RESIST_DURATION
	GameState.announce("The Amalgam hardens against your %s!" % resisted_tower)
	queue_redraw()
	var share := _fight_share(resisted_tower)
	_record({
		"phase": phase, "type": "resist", "choice": resisted_tower, "share": share,
		"reason": "%ss dealt %d%% of the damage to the boss -> it took half damage from them for %d s." % [
			resisted_tower, _pct(share), int(RESIST_DURATION)],
		"text": "Phase %d: resisted %s (%d%% of fight damage)" % [phase, resisted_tower, _pct(share)],
	})

func _draw() -> void:
	if resist_timer > 0.0:
		draw_arc(Vector2.ZERO, 34.0, 0, TAU, 32, Color(0.7, 0.4, 1.0, 0.8), 3.0)   # purple shield ring

func _summon_minions(count: int) -> void:
	var scores := _summon_scores()
	var top := _top_key(scores)
	var greedy := _mine_income() >= 200
	if greedy:
		count += 2
	var msg: String = SUMMON_MESSAGES[top]
	if greedy:
		msg += " Your gold draws a bigger horde!"
	GameState.announce(msg)

	var offset := 0.0
	for i in count:
		var kind := _weighted_pick(scores)
		var minion = ENEMY_SCENE.instantiate()
		minion.data = SUMMON_POOL[kind]
		get_parent().add_child(minion)
		offset += 40.0 if kind == "Runner" else 14.0   # runners spread out: no splash or chain combos
		minion.progress = maxf(progress - offset, 0.0)
	var cause := _biggest_term(_summon_terms()[top])
	_record({
		"phase": phase, "type": "summon", "choice": top, "count": count, "scores": scores,
		"cause": cause, "reason": _summon_reason(top, cause),
		"greedy": greedy, "mine_income": _mine_income(),
		"text": "Phase %d: summoned %d, favoring %s" % [phase, count, top],
	})

# What each player behaviour adds to each minion type's score ("leak" = that type leaking).
func _summon_terms() -> Dictionary:
	var gunner := _damage_share("Gunner")
	var cannon := _damage_share("Cannon")
	var frost := _damage_share("Frost Tower")
	var tesla := _damage_share("Tesla")
	return {
		"Slime": {"leak": 2.0 * _leak_share("Slime")},
		"Armored": {"Gunner": 3.0 * gunner, "Frost Tower": 1.0 * frost, "leak": 2.0 * _leak_share("Armored")},
		"Runner": {"Cannon": 3.0 * cannon, "Tesla": 2.0 * tesla, "leak": 2.0 * _leak_share("Runner")},
		"Swarm": {"Frost Tower": 3.0 * frost, "Gunner": 1.0 * gunner, "leak": 2.0 * _leak_share("Swarm")},
	}

func _summon_scores() -> Dictionary:
	var terms := _summon_terms()
	var scores := {}
	for kind in terms:
		scores[kind] = 1.0 + _sum(terms[kind])
	return scores

func _summon_reason(kind: String, cause: String) -> String:
	var response: String = SUMMON_RESPONSES[kind]
	match cause:
		"":
			return "Nothing in your defense stood out -> the boss summoned %s." % response
		"leak":
			return "%s made up %d%% of your leaks -> the boss summoned more of them." % [
				ENEMY_PLURALS[kind], _pct(_leak_share(kind))]
	return "%ss dealt %d%% of your damage -> the boss summoned %s." % [cause, _pct(_damage_share(cause)), response]

func _damage_share(tower_name: String) -> float:
	var total := Telemetry.total_damage()
	if total == 0:
		return 0.0
	return float(Telemetry.damage_by_tower.get(tower_name, 0)) / total

func _leak_share(enemy_name: String) -> float:
	var total := 0
	for v in Telemetry.leaks_by_enemy.values():
		total += v
	if total == 0:
		return 0.0
	return float(Telemetry.leaks_by_enemy.get(enemy_name, 0)) / total

func _mine_income() -> int:
	var total := 0
	for v in Telemetry.income_by_tower.values():
		total += v
	return total

func _weighted_pick(scores: Dictionary) -> String:
	var total := 0.0
	for k in scores:
		total += scores[k]
	var roll := randf() * total
	for k in scores:
		roll -= scores[k]
		if roll <= 0.0:
			return k
	return scores.keys()[0]

func _sum(terms: Dictionary) -> float:
	var total := 0.0
	for k in terms:
		total += terms[k]
	return total

# The key of the term that added the most to a score, or "" if nothing added anything.
func _biggest_term(terms: Dictionary) -> String:
	var best := _top_key(terms)
	return best if terms.get(best, 0.0) > 0.0 else ""

func _pct(share: float) -> int:
	return int(round(share * 100.0))

func _top_key(scores: Dictionary) -> String:
	var best := ""
	var best_score := -1.0
	for k in scores:
		if scores[k] > best_score:
			best = k
			best_score = scores[k]
	return best
func _speed_burst(duration: float) -> void:
	GameState.announce("The Amalgam surges forward!")
	speed = _base_speed() * 2.0
	boost_timer = duration

func _disable_towers(count: int, duration: float) -> void:
	GameState.announce("The Amalgam jams your towers!")
	var towers := get_tree().get_nodes_in_group("towers")
	towers.sort_custom(func(a, b): return global_position.distance_to(a.global_position) < global_position.distance_to(b.global_position))
	for i in mini(count, towers.size()):
		towers[i].disable(duration)
		
func _top_attacker() -> String:
	# Who is hurting the boss most in THIS fight; before any hits, fall back to whole-game telemetry
	if damage_taken.is_empty():
		var dominant := Telemetry.dominant_tower()
		return "" if dominant == "none" else dominant
	return _top_key(damage_taken)

func _fight_share(tower_name: String) -> float:
	var total := 0
	for v in damage_taken.values():
		total += v
	if total < 30:                                   # too little fight data yet: use whole-game share
		return _damage_share(tower_name)
	return float(damage_taken.get(tower_name, 0)) / total

func _towers_near(radius: float) -> int:
	var count := 0
	for t in get_tree().get_nodes_in_group("towers"):
		if t.data.tower_range > 0.0 and t.is_processing() \
				and global_position.distance_to(t.global_position) <= radius:
			count += 1                               # active attacking towers only (no mines, no jammed ones)
	return count
