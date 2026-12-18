class_name Enemy
extends CharacterBody2D
## Basic space enemy ship that chases the player and explodes when its HP reaches zero.
## Shared by both fast Drone enemies and durable Tank enemies via Inspector exports.

## Emitted immediately after queueing deletion when HP drops to zero or below.
signal defeated(death_position: Vector2, score_value: int)

## Global cap on active space enemies (group &"enemies") to keep combat readable and performant.
const MAX_ACTIVE_ENEMIES: int = 36

## Movement speed toward the target in pixels per second.
@export var speed: float = 150.0
## Starting and maximum hit points for this enemy instance.
@export var max_hp: int = 1
## Score points awarded when this enemy is destroyed.
@export var score_value: int = 1

var hp: int = 1
var target: Node2D = null
var _flash_tween: Tween = null


func _ready() -> void:
	hp = max_hp


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(target):
		return

	var to_target := target.global_position - global_position
	var direction := to_target.normalized() if to_target.length_squared() > 0.001 else Vector2.ZERO
	velocity = direction * speed
	move_and_slide()
	if to_target.length_squared() > 0.001:
		look_at(target.global_position)


## Applies [param amount] damage, flashing white on survival or freeing and emitting [signal defeated].
func take_damage(amount: int = 1) -> void:
	if is_queued_for_deletion():
		return

	hp -= amount
	if hp <= 0:
		queue_free()
		defeated.emit(global_position, score_value)
	else:
		if is_instance_valid(_flash_tween):
			_flash_tween.kill()
		modulate = Color(2.4, 2.4, 2.4, 1.0)
		_flash_tween = create_tween()
		_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.12)
