class_name EnemyData
extends Resource

@export var enemy_name: String = "Slime"
@export var texture: Texture2D
@export var max_health: int = 10
@export var speed: float = 80.0
@export var armor: int = 0           # subtracted from every hit (minimum 1 damage)
@export var gold_reward: int = 10
@export var castle_damage: int = 1

@export_group("Animation")
@export var walk_sheet: Texture2D        # horizontal sprite sheet, one row; replaces `texture` when set
@export var frame_count: int = 1         # how many frames are in the sheet
@export var anim_fps: float = 8.0        # frames per second at normal walking speed
