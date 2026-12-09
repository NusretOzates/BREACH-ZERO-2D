class_name Pickup
extends Area2D
## Haritada rastgele beliren güçlendirme kutusu.
## Tek sahne üzerinden `enum Type` ile 3 farklı kutu tipini yönetir.

enum Type { HEALTH, RAPID_FIRE, WIDE_BULLET }

const TEX_HEALTH := preload("res://assets/sprites/space/pickup_health.png")
const TEX_RAPID_FIRE := preload("res://assets/sprites/space/pickup_rapid_fire.png")
const TEX_ROCKETS := preload("res://assets/sprites/space/pickup_rockets.png")

@export var type: Type = Type.HEALTH

@onready var sprite: Sprite2D = $Sprite2D
@onready var despawn_timer: Timer = $DespawnTimer

var _time: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	despawn_timer.timeout.connect(queue_free)
	_apply_visuals()


func _process(delta: float) -> void:
	# Dikkat çekmesi için hafif nabız (büyüyüp küçülme) animasyonu.
	_time += delta
	var pulse := 1.0 + 0.08 * sin(_time * 6.0)
	scale = Vector2.ONE * pulse


func _apply_visuals() -> void:
	match type:
		Type.HEALTH:
			sprite.texture = TEX_HEALTH
		Type.RAPID_FIRE:
			sprite.texture = TEX_RAPID_FIRE
		Type.WIDE_BULLET:
			sprite.texture = TEX_ROCKETS


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("apply_pickup"):
		body.apply_pickup(type)
		queue_free()
