extends CharacterBody2D
## Düşman gemisi.
## `max_hp` ve `score_value` Inspector üzerinden ayarlanabildiği için
## hem hızlı dronlar hem de çok canlı Tank düşmanlar aynı scripti paylaşır.

signal defeated(death_position: Vector2, score_value: int)

@export var speed: float = 150.0
@export var max_hp: int = 1
@export var score_value: int = 1

var hp: int
var target: Node2D = null
var _flash_tween: Tween = null


func _ready() -> void:
	hp = max_hp


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(target):
		return

	var direction := (target.global_position - global_position).normalized()
	velocity = direction * speed
	move_and_slide()
	look_at(target.global_position)


func take_damage(amount: int = 1) -> void:
	if is_queued_for_deletion():
		return

	hp -= amount
	if hp <= 0:
		queue_free()
		defeated.emit(global_position, score_value)
	else:
		# Vurulunca kısa beyaz parlama (Hit-flash).
		if _flash_tween:
			_flash_tween.kill()
		modulate = Color(2.4, 2.4, 2.4, 1.0)
		_flash_tween = create_tween()
		_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.12)
