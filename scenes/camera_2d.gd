class_name ShakeCamera2D
extends Camera2D
## Trauma-based, frame-rate-independent 2D camera shake using smooth Simplex noise.
## Disables per-frame processing automatically when trauma settles to zero.

## Maximum shake displacement in pixels along the X and Y axes at full trauma.
@export var max_offset: Vector2 = Vector2(22.0, 18.0)
## Trauma reduction rate per second (linear decay on the 0..1 trauma scalar).
@export var trauma_decay: float = 1.85
## Speed multiplier for advancing the Simplex noise sample coordinate.
@export var noise_speed: float = 38.0
## Global multiplier applied to the final quadratic shake displacement.
@export var intensity_scale: float = 1.0

## Current effective pixel shake amplitude exposed for diagnostics and tests.
var shake_strength: float = 0.0
var _trauma: float = 0.0
var _noise_time: float = 0.0
var _noise := FastNoiseLite.new()


func _init() -> void:
	# Camera follow and noise shake already run smoothly per render frame in _process().
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	_noise.seed = randi()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.5
	set_process(false)


## Triggers camera shake from a legacy pixel-amplitude value (e.g. 4..18), mapping it to trauma.
func shake(amount: float) -> void:
	var add_trauma_val := clampf(sqrt(maxf(amount, 0.0) / 18.0), 0.0, 1.0)
	_trauma = maxf(_trauma, add_trauma_val)
	shake_strength = maxf(shake_strength, amount)
	if _trauma > 0.001:
		set_process(true)


## Adds normalized trauma in the [code]0.0..1.0[/code] range and enables shake processing.
func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)
	shake_strength = _trauma * _trauma * maxf(max_offset.x, max_offset.y)
	if _trauma > 0.001:
		set_process(true)


func _process(delta: float) -> void:
	if _trauma > 0.001:
		_noise_time += delta * noise_speed
		var power := _trauma * _trauma * intensity_scale
		offset = Vector2(
			max_offset.x * power * _noise.get_noise_2d(_noise_time, 0.0),
			max_offset.y * power * _noise.get_noise_2d(0.0, _noise_time + 100.0)
		)
		_trauma = maxf(0.0, _trauma - trauma_decay * delta)
		shake_strength = _trauma * _trauma * maxf(max_offset.x, max_offset.y)
	else:
		_trauma = 0.0
		shake_strength = 0.0
		offset = Vector2.ZERO
		set_process(false)
