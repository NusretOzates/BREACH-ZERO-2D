class_name BoardingEnemy
extends CharacterBody2D
## Hostile boarding crew unit supporting Cyborg Trooper, Heavy Elite, and Jetpack Hover Trooper roles.
## Implements proximity aggro, flanking leap-over, anti-stunlock poise/hyper-armor,
## telegraphed melee/ranged windups, and cached per-ship shader themes.

## Emitted whenever the enemy takes non-zero damage ([param amount] in HP).
signal damaged(amount: int)
## Emitted immediately after queuing deletion when HP reaches zero.
signal defeated(enemy: BoardingEnemy)

## Finite-state machine states for ground and jetpack boarding AI.
enum State { PATROL, CHASE, WINDUP, ATTACK, HURT }

const THEME_SHADER := preload("res://assets/shaders/boarding_enemy_theme.gdshader")
const TURN_REACT_DELAY: float = 0.24
const JETPACK_WINDUP_TIME: float = 0.56

static var _theme_material_cache: Dictionary[int, ShaderMaterial] = {}

## Per-ship shader uniform presets differentiating enemy armor, weapon glow, and rim lighting.
const SHIP_THEMES: Array[Dictionary] = [
	# 0: The Sentinel (Tactical Olive Armor + Sentinel Gold Visor/Blade)
	{
		"strength": 1.0,
		"armor": Color(0.28, 0.68, 0.32),
		"desat": 0.0,
		"bright": 1.15,
		"blade": Color(1.0, 0.84, 0.18),
		"boost": 1.35,
		"metal": Color(0.86, 0.94, 0.84),
		"metal_str": 0.45,
		"metal_bright": 1.04,
	},
	# 1: Crimson Charger (Molten Amber-Orange Armor + Solar Plasma)
	{
		"strength": 1.0,
		"armor": Color(1.0, 0.56, 0.08),
		"desat": 0.0,
		"bright": 1.15,
		"blade": Color(1.0, 0.92, 0.30),
		"boost": 1.35,
		"metal": Color(1.18, 0.88, 0.68),
		"metal_str": 0.48,
		"metal_bright": 0.95,
	},
	# 2: Hive Carrier (Bio-Violet Chitin Armor + Acid Green Plasma)
	{
		"strength": 1.0,
		"armor": Color(0.66, 0.20, 1.0),
		"desat": 0.0,
		"bright": 1.15,
		"blade": Color(0.24, 1.0, 0.38),
		"boost": 1.34,
		"metal": Color(0.94, 0.74, 1.22),
		"metal_str": 0.55,
		"metal_bright": 1.0,
	},
	# 3: Prism Core (Pearl-White Crystal Armor + Gold Prism Plasma)
	{
		"strength": 1.0,
		"armor": Color(0.92, 0.97, 1.0),
		"desat": 0.85,
		"bright": 1.35,
		"blade": Color(1.0, 0.86, 0.32),
		"boost": 1.35,
		"metal": Color(1.12, 1.20, 1.30),
		"metal_str": 0.65,
		"metal_bright": 1.28,
	},
	# 4: Apex Overlord (Base Obsidian & Crimson + Warm Contrast Rim)
	{
		"strength": 0.0,
		"rim": 0.78,
	},
]

@export_group("Stats")
## Maximum health points at spawn.
@export var max_hp: int = 6
## Damage dealt per melee swing or jetpack bolt in HP.
@export var attack_damage: int = 1
## Ship theme index (`0..4`) selecting shader tinting from [constant SHIP_THEMES].
@export var ship_theme_index: int = 4
## Enables Heavy Elite status (permanent stagger poise against melee strikes).
@export var is_elite: bool = false
## Enables aerial Jetpack Hover Trooper AI with laser-telegraphed plasma bursts.
@export var is_jetpack: bool = false

@export_group("Patrol & Proximity Sensor")
## Horizontal (or Euclidean for jetpack) distance in pixels at which the enemy alerts and chases.
@export var aggro_radius: float = 240.0
## Maximum vertical delta in pixels for ground patrol proximity detection.
@export var aggro_vertical_limit: float = 130.0
## Horizontal patrol half-span around spawn origin in pixels.
@export var patrol_distance: float = 82.0
## Movement speed multiplier applied while patrolling.
@export var patrol_speed_mult: float = 0.42
## Base pause duration in seconds when turning at patrol endpoints.
@export var patrol_pause_time: float = 0.7

