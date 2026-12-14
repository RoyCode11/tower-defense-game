extends Node2D

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const TOWER_SCENE := preload("res://scenes/tower.tscn")
const BOSS_SCENE := preload("res://scenes/boss.tscn")
const BOSS_DATA := preload("res://data/boss.tres")
# preload loads the script directly, so it works even before the editor has registered a class_name
const ThreatPathfinder := preload("res://scripts/threat_pathfinder.gd")
const GRASS := Vector2i(0, 0)        # positions in tileset.png
const BUILD_PAD := Vector2i(2, 0)    # old pads still count as buildable
const TREE := Vector2i(0, 1)
const ROCK := Vector2i(1, 1)
const WAVE_BONUS_BASE := 20
const WAVE_BONUS_PER_WAVE := 5 

var enemies := {
	"slime": preload("res://data/slime.tres"),
	"runner": preload("res://data/runner.tres"),
	"armored": preload("res://data/armored.tres"),
	"swarm": preload("res://data/swarm.tres"),
}

var waves := [
	[{"type": "slime", "count": 8, "interval": 1.2}],
	[{"type": "slime", "count": 12, "interval": 1.0}],
	[{"type": "slime", "count": 8, "interval": 1.0}, {"type": "runner", "count": 6, "interval": 0.8}],
	[{"type": "slime", "count": 10, "interval": 0.9}, {"type": "armored", "count": 5, "interval": 2.5}],
	[{"type": "swarm", "count": 15, "interval": 0.4}, {"type": "runner", "count": 6, "interval": 0.7}],
	[{"type": "slime", "count": 12, "interval": 0.8}, {"type": "armored", "count": 6, "interval": 2.0}],
	[{"type": "runner", "count": 10, "interval": 0.5}, {"type": "swarm", "count": 12, "interval": 0.4}],
	[{"type": "armored", "count": 8, "interval": 1.5}, {"type": "slime", "count": 12, "interval": 0.7}],
	[{"type": "swarm", "count": 18, "interval": 0.3}, {"type": "runner", "count": 8, "interval": 0.6}, {"type": "armored", "count": 6, "interval": 1.8}],
	[{"type": "runner", "count": 12, "interval": 0.5}, {"type": "armored", "count": 8, "interval": 1.5}, {"type": "swarm", "count": 25	, "interval": 0.3}],
]

@onready var lanes := [$TopLane, $BottomLane]
@onready var ground: TileMapLayer = $Ground
@onready var start_button: Button = $HUD/StartWaveButton
@onready var decor: TileMapLayer = $Decor
@onready var ghost: Node2D = $Ghost
@onready var tower_menu = $HUD/TowerMenu

var next_lane := 0
var occupied := {}
var wave_index := 0
var wave_running := false
var selected_placed: Node2D = null       # the placed tower whose range is showing

func _ready() -> void:
	GameState.reset()
	Telemetry.reset()
	start_button.pressed.connect(start_next_wave)
	GameState.set_wave(0, waves.size())
	tower_menu.sell_requested.connect(_sell_tower)

func start_next_wave() -> void:
	if wave_running:
		return
	if wave_index >= waves.size():
		_start_boss_fight()
		return
	wave_running = true
	GameState.wave_running = true
	var tier := floori(wave_index / 3.0)            # 0 for waves 1-3, 1 for 4-6, ...
	GameState.enemy_hp_multiplier = 1.0 + 0.15 * tier
	if tier > 0 and wave_index % 3 == 0:
		GameState.announce("Enemies grow tougher! (+%d%% HP)" % (15 * tier))
	start_button.disabled = true
	GameState.set_wave(wave_index + 1, waves.size())

	for group in waves[wave_index]:
		for i in group["count"]:
			_spawn_enemy(enemies[group["type"]])
			await get_tree().create_timer(group["interval"], false).timeout

	while not get_tree().get_nodes_in_group("enemies").is_empty():
		await get_tree().create_timer(0.5, false).timeout

	wave_running = false
	GameState.wave_running = false
	wave_index += 1
	var bonus := WAVE_BONUS_BASE + WAVE_BONUS_PER_WAVE * wave_index
	GameState.gold += bonus
	GameState.announce("Wave %d cleared! +%d gold" % [wave_index, bonus])
	GameState.wave_completed.emit(wave_index)       # gold mines pay out
	start_button.disabled = false
	if wave_index >= waves.size():
		start_button.text = "Summon Boss"
		GameState.announce("Something big is coming...")

