extends Area2D
## Boss'ların ateşlediği kırmızı enerji mermisi.
## Oyuncuya çarptığında player.take_hit() çağırır ve yok olur.

@export var speed: float = 340.0

var direction: Vector2 = Vector2.RIGHT
var _lifetime: float = 6.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	_lifetime -= delta
	if _lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion() or body.is_queued_for_deletion():
		return
	if body.has_method("take_hit"):
		if body.take_hit():
			queue_free()


func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
	queue_free()