@export_group("Movement & Jump AI")
## Base horizontal pursuit speed in pixels per second.
@export var move_speed: float = 185.0
## Upward initial jump velocity in pixels per second (negative = up).
@export var jump_velocity: float = -700.0
## Downward gravitational acceleration for ground units in pixels per second squared.
@export var gravity: float = 1400.0
## Horizontal reach in pixels within which ground units initiate a melee windup.
@export var attack_range: float = 82.0
## Base cooldown in seconds between vertical platform jumps.
@export var jump_cooldown: float = 1.35
## Horizontal radius in pixels within which nearby enemies push apart to avoid stacking.
@export var separation_radius: float = 78.0
## Peak horizontal separation velocity in pixels per second.
@export var separation_strength: float = 185.0

@export_group("Attack & Poise Timing")
## Uninterruptible melee windup duration in seconds before the active slash.
@export var windup_time: float = 0.42
## Total duration of the melee attack state in seconds.
@export var attack_time: float = 0.28
## Base cooldown in seconds between consecutive attacks.
@export var attack_cooldown: float = 0.92
## Stagger duration in seconds when a hit breaks poise.
@export var hurt_stagger_time: float = 0.38

var hp: int = 6
var target: CharacterBody2D = null
var facing_dir: int = -1
var state: State = State.PATROL
var peer_enemies: Array[BoardingEnemy] = []

var _spawn_origin: Vector2 = Vector2.ZERO
var _patrol_dir: int = -1
var _patrol_wait_timer: float = 0.0

var _personal_speed: float = 185.0
var _personal_attack_cd: float = 0.88
var _preferred_side: float = 0.0
var _platform_react_timer: float = 0.0
var _platform_react_delay: float = 0.45
var _turn_react_timer: float = 0.0

var _state_timer: float = 0.0
var _attack_cd_timer: float = 0.0
var _jump_cd_timer: float = 0.0
var _flank_leap_cd: float = 0.0
var _has_hit_this_attack: bool = false
var _flash_tween: Tween = null
var _alert_base_y: float = -146.0

# Poise / Hyper-Armor (anti-stunlock)
var _has_heavy_poise: bool = false
var _stagger_count: int = 0
var _stagger_decay_timer: float = 0.0
var _poise_immune_timer: float = 0.0

# Jetpack Hover Trooper state
var _hover_base_y: float = 390.0
var _hover_phase: float = 0.0
var _jetpack_shot_timer: float = 0.0
var _jetpack_burst_left: int = 0
var _jetpack_aim_dir: Vector2 = Vector2.LEFT
var _jetpack_laser: Node2D = null
var _jetpack_flame: CPUParticles2D = null
var _jetpack_laser_active: bool = false
var _windup_glint: Node2D = null
var _windup_elapsed: float = 0.0

@onready var visual: Node2D = $Visual
@onready var anim_sprite: AnimatedSprite2D = $Visual/AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var hp_bar: ProgressBar = $HPBar
@onready var alert_label: Label = $AlertLabel


func _ready() -> void:
	hp = max_hp
	_has_heavy_poise = is_elite and not is_jetpack
	_spawn_origin = global_position
	_hover_base_y = global_position.y
	_hover_phase = randf_range(0.0, TAU)
	_alert_base_y = alert_label.position.y
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	hp_bar.visible = false
	alert_label.visible = false
	attack_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)

	_personal_speed = move_speed * randf_range(0.86, 1.14)
	_personal_attack_cd = attack_cooldown * randf_range(0.85, 1.25)
	_platform_react_delay = randf_range(0.32, 0.85)
	_preferred_side = -1.0 if (get_instance_id() % 2 == 0) else 1.0
	_patrol_dir = -1 if randf() < 0.5 else 1
	facing_dir = _patrol_dir
	_apply_facing()
	apply_ship_theme(ship_theme_index)
	_setup_windup_glint()
	if is_jetpack:
		_setup_jetpack_mode()


func _setup_windup_glint() -> void:
	var glint := Node2D.new()
	glint.name = "WindupGlint"
	glint.visible = false
	glint.z_index = 9
	glint.draw.connect(_on_windup_glint_draw)
	add_child(glint)
	_windup_glint = glint


func _on_windup_glint_draw() -> void:
	if not is_instance_valid(_windup_glint) or not _windup_glint.visible:
		return
	var p := clampf(_windup_elapsed / maxf(windup_time, 0.01), 0.0, 1.0)
	var pulse := 0.8 + 0.35 * sin(_windup_elapsed * 38.0)
	var r_main := lerpf(10.0, 26.0, p) * pulse
	var r_cross := r_main * 0.42
	var glow_col := Color(1.0, 0.22, 0.14, lerpf(0.55, 0.96, p))
	var core_col := Color(1.0, 0.94, 0.65, 0.98)
	_windup_glint.draw_circle(Vector2.ZERO, r_main * 0.55, Color(1.0, 0.14, 0.10, 0.42))
	_windup_glint.draw_line(Vector2(-r_main, 0), Vector2(r_main, 0), glow_col, 4.5, true)
	_windup_glint.draw_line(Vector2(0, -r_main), Vector2(0, r_main), glow_col, 4.5, true)
	_windup_glint.draw_line(Vector2(-r_cross, -r_cross), Vector2(r_cross, r_cross), core_col, 2.5, true)
	_windup_glint.draw_line(Vector2(-r_cross, r_cross), Vector2(r_cross, -r_cross), core_col, 2.5, true)
	_windup_glint.draw_circle(Vector2.ZERO, 4.5 * pulse, core_col)


