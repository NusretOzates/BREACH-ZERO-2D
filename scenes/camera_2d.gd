extends Camera2D

var shake_strength: float = 0.0
var shake_decay: float = 10.0


func shake(amount: float) -> void:
	# Keep the stronger shake if two hits happen close together.
	shake_strength = maxf(shake_strength, amount)


func _process(delta: float) -> void:
	if shake_strength > 0.1:
		# Randomize camera offset each frame, then exponentially decay toward 0.
		offset = Vector2(
			randf_range(-shake_strength, shake_strength),
			randf_range(-shake_strength, shake_strength)
		)
		shake_strength = lerpf(shake_strength, 0.0, shake_decay * delta)
	else:
		shake_strength = 0.0
		offset = Vector2.ZERO
