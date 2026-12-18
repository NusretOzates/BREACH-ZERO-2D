class_name Bullet
extends Area2D
## Player-fired laser or overcharged plasma projectile.
## Supports Piercing and Ricochet upgrades using prebuilt visual nodes with zero runtime allocation.

## Forward travel speed in pixels per second.
@export var speed: float = 750.0

## Normalized travel direction assigned at spawn time.
var direction: Vector2 = Vector2.RIGHT
## Damage dealt per enemy impact.
var damage: int = 1
## Remaining enemies this projectile can pass through without despawning.
var pierce_left: int = 0
## Remaining automatic ricochet bounces toward the nearest unhit enemy.
var ricochet_left: int = 0
var _hit_ids: Array[int] = []
var _lifetime: float = 5.0


## Switches from base cyan laser to prebuilt plasma layers and applies [param tint] and [param scale_mult].
## Safe to call before adding the projectile to the scene tree.
func configure_visual(tint: Color, scale_mult: float = 1.0) -> void:
	if tint != Color.WHITE:
		var poly := get_node_or_null("Polygon2D") as CanvasItem
		if poly != null:
			poly.visible = false
		var outer := get_node_or_null("PlasmaOuter") as Polygon2D
		var core := get_node_or_null("PlasmaCore") as Polygon2D
		if outer != null and core != null:
			outer.color = Color(clampf(tint.r, 0.0, 1.0), clampf(tint.g, 0.0, 1.0), clampf(tint.b, 0.0, 1.0), 0.96)
			outer.visible = true
			core.visible = true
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
	if is_queued_for_deletion() or body.is_queued_for_deletion() or not body.is_in_group(&"enemies"):
		return
	var id := body.get_instance_id()
	if id in _hit_ids:
		return

	_hit_ids.append(id)
	if body.has_method(&"take_damage"):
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
	var best_dist_sq := INF
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not (node is Node2D):
			continue
		if node.get_instance_id() in _hit_ids:
			continue
		var enemy := node as Node2D
		var d2 := global_position.distance_squared_to(enemy.global_position)
		if d2 < best_dist_sq:
			best_dist_sq = d2
			best = enemy
	return best


func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
	queue_free()