func _setup_jetpack_mode() -> void:
	aggro_radius = maxf(aggro_radius, 390.0)
	_attack_cd_timer = randf_range(0.9, 1.5)
	if anim_sprite.sprite_frames.has_animation(&"jetpack_hover"):
		anim_sprite.play(&"jetpack_hover")
	var flame := CPUParticles2D.new()
	flame.position = Vector2(-32.0 * float(facing_dir), -34.0)
	flame.amount = 14
	flame.lifetime = 0.24
	flame.direction = Vector2(-0.35 * float(facing_dir), 1.0).normalized()
	flame.spread = 18.0
	flame.gravity = Vector2(0, 120)
	flame.initial_velocity_min = 60.0
	flame.initial_velocity_max = 115.0
	flame.scale_amount_min = 2.0
	flame.scale_amount_max = 4.0
	flame.color = Color(1.0, 0.58, 0.22, 0.85)
	flame.z_index = -1
	visual.add_child(flame)
	_jetpack_flame = flame

	var laser := Node2D.new()
	laser.top_level = true
	laser.z_index = 6
	laser.draw.connect(_on_jetpack_laser_draw)
	add_child(laser)
	_jetpack_laser = laser


func _get_jetpack_muzzle_pos() -> Vector2:
	return global_position + Vector2(44.0 * float(facing_dir), -58.0)


func _on_jetpack_laser_draw() -> void:
	if not _jetpack_laser_active or not is_instance_valid(_jetpack_laser):
		return
	var start_pt := _get_jetpack_muzzle_pos()
	var p := clampf(1.0 - (_state_timer / JETPACK_WINDUP_TIME), 0.0, 1.0)
	var flicker := 0.5 + 0.5 * absf(sin(_state_timer * 34.0))
	var alpha := clampf(lerpf(0.22, 0.88, p) * flicker, 0.12, 0.92)
	var dash_len := lerpf(12.0, 48.0, p)
	var gap_len := lerpf(24.0, 4.0, p)
	var step := dash_len + gap_len
	var dist := 0.0
	var max_len := 440.0
	while dist < max_len:
		var pb := minf(dist + dash_len, max_len)
		_jetpack_laser.draw_line(
			start_pt + _jetpack_aim_dir * dist,
			start_pt + _jetpack_aim_dir * pb,
			Color(1.0, 0.22, 0.16, alpha),
			lerpf(1.8, 3.2, p),
			true
		)
		dist += step
	_jetpack_laser.draw_circle(start_pt, lerpf(3.0, 6.5, p), Color(1.0, 0.52, 0.22, alpha))


## Applies the cached [ShaderMaterial] preset from [constant SHIP_THEMES] for [param theme_idx].
func apply_ship_theme(theme_idx: int) -> void:
	ship_theme_index = clampi(theme_idx, 0, SHIP_THEMES.size() - 1)
	if anim_sprite == null or not is_instance_valid(anim_sprite):
		return
	if not _theme_material_cache.has(ship_theme_index):
		var cfg: Dictionary = SHIP_THEMES[ship_theme_index]
		var strength := float(cfg.get("strength", 0.0))
		var mat := ShaderMaterial.new()
		mat.shader = THEME_SHADER
		mat.set_shader_parameter(&"theme_strength", strength)
		mat.set_shader_parameter(&"rim_strength", float(cfg.get("rim", 0.0)))
		if strength > 0.0:
			mat.set_shader_parameter(&"armor_tint", cfg["armor"])
			mat.set_shader_parameter(&"armor_desaturate", float(cfg["desat"]))
			mat.set_shader_parameter(&"armor_brightness", float(cfg["bright"]))
			mat.set_shader_parameter(&"blade_color", cfg["blade"])
			mat.set_shader_parameter(&"blade_boost", float(cfg["boost"]))
			mat.set_shader_parameter(&"metal_tint", cfg["metal"])
			mat.set_shader_parameter(&"metal_tint_strength", float(cfg["metal_str"]))
			mat.set_shader_parameter(&"metal_brightness", float(cfg.get("metal_bright", 1.0)))
		_theme_material_cache[ship_theme_index] = mat
	anim_sprite.material = _theme_material_cache[ship_theme_index]


