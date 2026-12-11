extends CharacterBody2D
## The player-controlled ship.
## Moves with WASD/Arrows, aims toward the mouse cursor, and shoots bullets.

signal died
signal damaged
signal health_changed(new_hp: int)

@export var speed: float = 320.0
@export var max_hp: int = 3
@export var bullet_scene: PackedScene
@export var rocket_scene: PackedScene
@export var explosion_scene: PackedScene
@export var dash_speed: float = 1000.0

# Each row pairs a firing pattern with the stats for the same ship.
const SHIP_TIERS: Array[Dictionary] = [
	{"angles": [0.0], "barrel_offset": 0.0, "speed_bonus": 0.0, "shot_interval": 1.0, "dash_cooldown": 1.0},
	{"angles": [0.0], "barrel_offset": 7.0, "speed_bonus": 0.0, "shot_interval": 1.0, "dash_cooldown": 1.0},
	{"angles": [-10.0, 0.0, 10.0], "barrel_offset": 0.0, "speed_bonus": 20.0, "shot_interval": 0.88, "dash_cooldown": 1.0},
	{"angles": [-10.0, 0.0, 10.0], "barrel_offset": 0.0, "speed_bonus": 50.0, "shot_interval": 0.85, "dash_cooldown": 0.75},
	{"angles": [-13.0, -4.5, 4.5, 13.0], "barrel_offset": 0.0, "speed_bonus": 70.0, "shot_interval": 0.78, "dash_cooldown": 0.65},
	{"angles": [-16.0, -8.0, 0.0, 8.0, 16.0], "barrel_offset": 0.0, "speed_bonus": 90.0, "shot_interval": 0.70, "dash_cooldown": 0.55},
]

var is_dashing: bool = false
var dash_direction: Vector2 = Vector2.ZERO


var hp: int
var _initial_speed: float
var _initial_shoot_wait_time: float
var _initial_dash_cooldown: float
var current_tier: int = 0

# Boss ödülü (Upgrade) değişkenleri
var bonus_pierce: int = 0
var bonus_ricochet: int = 0
var has_dash_nova: bool = false
var rocket_chance: float = 0.0
var overclock_stacks: int = 0
var overclock_fire_mult: float = 1.0
var overclock_speed_mult: float = 1.0
var nano_repair_active: bool = false
var _nano_kill_counter: int = 0

@onready var ship_tiers: Array[Node2D] = [
	$ShipVisual/Tier1,
	$ShipVisual/Tier2,
	$ShipVisual/Tier3,
	$ShipVisual/Tier4,
	$ShipVisual/Tier5,
	$ShipVisual/Tier6,
]

@onready var muzzle: Marker2D = $Muzzle
@onready var shoot_timer: Timer = $ShootTimer
@onready var hitbox: Area2D = $Hitbox
@onready var invincibility_timer: Timer = $InvincibilityTimer
@onready var shoot_sfx: AudioStreamPlayer = $ShootSFX
@onready var rocket_shot_sfx: AudioStreamPlayer = $RocketShotSFX
@onready var dash_timer: Timer = $DashTimer
@onready var dash_cooldown_timer: Timer = $DashCooldownTimer
@onready var body_collision: CollisionShape2D = $CollisionShape2D
@onready var rapid_fire_timer: Timer = $RapidFireTimer
@onready var wide_bullet_timer: Timer = $WideBulletTimer
@onready var pickup_sfx: AudioStreamPlayer = $PickupSFX
@onready var ship_upgrade_sfx: AudioStreamPlayer = $ShipUpgradeSFX

func _ready() -> void:
	hp = max_hp
	_initial_speed = speed
	_initial_shoot_wait_time = shoot_timer.wait_time
	_initial_dash_cooldown = dash_cooldown_timer.wait_time
	hitbox.body_entered.connect(_on_hitbox_body_entered)
	invincibility_timer.timeout.connect(_on_invincibility_ended)
	dash_timer.timeout.connect(_on_dash_ended)
	rapid_fire_timer.timeout.connect(_update_shoot_cooldown)


