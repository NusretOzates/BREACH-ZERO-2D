class_name Pickup
extends Area2D
## Collectible space power-up crate supporting Health, Rapid Fire, and Rocket Volley modes.
## Pulses its visual sprite (without scaling the physics shape) and despawns after its timer expires.

## Available power-up effects granted when collected by the player ship.
enum Type { HEALTH, RAPID_FIRE, WIDE_BULLET }

const TEX_HEALTH := preload("res://assets/sprites/space/pickup_health.png")
const TEX_RAPID_FIRE := preload("res://assets/sprites/space/pickup_rapid_fire.png")
const TEX_ROCKETS := preload("res://assets/sprites/space/pickup_rockets.png")

## Power-up variant represented by this pickup instance.
@export var type: Type = Type.HEALTH

var _time: float = 0.0
var _base_sprite_scale: Vector2 = Vector2.ONE

@onready var sprite: Sprite2D = $Sprite2D
@onready var despawn_timer: Timer = $DespawnTimer


func _ready() -> void:
	_base_sprite_scale = sprite.scale
	body_entered.connect(_on_body_entered)
	despawn_timer.timeout.connect(queue_free)
	_apply_visuals()


func _process(delta: float) -> void:
	_time += delta
	var pulse := 1.0 + 0.08 * sin(_time * 6.0)
	sprite.scale = _base_sprite_scale * pulse


func _apply_visuals() -> void:
	match type:
		Type.HEALTH:
			sprite.texture = TEX_HEALTH
		Type.RAPID_FIRE:
			sprite.texture = TEX_RAPID_FIRE
		Type.WIDE_BULLET:
			sprite.texture = TEX_ROCKETS


func _on_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion() or body.is_queued_for_deletion():
		return
	if body.has_method(&"apply_pickup"):
		queue_free()
		body.apply_pickup(type)