func _physics_process(delta: float) -> void:
	if hp <= 0:
		return

	_attack_cd_timer = maxf(0.0, _attack_cd_timer - delta)
	_jump_cd_timer = maxf(0.0, _jump_cd_timer - delta)
	_flank_leap_cd = maxf(0.0, _flank_leap_cd - delta)
	_poise_immune_timer = maxf(0.0, _poise_immune_timer - delta)
	if _stagger_decay_timer > 0.0:
		_stagger_decay_timer -= delta
		if _stagger_decay_timer <= 0.0:
			_stagger_count = 0

	if not is_jetpack and not is_on_floor():
		velocity.y += gravity * delta

	if not is_instance_valid(target) or ("hp" in target and int(target.hp) <= 0):
		velocity.x = 0.0
		if is_jetpack:
			velocity.y = 0.0
			_jetpack_laser_active = false
			if is_instance_valid(_jetpack_laser):
				_jetpack_laser.queue_redraw()
		if is_instance_valid(_windup_glint):
			_windup_glint.visible = false
		if is_instance_valid(_flash_tween):
			_flash_tween.kill()
		anim_sprite.modulate = Color.WHITE
		if attack_hitbox.monitoring:
			attack_hitbox.monitoring = false
		var idle_anim: StringName = &"jetpack_hover" if (is_jetpack and anim_sprite.sprite_frames.has_animation(&"jetpack_hover")) else &"idle"
		if anim_sprite.animation != idle_anim:
			anim_sprite.play(idle_anim)
		move_and_slide()
		return

	if is_jetpack:
		_process_jetpack(delta)
	else:
		match state:
			State.PATROL:
				_process_patrol(delta)
			State.CHASE:
				_process_chase(delta)
			State.WINDUP:
				_process_windup(delta)
			State.ATTACK:
				_process_attack(delta)
			State.HURT:
				_process_hurt(delta)

	move_and_slide()
	visual.scale = visual.scale.lerp(Vector2.ONE, minf(1.0, delta * 12.0))

	if anim_sprite.animation == &"run":
		anim_sprite.speed_scale = clampf(absf(velocity.x) / maxf(_personal_speed, 1.0), 0.55, 1.35)
	else:
		anim_sprite.speed_scale = 1.0

	var target_rot := 0.0
	if is_jetpack:
		target_rot = clampf(velocity.x / 220.0, -1.0, 1.0) * 0.14
	elif state == State.WINDUP:
		target_rot = -float(facing_dir) * 0.24
	elif state == State.ATTACK:
		target_rot = float(facing_dir) * 0.16
	elif (state == State.PATROL or state == State.CHASE) and absf(velocity.x) > 18.0:
		target_rot = float(facing_dir) * clampf(absf(velocity.x) / maxf(_personal_speed, 1.0), 0.0, 1.0) * 0.075
	visual.rotation = lerpf(visual.rotation, target_rot, minf(1.0, delta * 14.0))


func _update_facing_toward(raw_dx: float, delta: float) -> void:
	if absf(raw_dx) <= 10.0:
		return
	var desired_dir := 1 if raw_dx > 0.0 else -1
	if desired_dir == facing_dir:
		_turn_react_timer = 0.0
		return
	_turn_react_timer += delta
	if _turn_react_timer >= TURN_REACT_DELAY:
		facing_dir = desired_dir
		_turn_react_timer = 0.0
		_apply_facing()
		_sync_jetpack_flame_facing()


func _sync_jetpack_flame_facing() -> void:
	if is_instance_valid(_jetpack_flame):
		_jetpack_flame.position = Vector2(-32.0 * float(facing_dir), -34.0)
		_jetpack_flame.direction = Vector2(-0.35 * float(facing_dir), 1.0).normalized()


func _get_peer_nodes() -> Array:
	if not peer_enemies.is_empty():
		return peer_enemies
	return get_tree().get_nodes_in_group(&"boarding_enemies")


