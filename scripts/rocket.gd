extends Area2D
## WIDE güçlendirmesi aktifken ateşlenen roket.
## Düşmana çarptığında BlastArea içindeki tüm yakın düşmanları alan hasarıyla yok eder.

@export var speed: float = 560.0
@export var explosion_scene: PackedScene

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
	if _exploded or not body.is_in_group("enemies"):
		return
	_explode(body)


func _explode(direct_hit: Node2D) -> void:
	_exploded = true

	# Doğrudan çarptığımız düşmana 3 hasar ver (Tankları ağır yaralar / yok eder).
	if is_instance_valid(direct_hit) and not direct_hit.is_queued_for_deletion():
		direct_hit.take_damage(3)

	# Patlama yarıçapı (BlastArea) içindeki diğer düşmanlara da 3 hasar ver!
	for body in blast_area.get_overlapping_bodies():
		if body != direct_hit and body.is_in_group("enemies") and is_instance_valid(body) and not body.is_queued_for_deletion():
			body.take_damage(3)

	if explosion_scene and get_tree().get_nodes_in_group("explosions").size() < 14:
		var explosion := explosion_scene.instantiate() as CPUParticles2D
		explosion.global_position = global_position
		explosion.scale = Vector2(0.85, 0.85)
		explosion.amount = 18
		explosion.lifetime = 0.26
		explosion.modulate = Color(1.0, 1.0, 1.0, 0.72)
		var flash := explosion.get_node_or_null("FlashLight") as PointLight2D
		if flash:
			flash.energy = 0.75
			flash.texture_scale = 1.15
		get_tree().current_scene.add_child.call_deferred(explosion)

	queue_free()


func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
	queue_free()