func _physics_process(_delta: float) -> void:
	# 1. Read 2D movement input (keyboard + mobile virtual joystick).
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if TouchControls.move_vector.length() > 0.08:
		input_dir = TouchControls.move_vector
	var wants_dash := Input.is_action_just_pressed("dash") or TouchControls.consume_space_dash()
	if wants_dash and not is_dashing and dash_cooldown_timer.is_stopped():
		_start_dash(input_dir)

	if is_dashing:
		velocity = dash_direction * dash_speed
	else:
		velocity = input_dir * speed

	move_and_slide()

	# Keep the player inside the visible arena.
	var viewport_size := get_viewport_rect().size
	global_position = global_position.clamp(Vector2(24, 24), viewport_size - Vector2(24, 24))

	# 2. Aim & Auto-Aim Assist on mobile (or manual override via right stick); mouse cursor on PC.
	var wants_shoot := false
	if TouchControls.is_touch_active():
		if TouchControls.aim_vector.length() > 0.14:
			# Sağ joystick çekilirse manuel nişan + ateş
			rotation = TouchControls.aim_vector.angle()
			wants_shoot = true
		else:
			# Aksi halde en yakın düşmana otomatik kilitlen ve ateş et!
			var nearest := _find_nearest_enemy()
			if nearest != null:
				look_at(nearest.global_position)
				wants_shoot = true
			elif TouchControls.move_vector.length() > 0.15:
				rotation = TouchControls.move_vector.angle()
	else:
		look_at(get_global_mouse_position())
		wants_shoot = Input.is_action_pressed("shoot")

	# 3. Fire a bullet if firing and cooldown finished.
	if wants_shoot and shoot_timer.is_stopped():
		_shoot()


func _find_nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_dist_sq := INF
	for node in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy := node as Node2D
		var d2 := global_position.distance_squared_to(enemy.global_position)
		if d2 < best_dist_sq:
			best_dist_sq = d2
			best = enemy
	return best

func _start_dash(input_dir: Vector2) -> void:
	is_dashing = true
	body_collision.disabled = true
	# If standing still, dash in the direction the ship is aiming!
	dash_direction = input_dir.normalized() if input_dir != Vector2.ZERO else Vector2.RIGHT.rotated(rotation)
	scale = Vector2(1.4, 0.7)
	_refresh_modulate()
	dash_timer.start()

	if has_dash_nova:
		_trigger_dash_nova()


func _on_dash_ended() -> void:
	is_dashing = false
	if visible:
		body_collision.disabled = false
	scale = Vector2.ONE
	_refresh_modulate()
	dash_cooldown_timer.start()
	_check_overlapping_hazards()


func set_space_active(active: bool) -> void:
	visible = active
	set_physics_process(active)
	set_process(active)
	if not active:
		is_dashing = false
		dash_timer.stop()
		scale = Vector2.ONE
		velocity = Vector2.ZERO
	body_collision.set_deferred("disabled", not active)
	hitbox.set_deferred("monitoring", active)
	hitbox.set_deferred("monitorable", active)
	for timer: Timer in [invincibility_timer, rapid_fire_timer, wide_bullet_timer, dash_cooldown_timer, shoot_timer]:
		timer.paused = not active
	_refresh_modulate()


func _refresh_modulate() -> void:
	if is_dashing:
		modulate = Color(1.0, 1.0, 1.0, 0.35)
	elif not invincibility_timer.is_stopped():
		modulate = Color(1.0, 1.0, 1.0, 0.45)
	else:
		modulate = Color.WHITE