## Executes aerial Jetpack Hover Trooper state transitions (patrol, chase, laser aim, burst fire, hurt).
func _process_jetpack(delta: float) -> void:
	_hover_phase += delta * 3.1
	var raw_dx := target.global_position.x - global_position.x
	if state != State.PATROL and state != State.ATTACK:
		_update_facing_toward(raw_dx, delta)

	var hover_anim: StringName = &"jetpack_hover" if anim_sprite.sprite_frames.has_animation(&"jetpack_hover") else &"idle"
	var fire_anim: StringName = &"jetpack_fire" if anim_sprite.sprite_frames.has_animation(&"jetpack_fire") else &"attack"

	if state == State.PATROL:
		var hover_target_y := _hover_base_y + sin(_hover_phase) * 16.0
		velocity.y = (hover_target_y - global_position.y) * 4.0
		velocity.x = cos(_hover_phase * 0.5) * 48.0
		if absf(velocity.x) > 8.0:
			var patrol_face := 1 if velocity.x > 0.0 else -1
			if patrol_face != facing_dir:
				facing_dir = patrol_face
				_apply_facing()
				_sync_jetpack_flame_facing()
		if anim_sprite.animation != hover_anim:
			anim_sprite.play(hover_anim)
		if global_position.distance_to(target.global_position) <= aggro_radius:
			_trigger_alert()
		return

	if state == State.HURT:
		_state_timer -= delta
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 6.0))
		velocity.y = lerpf(velocity.y, 60.0, minf(1.0, delta * 4.0))
		_jetpack_laser_active = false
		if is_instance_valid(_jetpack_laser):
			_jetpack_laser.queue_redraw()
		if _state_timer <= 0.0:
			state = State.CHASE
		return

	# Hover within jump-slash height (~125-165px above the floor).
	var desired_y := clampf(_hover_base_y + sin(_hover_phase) * 18.0, 405.0, 468.0)
	velocity.y = clampf((desired_y - global_position.y) * 5.2, -180.0, 180.0)

	if state == State.WINDUP:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 8.0))
		_state_timer -= delta
		var muzzle_pos := _get_jetpack_muzzle_pos()
		var target_chest := target.global_position + Vector2(0.0, -44.0)
		var to_chest := target_chest - muzzle_pos
		_jetpack_aim_dir = to_chest.normalized() if to_chest.length_squared() > 0.001 else Vector2(float(facing_dir), 0.0)
		_jetpack_laser_active = true
		if is_instance_valid(_jetpack_laser):
			_jetpack_laser.queue_redraw()
		if _state_timer <= 0.0:
			_jetpack_laser_active = false
			if is_instance_valid(_jetpack_laser):
				_jetpack_laser.queue_redraw()
			state = State.ATTACK
			_jetpack_burst_left = 2
			_jetpack_shot_timer = 0.0
			anim_sprite.modulate = Color.WHITE
			anim_sprite.play(fire_anim)
		return

	if state == State.ATTACK:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 8.0))
		_jetpack_shot_timer -= delta
		if _jetpack_shot_timer <= 0.0 and _jetpack_burst_left > 0:
			_jetpack_burst_left -= 1
			_jetpack_shot_timer = 0.16
			anim_sprite.play(fire_anim)
			_fire_jetpack_bolt()
		if _jetpack_burst_left <= 0 and _jetpack_shot_timer <= 0.0:
			_attack_cd_timer = randf_range(1.65, 2.25)
			state = State.CHASE
		return

	# CHASE: hold optimal horizontal standoff (190-340px) while strafing.
	var abs_dx := absf(raw_dx)
	var desired_vx := 0.0
	if abs_dx < 190.0:
		desired_vx = -signf(raw_dx) * _personal_speed * 0.82
	elif abs_dx > 340.0:
		desired_vx = signf(raw_dx) * _personal_speed * 0.92
	else:
		desired_vx = sin(_hover_phase * 0.7) * 55.0
	var peers := _get_peer_nodes()
	velocity.x = lerpf(velocity.x, desired_vx + _compute_separation_x(peers) * 0.5, minf(1.0, delta * 5.5))
	if anim_sprite.animation != hover_anim:
		anim_sprite.play(hover_anim)

	if _attack_cd_timer <= 0.0 and abs_dx <= 520.0:
		state = State.WINDUP
		_state_timer = JETPACK_WINDUP_TIME
		anim_sprite.modulate = Color(1.35, 0.92, 0.78, 1.0)
		anim_sprite.play(hover_anim)


## Spawns a physics-synced plasma bolt projectile tagged in `&"boarding_projectiles"`.
func _fire_jetpack_bolt() -> void:
	var arena := get_parent()
	if arena == null:
		return
	var muzzle_pos := _get_jetpack_muzzle_pos()
	var dir := _jetpack_aim_dir.normalized() if _jetpack_aim_dir.length_squared() > 0.001 else Vector2(float(facing_dir), 0.0)
	var bolt := Area2D.new()
	bolt.add_to_group(&"boarding_projectiles")
	bolt.collision_layer = 16
	bolt.collision_mask = 3 # Player (layer 2) + Walls/Floor (layer 1)
	bolt.z_index = 8

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 7.0
	shape.shape = circle
	bolt.add_child(shape)

	var visual_bolt := Polygon2D.new()
	visual_bolt.polygon = PackedVector2Array([
		Vector2(10, 0), Vector2(0, -5), Vector2(-10, 0), Vector2(0, 5)
	])
	visual_bolt.color = Color(1.0, 0.42, 0.18, 1.0)
	visual_bolt.rotation = dir.angle()
	bolt.add_child(visual_bolt)

	var core := Polygon2D.new()
	core.polygon = PackedVector2Array([
		Vector2(5, 0), Vector2(0, -2.5), Vector2(-5, 0), Vector2(0, 2.5)
	])
	core.color = Color(1.0, 0.96, 0.78, 1.0)
	core.rotation = dir.angle()
	bolt.add_child(core)

	var dmg := attack_damage
	bolt.body_entered.connect(func(body: Node) -> void:
		if not is_instance_valid(bolt) or bolt.is_queued_for_deletion():
			return
		if body is BoardingPlayer:
			var boarding_player := body as BoardingPlayer
			if not boarding_player.is_invincible():
				boarding_player.take_damage(dmg, signf(dir.x))
				bolt.queue_free()
		elif body is StaticBody2D:
			bolt.queue_free()
	)
	arena.add_child(bolt)
	bolt.global_position = muzzle_pos
	bolt.reset_physics_interpolation()

	var speed := 430.0
	var tw := bolt.create_tween()
	tw.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(bolt, "global_position", muzzle_pos + dir * speed * 1.45, 1.45)
	tw.tween_callback(bolt.queue_free)


