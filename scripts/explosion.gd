extends CPUParticles2D


func _ready() -> void:
	add_to_group("explosions")
	emitting = true
	finished.connect(queue_free)
	# Emniyet temizleyicisi: pause/geçiş sırasında finished tetiklenmese bile asla orphan kalmasın
	get_tree().create_timer(lifetime + 0.45, false).timeout.connect(queue_free)
	var flash_light: PointLight2D = get_node_or_null("FlashLight")
	if flash_light:
		# WebGL'de aynı anda 10+ dinamik PointLight2D yığılmasını önle
		if get_tree().get_nodes_in_group("explosions").size() > 3:
			flash_light.visible = false
		else:
			var tw := create_tween()
			tw.tween_property(flash_light, "energy", 0.0, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