func _shoot() -> void:
	var use_rocket := (not wide_bullet_timer.is_stopped() or randf() < rocket_chance) and rocket_scene != null
	var projectile_scene := rocket_scene if use_rocket else bullet_scene
	if projectile_scene == null:
		return

	var aim_dir := Vector2.RIGHT.rotated(rotation)
	if not TouchControls.is_touch_active():
		var delta_mouse := get_global_mouse_position() - global_position
		if delta_mouse.length_squared() > 0.001:
			aim_dir = delta_mouse.normalized()
	var tier := SHIP_TIERS[current_tier]
	var barrel_offset: float = tier["barrel_offset"]
	if barrel_offset > 0.0:
		var offset := aim_dir.orthogonal() * barrel_offset
		_spawn_projectile(projectile_scene, muzzle.global_position + offset, aim_dir)
		_spawn_projectile(projectile_scene, muzzle.global_position - offset, aim_dir)
	else:
		for angle: float in tier["angles"]:
			var direction := aim_dir.rotated(deg_to_rad(angle))
			_spawn_projectile(projectile_scene, muzzle.global_position, direction)

	shoot_timer.start()
	if use_rocket:
		rocket_shot_sfx.pitch_scale = randf_range(0.95, 1.05)
		rocket_shot_sfx.play()
	else:
		shoot_sfx.pitch_scale = randf_range(0.85, 1.26)
		shoot_sfx.play()


func _spawn_projectile(projectile_scene: PackedScene, spawn_pos: Vector2, dir: Vector2) -> void:
	var projectile := projectile_scene.instantiate()
	projectile.global_position = spawn_pos
	projectile.direction = dir
	projectile.rotation = dir.angle()
	projectile.speed *= overclock_speed_mult

	if not rapid_fire_timer.is_stopped():
		projectile.speed *= 1.6
	if "pierce_left" in projectile:
		projectile.pierce_left = bonus_pierce
	if "ricochet_left" in projectile:
		projectile.ricochet_left = bonus_ricochet

	get_tree().current_scene.add_child(projectile)


func _on_hitbox_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion() or body.is_queued_for_deletion() or not body.is_in_group("enemies"):
		return
	take_hit()


func _check_overlapping_hazards() -> void:
	if not visible or hp <= 0 or is_dashing or not invincibility_timer.is_stopped():
		return
	for body in hitbox.get_overlapping_bodies():
		if is_instance_valid(body) and not body.is_queued_for_deletion() and body.is_in_group("enemies"):
			take_hit()
			return


func take_hit() -> bool:
	if not visible or hp <= 0 or is_dashing or not invincibility_timer.is_stopped():
		return false

	hp -= 1
	damaged.emit()
	health_changed.emit(hp)

	if hp <= 0:
		died.emit()
		queue_free()
	else:
		invincibility_timer.start()
		_refresh_modulate()
	return true


func _on_invincibility_ended() -> void:
	_refresh_modulate()
	_check_overlapping_hazards()


func apply_pickup(pickup_type: Pickup.Type) -> void:
	pickup_sfx.play()
	match pickup_type:
		Pickup.Type.HEALTH:
			hp += 1
			health_changed.emit(hp)
		Pickup.Type.RAPID_FIRE:
			rapid_fire_timer.start()
			_update_shoot_cooldown()
		Pickup.Type.WIDE_BULLET:
			wide_bullet_timer.start()


func set_ship_tier(new_tier: int) -> void:
	new_tier = clampi(new_tier, 0, ship_tiers.size() - 1)
	if new_tier == current_tier:
		return
	_apply_ship_tier_stats(new_tier)
	pickup_sfx.play()