## Walks between patrol bounds around spawn origin until the player enters aggro range.
func _process_patrol(delta: float) -> void:
	var dx := absf(target.global_position.x - global_position.x)
	var dy := absf(target.global_position.y - global_position.y)
	if dx <= aggro_radius and dy <= aggro_vertical_limit:
		_trigger_alert()
		return

	if patrol_distance <= 4.0:
		velocity.x = 0.0
		if anim_sprite.animation != &"idle":
			anim_sprite.play(&"idle")
		return

	if _patrol_wait_timer > 0.0:
		_patrol_wait_timer -= delta
		velocity.x = 0.0
		if anim_sprite.animation != &"idle":
			anim_sprite.play(&"idle")
		return

	var offset_from_home := global_position.x - _spawn_origin.x
	if (_patrol_dir > 0 and offset_from_home >= patrol_distance) or (_patrol_dir < 0 and offset_from_home <= -patrol_distance) or is_on_wall():
		_patrol_dir *= -1
		facing_dir = _patrol_dir
		_apply_facing()
		_patrol_wait_timer = patrol_pause_time * randf_range(0.7, 1.3)
		velocity.x = 0.0
		return

	facing_dir = _patrol_dir
	_apply_facing()
	velocity.x = float(_patrol_dir) * _personal_speed * patrol_speed_mult
	if anim_sprite.animation != &"run":
		anim_sprite.play(&"run")


