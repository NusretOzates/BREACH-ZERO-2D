extends CPUParticles2D


func _ready() -> void:
	emitting = true
	finished.connect(queue_free)
	var flash_light: PointLight2D = get_node_or_null("FlashLight")
	if flash_light:
		var tw := create_tween()
		tw.tween_property(flash_light, "energy", 0.0, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