func _start_boss_fight() -> void:
	wave_running = true
	GameState.wave_running = true
	start_button.disabled = true
	var boss = BOSS_SCENE.instantiate()
	boss.data = BOSS_DATA
	# Threat-weighted A* picks the route that avoids the strongest defenses (see threat_pathfinder.gd)
	var route := ThreatPathfinder.new(ground, lanes).build_boss_path(self, $Portal.global_position, $Castle.global_position)
	if route == null:
		push_warning("Boss A* found no route; falling back to a random lane")
		route = lanes.pick_random()
	route.add_child(boss)
	while not get_tree().get_nodes_in_group("enemies").is_empty():
		await get_tree().create_timer(0.5, false).timeout
	wave_running = false
	GameState.wave_running = false
	GameState.game_over.emit(true)
	get_tree().paused = true

func _spawn_enemy(data: EnemyData) -> void:
	var enemy := ENEMY_SCENE.instantiate()
	enemy.data = data
	lanes[next_lane].add_child(enemy)
	next_lane = (next_lane + 1) % lanes.size()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	var cell := ground.local_to_map(ground.get_local_mouse_position())
	if event.button_index == MOUSE_BUTTON_LEFT:
		if occupied.has(cell):
			_select_placed(occupied[cell])       # clicked a tower: show its range (menu comes next)
		elif GameState.selected_tower:
			_select_placed(null)
			_try_build(cell)                     # build mode: place the selected tower
		else:
			_select_placed(null)                 # nothing selected: just clear the selection
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		_try_sell(cell)

func _try_build(cell: Vector2i) -> void:
	if not _can_build(cell):
		return
	var data: TowerData = GameState.selected_tower
	if not GameState.spend(data.cost):
		print("Not enough gold")
		return
	Telemetry.record_build(data.tower_name, data.cost)   
	var scene: PackedScene = data.scene if data.scene else TOWER_SCENE
	var tower = scene.instantiate()
	tower.data = data
	tower.cell = cell
	tower.position = ground.to_global(ground.map_to_local(cell))
	add_child(tower)
	occupied[cell] = tower
	
func _try_sell(cell: Vector2i) -> void:
	if occupied.has(cell):
		_sell_tower(occupied[cell])                 
	
func _can_build(cell: Vector2i) -> bool:
	if occupied.has(cell):
		return false                                   # already a tower here
	var tile := ground.get_cell_atlas_coords(cell)
	if tile != GRASS and tile != BUILD_PAD:
		return false                                   # path, or off the map
	var deco := decor.get_cell_atlas_coords(cell)
	if deco == TREE or deco == ROCK:
		return false                                   # obstacles block building
	return true

func _process(_delta: float) -> void:
	var data: TowerData = GameState.selected_tower
	if data == null:
		ghost.hide()
		return
	var cell := ground.local_to_map(ground.get_local_mouse_position())
	if ground.get_cell_source_id(cell) == -1:
		ghost.hide()
		return
	var ok := _can_build(cell) and GameState.gold >= data.cost
	ghost.show_at(ground.to_global(ground.map_to_local(cell)), data.texture, data.tower_range, ok)

func _select_placed(tower) -> void:
	if is_instance_valid(selected_placed):
		selected_placed.set_selected(false)
	selected_placed = tower
	if tower:
		tower.set_selected(true)
		tower_menu.open(tower)
	else:
		tower_menu.close()
		
func _sell_tower(tower) -> void:
	var refund: int = tower.sell_value()
	GameState.gold += refund
	Telemetry.record_sell(tower.data.tower_name, refund)
	DamageNumber.spawn(self, tower.global_position, "+%d" % refund, Color(1, 0.85, 0.2), 16)
	occupied.erase(tower.cell)
	if tower == selected_placed:
		_select_placed(null)
	tower.queue_free()

  