func _trigger_alert() -> void:
	if state != State.PATROL:
		return
	state = State.CHASE
	_attack_cd_timer = randf_range(0.25, 0.55)
	visual.scale = Vector2(0.88, 1.16)

	alert_label.visible = true
	alert_label.modulate = Color.WHITE
	alert_label.position.y = _alert_base_y
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(alert_label, "position:y", _alert_base_y - 20.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(alert_label, "modulate:a", 0.0, 0.45).set_delay(0.25)
	tw.chain().tween_callback(alert_label.hide)


func _update_flank_slot(raw_dx: float, peers: Array) -> bool:
	var my_side := -1.0 if raw_dx > 0.0 else 1.0
	var closer_same_side := 0
	var my_dist := absf(raw_dx)
	for other in peers:
		if other == self or not is_instance_valid(other) or other.is_queued_for_deletion() or not (other is BoardingEnemy):
			continue
		var enemy := other as BoardingEnemy
		if enemy.is_jetpack or enemy.state == State.PATROL:
			continue
		if absf(enemy.global_position.y - global_position.y) > 70.0:
			continue
		var other_dx := target.global_position.x - enemy.global_position.x
		var other_side := -1.0 if other_dx > 0.0 else 1.0
		if other_side == my_side and absf(other_dx) < my_dist:
			closer_same_side += 1

	if closer_same_side >= 1:
		_preferred_side = -my_side
		return true
	_preferred_side = my_side
	return false


## Pursues the player across platforms, coordinates flanking leaps, and triggers melee windup.
func _process_chase(delta: float) -> void:
	var raw_dx := target.global_position.x - global_position.x
	var dy := target.global_position.y - global_position.y
	var abs_raw_dx := absf(raw_dx)

	var peers := _get_peer_nodes()
	var wants_flank := _update_flank_slot(raw_dx, peers)
	var desired_x := target.global_position.x + _preferred_side * (attack_range * 0.72)
	var move_dx := desired_x - global_position.x

	_update_facing_toward(raw_dx, delta)

	# Flank leap over the player when crowded on the same side.
	if wants_flank and not _has_heavy_poise and is_on_floor() and _flank_leap_cd <= 0.0 and abs_raw_dx < 165.0 and absf(dy) < 55.0:
		velocity.y = jump_velocity * 0.88
		velocity.x = signf(raw_dx) * (_personal_speed * 1.65)
		_flank_leap_cd = randf_range(2.4, 3.6)
		_jump_cd_timer = 1.0
		visual.scale = Vector2(0.84, 1.20)
		return

	# Vertical platform traversal AI.
	var player_perched_above := target.is_on_floor() and dy < -80.0 and abs_raw_dx < 320.0
	if player_perched_above:
		_platform_react_timer += delta
	else:
		_platform_react_timer = 0.0

	if is_on_floor() and _jump_cd_timer <= 0.0:
		if player_perched_above and _platform_react_timer >= _platform_react_delay:
			velocity.y = jump_velocity
			_jump_cd_timer = jump_cooldown * randf_range(0.85, 1.3)
			_platform_react_timer = 0.0
			visual.scale = Vector2(0.86, 1.18)
		elif target.is_on_floor() and dy > 85.0 and abs_raw_dx < 210.0 and global_position.y < 520.0:
			position.y += 2.0
			_jump_cd_timer = randf_range(0.65, 1.15)

	var facing_target := (abs_raw_dx <= 10.0) or (signf(raw_dx) == float(facing_dir))
	if facing_target and abs_raw_dx <= attack_range and absf(dy) < 56.0 and _attack_cd_timer <= 0.0 and is_on_floor():
		_enter_windup()
		return

	var chase_vx := 0.0
	if absf(move_dx) > 18.0:
		chase_vx = signf(move_dx) * _personal_speed

	var sep_vx := _compute_separation_x(peers)
	velocity.x = clampf(chase_vx + sep_vx, -_personal_speed * 1.30, _personal_speed * 1.30)

	if absf(velocity.x) > 18.0:
		if anim_sprite.animation != &"run":
			anim_sprite.play(&"run")
	else:
		if anim_sprite.animation != &"idle":
			anim_sprite.play(&"idle")


func _compute_separation_x(peers: Array) -> float:
	var push_x := 0.0
	for other in peers:
		if other == self or not is_instance_valid(other) or other.is_queued_for_deletion():
			continue
		var diff: Vector2 = global_position - (other as Node2D).global_position
		if absf(diff.y) > 54.0:
			continue
		var dist_x := absf(diff.x)
		if dist_x < separation_radius:
			var dir := signf(diff.x) if dist_x > 1.0 else (1.0 if get_instance_id() > other.get_instance_id() else -1.0)
			var weight := (separation_radius - dist_x) / separation_radius
			push_x += dir * weight * separation_strength
	return push_x


## Enters the uninterruptible melee windup state and displays the weapon glint telegraph.
func _enter_windup() -> void:
	state = State.WINDUP
	_state_timer = windup_time
	_windup_elapsed = 0.0
	velocity.x = 0.0
	if anim_sprite.sprite_frames.has_animation(&"windup"):
		anim_sprite.play(&"windup")
	else:
		anim_sprite.play(&"idle")
	anim_sprite.modulate = Color(1.85, 0.62, 0.32, 1.0)
	visual.scale = Vector2(0.82, 1.18)
	if is_instance_valid(_windup_glint):
		_windup_glint.position = Vector2(-14.0 * float(facing_dir), -54.0 if not _has_heavy_poise else -72.0)
		_windup_glint.visible = true
		_windup_glint.queue_redraw()


func _process_windup(delta: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 12.0))
	_state_timer -= delta
	_windup_elapsed += delta
	if is_instance_valid(_windup_glint):
		_windup_glint.position = Vector2(-14.0 * float(facing_dir), -54.0 if not _has_heavy_poise else -72.0)
		_windup_glint.queue_redraw()
	if _state_timer <= 0.0:
		_enter_attack()


## Transitions from windup to the forward-lunging melee slash and spawns the slash arc VFX.
func _enter_attack() -> void:
	state = State.ATTACK
	_state_timer = attack_time
	_attack_cd_timer = _personal_attack_cd * randf_range(0.85, 1.18)
	_has_hit_this_attack = false
	if is_instance_valid(_windup_glint):
		_windup_glint.visible = false
	if is_instance_valid(_flash_tween):
		_flash_tween.kill()
	anim_sprite.modulate = Color.WHITE
	anim_sprite.play(&"attack")
	velocity.x = float(facing_dir) * (175.0 if _has_heavy_poise else 145.0)
	visual.scale = Vector2(1.22, 0.86)
	_spawn_enemy_slash_arc()


