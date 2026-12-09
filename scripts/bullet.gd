extends Area2D
## Oyuncunun ateşlediği mermi.
## Piercing (delme) ve Ricochet (sekme) ödüllerini destekler.

@export var speed: float = 750.0

var direction: Vector2 = Vector2.RIGHT
var pierce_left: int = 0
var ricochet_left: int = 0
var _hit_ids: Array[int] = []
var _lifetime: float = 5.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	_lifetime -= delta
	if _lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion() or body.is_queued_for_deletion() or not body.is_in_group("enemies"):
		return
	var id := body.get_instance_id()
	if id in _hit_ids:
		return

	_hit_ids.append(id)
	body.take_damage()

	if ricochet_left > 0:
		var next_target := _find_nearest_enemy()
		if next_target != null:
			ricochet_left -= 1
			var to_next := next_target.global_position - global_position
			if to_next.length_squared() > 0.001:
				direction = to_next.normalized()
				rotation = direction.angle()
			return

	if pierce_left > 0:
		pierce_left -= 1
		return

	queue_free()


func _find_nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.is_queued_for_deletion():
			continue
		if e.get_instance_id() in _hit_ids:
			continue
		var d := global_position.distance_to(e.global_position)
		if d < best_dist:
			best_dist = d
			best = e
	return best


func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
	queue_free()
