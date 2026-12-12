extends Area2D
## Oyuncunun ateşlediği mermi.
## Piercing (delme) ve Ricochet (sekme) ödüllerini destekler.

@export var speed: float = 750.0

var direction: Vector2 = Vector2.RIGHT
var damage: int = 1
var pierce_left: int = 0
var ricochet_left: int = 0
var _hit_ids: Array[int] = []
var _lifetime: float = 5.0


func configure_visual(tint: Color, scale_mult: float = 1.0) -> void:
	if tint != Color.WHITE:
		# Cyan tabanlı mermi gövdesini gizleyip gerçek altın/magenta plazma çekirdeği bindiriyoruz!
		var poly := get_node_or_null("Polygon2D") as CanvasItem
		if poly:
			poly.visible = false
		var spr := get_node_or_null("Sprite2D") as CanvasItem
		if spr:
			spr.visible = false
		var outer := Polygon2D.new()
		outer.polygon = PackedVector2Array([
			Vector2(11, 0), Vector2(4, -4.5), Vector2(-10, -3.0),
			Vector2(-12, 0), Vector2(-10, 3.0), Vector2(4, 4.5)
		])
		outer.color = Color(clampf(tint.r, 0.0, 1.0), clampf(tint.g, 0.0, 1.0), clampf(tint.b, 0.0, 1.0), 0.96)
		add_child(outer)

		var core := Polygon2D.new()
		core.polygon = PackedVector2Array([
			Vector2(8, 0), Vector2(2, -2.0), Vector2(-8, -1.3),
			Vector2(-8, 1.3), Vector2(2, 2.0)
		])
		core.color = Color(1.0, 0.97, 0.88, 1.0)
		add_child(core)
	if not is_equal_approx(scale_mult, 1.0):
		scale *= scale_mult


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
	body.take_damage(damage)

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