func _spawn_enemy_slash_arc() -> void:
	var arc := Line2D.new()
	arc.z_index = 8
	arc.begin_cap_mode = Line2D.LINE_CAP_ROUND
	arc.end_cap_mode = Line2D.LINE_CAP_ROUND
	var radius := 82.0 if _has_heavy_poise else 58.0
	var pts := PackedVector2Array()
	for i: int in range(13):
		var t := float(i) / 12.0
		var rad := deg_to_rad(lerpf(-78.0, 62.0, t))
		pts.append(Vector2(cos(rad) * radius * float(facing_dir), sin(rad) * radius * 0.78))
	arc.points = pts
	arc.position = Vector2(14.0 * float(facing_dir), -48.0 if not _has_heavy_poise else -58.0)
	arc.width = 11.0 if _has_heavy_poise else 7.5
	arc.default_color = Color(1.0, 0.34, 0.16, 0.95)
	add_child(arc)

	var tw := arc.create_tween().set_parallel(true)
	tw.tween_property(arc, "scale", Vector2(1.20, 1.20), 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(arc, "modulate:a", 0.0, 0.17)
	tw.chain().tween_callback(arc.queue_free)


func _process_attack(delta: float) -> void:
	_state_timer -= delta
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 10.0))
	var active := _state_timer > 0.05 and _state_timer <= (attack_time * 0.78)
	if attack_hitbox.monitoring != active:
		attack_hitbox.monitoring = active
	if _state_timer <= 0.0:
		if attack_hitbox.monitoring:
			attack_hitbox.monitoring = false
		state = State.CHASE


func _process_hurt(delta: float) -> void:
	_state_timer -= delta
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 8.0))
	if _state_timer <= 0.0:
		state = State.CHASE


func _apply_facing() -> void:
	anim_sprite.flip_h = facing_dir < 0
	attack_shape.position.x = absf(attack_shape.position.x) * facing_dir


func _on_attack_hitbox_body_entered(body: Node) -> void:
	if state != State.ATTACK or _has_hit_this_attack:
		return
	if body.has_method("take_damage"):
		_has_hit_this_attack = true
		body.take_damage(attack_damage, float(facing_dir))


## Applies [param amount] HP damage, evaluates poise/hyper-armor stagger rules, and queues deletion at 0 HP.
func take_damage(amount: int, knockback_dir: float = 0.0, is_heavy: bool = false) -> void:
	if hp <= 0 or is_queued_for_deletion():
		return

	if state == State.PATROL:
		_trigger_alert()

	hp = maxi(0, hp - amount)
	hp_bar.value = hp
	hp_bar.visible = hp > 0 and hp < max_hp
	damaged.emit(amount)

	if hp <= 0:
		if is_instance_valid(_flash_tween):
			_flash_tween.kill()
		attack_hitbox.set_deferred("monitoring", false)
		if is_instance_valid(_windup_glint):
			_windup_glint.visible = false
		_jetpack_laser_active = false
		if is_instance_valid(_jetpack_laser):
			_jetpack_laser.queue_redraw()
		queue_free()
		defeated.emit(self)
		return

	# Poise / Hyper-Armor: elites never stagger; ground troopers gain hyper-armor mid-swing or after 3 staggers.
	var in_uninterruptible_swing := (state == State.WINDUP or state == State.ATTACK) and not is_jetpack
	var poise_blocks_stagger := false
	if _has_heavy_poise:
		poise_blocks_stagger = true
	elif in_uninterruptible_swing:
		poise_blocks_stagger = true
	elif _poise_immune_timer > 0.0 and not is_heavy:
		poise_blocks_stagger = true

	if poise_blocks_stagger:
		if knockback_dir != 0.0:
			velocity.x += signf(knockback_dir) * (95.0 if is_heavy else 36.0)
		visual.scale = Vector2(0.92, 1.08)
	else:
		attack_hitbox.set_deferred("monitoring", false)
		if is_instance_valid(_windup_glint):
			_windup_glint.visible = false
		_jetpack_laser_active = false
		if is_instance_valid(_jetpack_laser):
			_jetpack_laser.queue_redraw()
		state = State.HURT
		_state_timer = hurt_stagger_time
		_stagger_count += 1
		_stagger_decay_timer = 1.4
		if _stagger_count >= 3:
			_stagger_count = 0
			_poise_immune_timer = 1.25
			_attack_cd_timer = maxf(_attack_cd_timer, 0.32)
		else:
			_attack_cd_timer = maxf(_attack_cd_timer, 0.22)
		if knockback_dir != 0.0:
			velocity.x = signf(knockback_dir) * (290.0 if is_heavy else 115.0)
			velocity.y = 110.0 if is_jetpack else (-140.0 if is_heavy else -75.0)
		visual.scale = Vector2(0.84, 1.18)

	if is_instance_valid(_flash_tween):
		_flash_tween.kill()
	anim_sprite.modulate = Color(2.4, 2.4, 2.4, 1.0)
	_flash_tween = create_tween()
	var restore_col := Color(1.75, 0.72, 0.35, 1.0) if state == State.WINDUP else Color.WHITE
	_flash_tween.tween_property(anim_sprite, "modulate", restore_col, 0.12)
