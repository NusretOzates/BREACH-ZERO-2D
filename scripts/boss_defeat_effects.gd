extends Node2D

var _explosion_scene: PackedScene
var _explosion_sfx: AudioStreamPlayer
var _shake_camera: Callable


func play(wreck: Node2D, explosion_scene: PackedScene, explosion_sfx: AudioStreamPlayer, shake_camera: Callable) -> void:
	_explosion_scene = explosion_scene
	_explosion_sfx = explosion_sfx
	_shake_camera = shake_camera

	var wreck_transform := wreck.transform
	add_child(wreck)
	wreck.global_transform = wreck_transform

	var sequence := create_tween()
	sequence.tween_callback(_spawn_boss_explosion.bind(Vector2(-19, -13), 1.3, 0.6))
	sequence.tween_interval(0.25)
	sequence.tween_callback(_spawn_boss_explosion.bind(Vector2(17, 14), 1.6, 0.6))
	sequence.tween_interval(0.30)
	sequence.tween_callback(_spawn_boss_explosion.bind(Vector2(16, -19), 1.8, 0.6))
	sequence.tween_interval(0.40)
	sequence.tween_callback(wreck.hide)
	sequence.tween_callback(_spawn_boss_explosion.bind(Vector2.ZERO, 3.5, 0.55))
	sequence.tween_interval(0.55)
	await sequence.finished
	hide()
	queue_free()



func _spawn_boss_explosion(offset: Vector2, size: float, duration: float) -> void:
	if not is_inside_tree():
		return
	if _shake_camera.is_valid():
		_shake_camera.call(18.0 if offset == Vector2.ZERO else 6.0)
	if is_instance_valid(_explosion_sfx):
		_explosion_sfx.pitch_scale = 0.75 if offset == Vector2.ZERO else randf_range(0.9, 1.15)
		_explosion_sfx.play()
	if _explosion_scene:
		var explosion := _explosion_scene.instantiate() as CPUParticles2D
		explosion.position = offset
		explosion.scale = Vector2.ONE * size
		explosion.lifetime = duration
		add_child(explosion)

