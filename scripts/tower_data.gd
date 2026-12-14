class_name TowerData
extends Resource

@export var tower_name: String = "Gunner"
@export var texture: Texture2D
@export var cost: int = 50
@export var tower_range: float = 96.0
@export var damage: int = 2
@export var fire_rate: float = 1.0       
@export var splash_radius: float = 0.0   
@export var head_texture: Texture2D
@export var icon: Texture2D
@export var projectile_texture: Texture2D
@export var projectile_speed: float = 300.0                    
@export var scene: PackedScene              

@export_group("Frost")
@export var slow_factor: float = 1.0        
@export var slow_duration: float = 0.0      

@export_group("Tesla")
@export var chain_count: int = 0            
@export var chain_range: float = 72.0       
@export var ignores_armor: bool = false

@export_group("Gold Mine")
@export var income: int = 0                 
@export var income_interval: float = 2.0    

@export_group("Upgrades")
@export var upgrade_costs: Array[int] = []        # cost of each upgrade; 2 entries = levels 1 → 2 → 3
@export var damage_per_level: int = 0
@export var fire_rate_per_level: float = 0.0
@export var range_per_level: float = 0.0
@export var chain_per_level: int = 0              # Tesla
@export var slow_per_level: float = 0.0           # Frost: slow factor drops by this; reaching 0 = stun
@export var slow_duration_per_level: float = 0.0  # Frost
@export var income_per_level: int = 0             # Gold mine
