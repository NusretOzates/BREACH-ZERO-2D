class_name Explosion
extends CPUParticles2D
## One-shot space explosion particle burst with an optional WebGL-capped PointLight2D flash.
## Automatically frees itself when emission finishes or when the fallback safety timer expires.

## Maximum concurrent explosions permitted across space combat to bound WebGL overdraw.
const MAX_ACTIVE_EXPLOSIONS: int = 14
## Maximum concurrent explosion PointLight2D flashes to avoid GL Compatibility light spikes.
const MAX_CONCURRENT_FLASH_LIGHTS: int = 3
## Maximum fade duration in seconds for the optional flash light.
const FLASH_FADE_DURATION: float = 0.38


func _ready() -> void:
	add_to_group(&"explosions")
	emitting = true
	finished.connect(queue_free)
	# Safety cleanup so paused transitions never leave orphaned particle nodes.
	get_tree().create_timer(lifetime + 0.45, false).timeout.connect(queue_free)
	var flash_light := get_node_or_null("FlashLight") as PointLight2D
	if flash_light != null:
		if get_tree().get_node_count_in_group(&"explosions") > MAX_CONCURRENT_FLASH_LIGHTS:
			flash_light.visible = false
		else:
			var tw := create_tween()
			tw.tween_property(flash_light, "energy", 0.0, minf(FLASH_FADE_DURATION, lifetime)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