func evolve_to_tier(new_tier: int) -> void:
	new_tier = clampi(new_tier, 0, ship_tiers.size() - 1)
	if new_tier == current_tier:
		return

	if is_instance_valid(ship_upgrade_sfx):
		ship_upgrade_sfx.play()

	# 1. Enerji toplama (charge-up) ve parlama
	_spawn_evolution_ring(Color(0.32, 0.95, 1.0, 0.95), 54.0, 12.0, 0.24)
	var charge_tw := create_tween().set_parallel(true)
	charge_tw.tween_property(self, "scale", Vector2(0.80, 0.80), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	charge_tw.tween_property(self, "modulate", Color(2.3, 2.8, 3.3, 1.0), 0.22)
	await charge_tw.finished
	if not is_inside_tree():
		return

	# 2. Yeni gemi görünümüne ve statlarına geçiş + şok dalgası + kıvılcım patlaması
	_apply_ship_tier_stats(new_tier)
	scale = Vector2(1.42, 1.42)
	modulate = Color(3.2, 3.0, 2.3, 1.0)
	_spawn_evolution_ring(Color(1.0, 0.86, 0.32, 1.0), 16.0, 96.0, 0.42)
	_spawn_evolution_ring(Color(0.35, 0.96, 1.0, 0.9), 12.0, 68.0, 0.34)
	_spawn_evolution_burst()

	# 3. Elastik geri oturma
	var settle_tw := create_tween().set_parallel(true)
	settle_tw.tween_property(self, "scale", Vector2.ONE, 0.44).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	settle_tw.tween_property(self, "modulate", Color.WHITE, 0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await settle_tw.finished
	if not is_inside_tree():
		return
	_refresh_modulate()


func _apply_ship_tier_stats(new_tier: int) -> void:
	current_tier = new_tier
	for i in range(ship_tiers.size()):
		ship_tiers[i].visible = (i == current_tier)

	var tier := SHIP_TIERS[current_tier]
	_update_shoot_cooldown()
	dash_cooldown_timer.wait_time = _initial_dash_cooldown * tier["dash_cooldown"]
	speed = _initial_speed + tier["speed_bonus"]


func _spawn_evolution_ring(ring_color: Color, start_radius: float, end_radius: float, duration: float) -> void:
	var ring := Line2D.new()
	ring.closed = true
	ring.width = 4.0
	ring.default_color = ring_color
	ring.z_index = 5
	var segments := 36
	var pts := PackedVector2Array()
	for i in range(segments):
		var a := TAU * float(i) / float(segments)
		pts.append(Vector2(cos(a), sin(a)))
	ring.points = pts
	ring.scale = Vector2.ONE * start_radius
	add_child(ring)

	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector2.ONE * end_radius, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "width", 0.6, duration)
	tw.tween_property(ring, "modulate:a", 0.0, duration).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_evolution_burst() -> void:
	var particles := CPUParticles2D.new()
	particles.emitting = true
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.amount = 28
	particles.lifetime = 0.55
	particles.spread = 180.0
	particles.gravity = Vector2.ZERO
	particles.initial_velocity_min = 95.0
	particles.initial_velocity_max = 220.0
	particles.scale_amount_min = 2.5
	particles.scale_amount_max = 5.5
	particles.color = Color(0.45, 0.96, 1.0, 1.0)
	particles.z_index = 5
	add_child(particles)
	get_tree().create_timer(0.75, false).timeout.connect(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free()
	)


func apply_upgrade(upgrade_id: String) -> void:
	pickup_sfx.play()
	match upgrade_id:
		"piercing":
			bonus_pierce += 1
		"ricochet":
			bonus_ricochet += 1
		"dash_nova":
			has_dash_nova = true
		"rocket_core":
			rocket_chance = minf(rocket_chance + 0.20, 0.80)
		"overclock":
			overclock_stacks += 1
			overclock_fire_mult /= 1.20
			overclock_speed_mult = minf(overclock_speed_mult * 1.15, 2.0)
			_update_shoot_cooldown()
		"nano_repair":
			hp += 2
			health_changed.emit(hp)
			nano_repair_active = true


func _update_shoot_cooldown() -> void:
	var tier_interval: float = SHIP_TIERS[current_tier]["shot_interval"]
	var rapid_fire_multiplier := 1.0 if rapid_fire_timer.is_stopped() else 0.45
	shoot_timer.wait_time = _initial_shoot_wait_time * tier_interval * overclock_fire_mult * rapid_fire_multiplier


func on_enemy_killed() -> void:
	if not nano_repair_active:
		return
	_nano_kill_counter += 1
	if _nano_kill_counter >= 20:
		_nano_kill_counter = 0
		hp += 1
		health_changed.emit(hp)
		pickup_sfx.play()


func _trigger_dash_nova() -> void:
	if explosion_scene:
		var blast := explosion_scene.instantiate()
		blast.global_position = global_position
		blast.scale = Vector2(2.0, 2.0)
		get_tree().current_scene.add_child(blast)

	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and not e.is_queued_for_deletion():
			if global_position.distance_to(e.global_position) <= 125.0:
				e.take_damage(2)
