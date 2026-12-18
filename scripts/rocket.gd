class_name Rocket
extends Area2D
## Explosive player projectile fired during Rocket Volley pickups or via the Rocket Core upgrade.
## Detonates on enemy contact, dealing area damage to every space enemy inside [member blast_area].

## Forward travel speed in pixels per second.
@export var speed: float = 560.0
## Damage applied to both the direct target and every enemy caught inside the blast radius.
@export var blast_damage: int = 3
## Optional particle scene spawned at the detonation position (capped by [constant Explosion.MAX_ACTIVE_EXPLOSIONS]).
@export var explosion_scene: PackedScene

## Normalized travel direction assigned at spawn time.
var direction: Vector2 = Vector2.RIGHT
var _exploded: bool = false
var _lifetime: float = 5.0

@onready var blast_area: Area2D = $BlastArea


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	_lifetime -= delta
	if _lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if _exploded or is_queued_for_deletion() or body.is_queued_for_deletion() or not body.is_in_group(&"enemies"):
		return
	_explode(body)


func _explode(direct_hit: Node2D) -> void:
	_exploded = true

	if is_instance_valid(direct_hit) and not direct_hit.is_queued_for_deletion() and direct_hit.has_method(&"take_damage"):
		direct_hit.take_damage(blast_damage)

	for body: Node2D in blast_area.get_overlapping_bodies():
		if body != direct_hit and is_instance_valid(body) and not body.is_queued_for_deletion() and body.is_in_group(&"enemies") and body.has_method(&"take_damage"):
			body.take_damage(blast_damage)

	var root := get_tree().current_scene
	if explosion_scene != null and root != null and get_tree().get_node_count_in_group(&"explosions") < Explosion.MAX_ACTIVE_EXPLOSIONS:
		var explosion := explosion_scene.instantiate() as CPUParticles2D
		if explosion != null:
			explosion.global_position = global_position
			explosion.scale = Vector2(0.85, 0.85)
			explosion.amount = 18
			explosion.lifetime = 0.26
			explosion.modulate = Color(1.0, 1.0, 1.0, 0.72)
			var flash := explosion.get_node_or_null("FlashLight") as PointLight2D
			if flash != null:
				flash.energy = 0.75
				flash.texture_scale = 1.15
			root.add_child.call_deferred(explosion)

	queue_free()


func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
	queue_free()
