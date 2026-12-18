class_name Player
extends CharacterBody2D
## Player-controlled starfighter for space combat phases.
## Handles 2D movement, invincible dash, twin-stick/mouse/touch aiming, 6 ship evolution tiers,
## autonomous Wingman Drone, periodic EMP pulses, pickups, and permanent boss upgrades.

## Emitted immediately after queueing deletion when HP reaches zero.
signal died
## Emitted whenever the ship takes a valid hit (used for camera shake, hit SFX, and rumble).
signal damaged
## Emitted whenever [member hp] changes from damage, pickups, or upgrades.
signal health_changed(new_hp: int)

## Base movement speed in pixels per second before ship-tier speed bonuses.
@export var speed: float = 320.0
## Starting hit points initialized in [method _ready].
@export var max_hp: int = 3
## Standard laser/plasma projectile scene spawned on primary fire and by the Wingman Drone.
@export var bullet_scene: PackedScene
## Explosive rocket scene fired while Rocket Volley is active or triggered by Rocket Core.
@export var rocket_scene: PackedScene
## Particle burst scene spawned by Dash Nova on dash start.
@export var explosion_scene: PackedScene
## Movement speed during an active invulnerable dash in pixels per second.
@export var dash_speed: float = 1000.0

## Weapon, mobility, drone, and EMP tuning table indexed by [member current_tier] (0..5).
## Tiers unlock twin fire (1), 2-dmg plasma (2), Wingman Drone (3), EMP Pulse (4), and triple Apex spread (5).
const SHIP_TIERS: Array[Dictionary] = [
	{
		"angles": [0.0], "barrel_offset": 0.0, "damage": 1,
		"bullet_color": Color.WHITE, "bullet_scale": 1.0,
		"speed_bonus": 0.0, "shot_interval": 1.0, "dash_cooldown": 1.0,
		"drone_interval": 0.0, "emp_interval": 0.0, "emp_radius": 0.0, "emp_damage": 0,
	},
	{
		"angles": [0.0], "barrel_offset": 7.0, "damage": 1,
		"bullet_color": Color.WHITE, "bullet_scale": 1.0,
		"speed_bonus": 15.0, "shot_interval": 0.96, "dash_cooldown": 0.95,
		"drone_interval": 0.0, "emp_interval": 0.0, "emp_radius": 0.0, "emp_damage": 0,
	},
	{
		"angles": [0.0], "barrel_offset": 7.5, "damage": 2,
		"bullet_color": Color(1.0, 0.62, 0.12, 1.0), "bullet_scale": 1.18,
		"speed_bonus": 30.0, "shot_interval": 0.94, "dash_cooldown": 0.88,
		"drone_interval": 0.0, "emp_interval": 0.0, "emp_radius": 0.0, "emp_damage": 0,
	},
	{
		"angles": [0.0], "barrel_offset": 7.5, "damage": 2,
		"bullet_color": Color(1.0, 0.52, 0.10, 1.0), "bullet_scale": 1.18,
		"speed_bonus": 48.0, "shot_interval": 0.90, "dash_cooldown": 0.78,
		"drone_interval": 0.90, "emp_interval": 0.0, "emp_radius": 0.0, "emp_damage": 0,
	},
	{
		"angles": [0.0], "barrel_offset": 8.0, "damage": 2,
		"bullet_color": Color(0.95, 0.25, 1.0, 1.0), "bullet_scale": 1.22,
		"speed_bonus": 65.0, "shot_interval": 0.86, "dash_cooldown": 0.70,
		"drone_interval": 0.80, "emp_interval": 3.2, "emp_radius": 235.0, "emp_damage": 1,
	},
	{
		"angles": [-10.0, 0.0, 10.0], "barrel_offset": 0.0, "damage": 2,
		"bullet_color": Color(1.0, 0.22, 0.85, 1.0), "bullet_scale": 1.24,
		"speed_bonus": 85.0, "shot_interval": 0.82, "dash_cooldown": 0.62,
		"drone_interval": 0.65, "emp_interval": 2.8, "emp_radius": 270.0, "emp_damage": 2,
	},
]

## Maximum stacks allowed for the Overclock permanent upgrade card.
const MAX_OVERCLOCK_STACKS: int = 3
## Minimum base primary fire interval in seconds after tier and Overclock scaling.
const MIN_SHOOT_COOLDOWN: float = 0.085
## Minimum primary fire interval in seconds while Rapid Fire pickup is active.
const MIN_RAPID_FIRE_COOLDOWN: float = 0.055

const DASH_NOVA_RADIUS: float = 125.0
const DASH_NOVA_RADIUS_SQ: float = DASH_NOVA_RADIUS * DASH_NOVA_RADIUS
const DRONE_RETARGET_INTERVAL: float = 0.10

var is_dashing: bool = false
var dash_direction: Vector2 = Vector2.ZERO

var hp: int = 3
var _initial_speed: float = 320.0
var _initial_shoot_wait_time: float = 0.15
var _initial_dash_cooldown: float = 1.0
var current_tier: int = 0

var bonus_pierce: int = 0
var bonus_ricochet: int = 0
var has_dash_nova: bool = false
var rocket_chance: float = 0.0
var overclock_stacks: int = 0
var overclock_fire_mult: float = 1.0
var overclock_speed_mult: float = 1.0
var nano_repair_active: bool = false
var _nano_kill_counter: int = 0
var _drone_node: Node2D = null
var _drone_angle: float = 0.0
var _drone_fire_timer: float = 0.0
var _drone_target: Node2D = null
var _drone_retarget_timer: float = 0.0
var _emp_pulse_timer: float = 0.0
var _using_gamepad_aim: bool = false

@onready var ship_visual: Node2D = $ShipVisual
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


func _physics_process(delta: float) -> void:
	# 1. Read 2D movement input (keyboard/gamepad + mobile virtual joystick).
	var input_dir := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if TouchControls.move_vector.length_squared() > 0.0064:
		input_dir = TouchControls.move_vector
	var wants_dash := Input.is_action_just_pressed(&"dash") or TouchControls.consume_space_dash()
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

	# 2. Aim & Shoot: mobile touch auto-aim/stick, gamepad twin-stick, or PC mouse cursor.
	var wants_shoot := false
	var shared_nearest: Node2D = null
	var has_shared_nearest := false
	if TouchControls.is_touch_active():
		if TouchControls.aim_vector.length_squared() > 0.0196:
			rotation = TouchControls.aim_vector.angle()
			wants_shoot = true
		else:
			shared_nearest = _find_nearest_enemy()
			has_shared_nearest = true
			if shared_nearest != null:
				look_at(shared_nearest.global_position)
				wants_shoot = true
			elif TouchControls.move_vector.length_squared() > 0.0225:
				rotation = TouchControls.move_vector.angle()
	else:
		var joy_aim := _get_gamepad_aim_vector()
		if joy_aim.length_squared() > 0.0625:
			rotation = joy_aim.angle()
			wants_shoot = true
		else:
			if not _using_gamepad_aim:
				look_at(get_global_mouse_position())
			wants_shoot = Input.is_action_pressed(&"shoot")

	# 3. Fire a projectile if firing and cooldown finished.
	if wants_shoot and shoot_timer.is_stopped():
		_shoot()

	# 4. Update autonomous Wingman Drone & periodic EMP Pulse Wave (Tier 3+).
	_update_wingman_drone(delta, shared_nearest, has_shared_nearest)
	_update_emp_pulse(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		_using_gamepad_aim = false


func _get_gamepad_aim_vector() -> Vector2:
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	var v := Vector2(rx, ry)
	if v.length_squared() > 0.0625:
		_using_gamepad_aim = true
		return v.normalized()
	return Vector2.ZERO


func _find_nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_dist_sq := INF
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not (node is Node2D):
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
	dash_direction = input_dir.normalized() if input_dir != Vector2.ZERO else Vector2.RIGHT.rotated(rotation)
	ship_visual.scale = Vector2(1.4, 0.7)
	_refresh_modulate()
	dash_timer.start()

	if has_dash_nova:
		_trigger_dash_nova()


func _on_dash_ended() -> void:
	is_dashing = false
	if visible:
		body_collision.disabled = false
	ship_visual.scale = Vector2.ONE
	_refresh_modulate()
	dash_cooldown_timer.start()
	_check_overlapping_hazards()


## Suspends combat control, pauses child timers, and disables collisions while keeping the ship visible for docking tweens.
func prepare_for_docking() -> void:
	set_physics_process(false)
	set_process(false)
	is_dashing = false
	dash_timer.stop()
	velocity = Vector2.ZERO
	ship_visual.scale = Vector2.ONE
	modulate = Color.WHITE
	body_collision.set_deferred("disabled", true)
	hitbox.set_deferred("monitoring", false)
	hitbox.set_deferred("monitorable", false)
	for timer: Timer in [invincibility_timer, rapid_fire_timer, wide_bullet_timer, dash_cooldown_timer, shoot_timer]:
		timer.paused = true


## Returns the autonomous Wingman Drone visual node when deployed (Tier 3+), or [code]null[/code].
func get_drone_node() -> Node2D:
	return _drone_node


## Activates or cleanly freezes the space ship (visibility, processing, collisions, and child timers) across boarding transitions.
func set_space_active(active: bool) -> void:
	visible = active
	set_physics_process(active)
	set_process(active)
	if not active:
		is_dashing = false
		dash_timer.stop()
		ship_visual.scale = Vector2.ONE
		velocity = Vector2.ZERO
		_drone_target = null
	if is_instance_valid(_drone_node):
		_drone_node.visible = active and float(SHIP_TIERS[current_tier]["drone_interval"]) > 0.0
	body_collision.set_deferred("disabled", not active)
	hitbox.set_deferred("monitoring", active)
	hitbox.set_deferred("monitorable", false)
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
	if not TouchControls.is_touch_active() and not _using_gamepad_aim:
		var delta_mouse := get_global_mouse_position() - global_position
		if delta_mouse.length_squared() > 0.001:
			aim_dir = delta_mouse.normalized()
	var tier := SHIP_TIERS[current_tier]
	var barrel_offset: float = tier["barrel_offset"]
	var dmg: int = int(tier["damage"])
	var tint: Color = tier["bullet_color"]
	var b_scale: float = float(tier["bullet_scale"])
	if barrel_offset > 0.0:
		var offset := aim_dir.orthogonal() * barrel_offset
		_spawn_projectile(projectile_scene, muzzle.global_position + offset, aim_dir, dmg, tint, b_scale)
		_spawn_projectile(projectile_scene, muzzle.global_position - offset, aim_dir, dmg, tint, b_scale)
	else:
		for angle: float in tier["angles"]:
			var direction := aim_dir.rotated(deg_to_rad(angle))
			_spawn_projectile(projectile_scene, muzzle.global_position, direction, dmg, tint, b_scale)

	shoot_timer.start()
	if use_rocket:
		rocket_shot_sfx.pitch_scale = randf_range(0.95, 1.05)
		rocket_shot_sfx.play()
	else:
		shoot_sfx.pitch_scale = randf_range(0.85, 1.26)
		shoot_sfx.play()


func _spawn_projectile(
	projectile_scene: PackedScene,
	spawn_pos: Vector2,
	dir: Vector2,
	dmg: int = 1,
	tint: Color = Color.WHITE,
	b_scale: float = 1.0
) -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	var speed_mult := overclock_speed_mult * (1.35 if not rapid_fire_timer.is_stopped() else 1.0)
	var instance := projectile_scene.instantiate()
	if instance is Bullet:
		var bullet := instance as Bullet
		bullet.global_position = spawn_pos
		bullet.direction = dir
		bullet.rotation = dir.angle()
		bullet.speed *= speed_mult
		bullet.damage = dmg
		bullet.configure_visual(tint, b_scale)
		bullet.pierce_left = bonus_pierce
		bullet.ricochet_left = bonus_ricochet
		root.add_child(bullet)
		bullet.reset_physics_interpolation()
	elif instance is Rocket:
		var rocket := instance as Rocket
		rocket.global_position = spawn_pos
		rocket.direction = dir
		rocket.rotation = dir.angle()
		rocket.speed *= speed_mult
		root.add_child(rocket)
		rocket.reset_physics_interpolation()
	elif instance is Node2D:
		var node := instance as Node2D
		node.global_position = spawn_pos
		node.rotation = dir.angle()
		root.add_child(node)
		node.reset_physics_interpolation()
	else:
		instance.free()


func _on_hitbox_body_entered(body: Node2D) -> void:
	if is_queued_for_deletion() or body.is_queued_for_deletion() or not body.is_in_group(&"enemies"):
		return
	take_hit()


func _check_overlapping_hazards() -> void:
	if not visible or hp <= 0 or is_dashing or not invincibility_timer.is_stopped() or not hitbox.monitoring:
		return
	for body: Node2D in hitbox.get_overlapping_bodies():
		if is_instance_valid(body) and not body.is_queued_for_deletion() and body.is_in_group(&"enemies"):
			take_hit()
			return


## Inflicts 1 damage unless hidden, dead, queued for deletion, dashing, or invincible; returns [code]true[/code] if applied.
func take_hit() -> bool:
	if not visible or is_queued_for_deletion() or hp <= 0 or is_dashing or not invincibility_timer.is_stopped():
		return false

	hp -= 1
	damaged.emit()
	health_changed.emit(hp)

	if hp <= 0:
		queue_free()
		died.emit()
	else:
		invincibility_timer.start()
		_refresh_modulate()
	return true


func _on_invincibility_ended() -> void:
	_refresh_modulate()
	_check_overlapping_hazards()


## Applies a collected space [enum Pickup.Type] effect (heal, Rapid Fire, or Rocket Volley) and plays pickup SFX.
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


## Immediately switches the ship visual and stats to [param new_tier] (clamped to valid tier bounds) without cutscene animation.
func set_ship_tier(new_tier: int) -> void:
	new_tier = clampi(new_tier, 0, ship_tiers.size() - 1)
	if new_tier == current_tier:
		return
	_apply_ship_tier_stats(new_tier)
	pickup_sfx.play()


## Coroutine that plays the charge-up, shockwave ring burst, and elastic settle animation while evolving to [param new_tier].
func evolve_to_tier(new_tier: int) -> void:
	new_tier = clampi(new_tier, 0, ship_tiers.size() - 1)
	if new_tier == current_tier:
		return

	if is_instance_valid(ship_upgrade_sfx):
		ship_upgrade_sfx.play()

	_spawn_evolution_ring(Color(0.32, 0.95, 1.0, 0.95), 54.0, 12.0, 0.24)
	var charge_tw := create_tween().set_parallel(true)
	charge_tw.tween_property(ship_visual, "scale", Vector2(0.80, 0.80), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	charge_tw.tween_property(self, "modulate", Color(2.3, 2.8, 3.3, 1.0), 0.22)
	await charge_tw.finished
	if not is_inside_tree():
		return

	_apply_ship_tier_stats(new_tier)
	ship_visual.scale = Vector2(1.42, 1.42)
	modulate = Color(3.2, 3.0, 2.3, 1.0)
	_spawn_evolution_ring(Color(1.0, 0.86, 0.32, 1.0), 16.0, 96.0, 0.42)
	_spawn_evolution_ring(Color(0.35, 0.96, 1.0, 0.9), 12.0, 68.0, 0.34)
	_spawn_evolution_burst()

	var settle_tw := create_tween().set_parallel(true)
	settle_tw.tween_property(ship_visual, "scale", Vector2.ONE, 0.44).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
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
	dash_cooldown_timer.wait_time = _initial_dash_cooldown * float(tier["dash_cooldown"])
	speed = _initial_speed + float(tier["speed_bonus"])
	_sync_tier_systems()


func _sync_tier_systems() -> void:
	var tier := SHIP_TIERS[current_tier]
	var has_drone := float(tier["drone_interval"]) > 0.0
	if has_drone and _drone_node == null:
		_drone_node = _create_wingman_drone_visual()
		add_child(_drone_node)
		_drone_node.global_position = global_position + Vector2(cos(_drone_angle), sin(_drone_angle)) * 46.0
		_drone_fire_timer = 0.35
	if is_instance_valid(_drone_node):
		_drone_node.visible = visible and has_drone
	if float(tier["emp_interval"]) > 0.0 and _emp_pulse_timer <= 0.0:
		_emp_pulse_timer = 1.2


func _create_wingman_drone_visual() -> Node2D:
	var drone := Node2D.new()
	drone.name = "WingmanDrone"
	drone.top_level = true
	drone.z_index = 4

	var hull := Polygon2D.new()
	hull.polygon = PackedVector2Array([
		Vector2(11, 0), Vector2(-6, -8), Vector2(-3, 0), Vector2(-6, 8)
	])
	hull.color = Color(0.28, 0.94, 1.0, 1.0)
	drone.add_child(hull)

	var core := Polygon2D.new()
	core.polygon = PackedVector2Array([
		Vector2(4, 0), Vector2(-2, -3.5), Vector2(-2, 3.5)
	])
	core.color = Color(1.0, 0.92, 0.45, 1.0)
	drone.add_child(core)

	var ring := Line2D.new()
	ring.closed = true
	ring.width = 1.6
	ring.default_color = Color(0.45, 0.96, 1.0, 0.55)
	var pts := PackedVector2Array()
	for i in range(16):
		var a := TAU * float(i) / 16.0
		pts.append(Vector2(cos(a), sin(a)) * 13.0)
	ring.points = pts
	drone.add_child(ring)
	return drone


func _update_wingman_drone(delta: float, shared_nearest: Node2D = null, has_shared_nearest: bool = false) -> void:
	var interval := float(SHIP_TIERS[current_tier]["drone_interval"])
	if interval <= 0.0 or not is_instance_valid(_drone_node):
		return
	_drone_angle = fposmod(_drone_angle + delta * 2.4, TAU)
	var orbit_world := global_position + Vector2(cos(_drone_angle), sin(_drone_angle)) * 46.0
	_drone_node.global_position = orbit_world

	var nearest: Node2D = null
	if has_shared_nearest:
		nearest = shared_nearest
		_drone_target = nearest
		_drone_retarget_timer = DRONE_RETARGET_INTERVAL
	else:
		_drone_retarget_timer -= delta
		if _drone_retarget_timer <= 0.0 or not is_instance_valid(_drone_target) or _drone_target.is_queued_for_deletion():
			_drone_target = _find_nearest_enemy()
			_drone_retarget_timer = DRONE_RETARGET_INTERVAL
		nearest = _drone_target

	if is_instance_valid(nearest) and not nearest.is_queued_for_deletion():
		_drone_node.look_at(nearest.global_position)
		_drone_fire_timer -= delta
		if _drone_fire_timer <= 0.0 and bullet_scene != null:
			_drone_fire_timer = interval
			var to_enemy := nearest.global_position - _drone_node.global_position
			var aim := to_enemy.normalized() if to_enemy.length_squared() > 0.001 else Vector2.RIGHT.rotated(_drone_node.global_rotation)
			_spawn_projectile(
				bullet_scene,
				_drone_node.global_position + aim * 12.0,
				aim,
				int(SHIP_TIERS[current_tier]["damage"]),
				Color(0.35, 1.45, 1.55, 1.0),
				0.82
			)
	else:
		_drone_node.global_rotation = _drone_angle + PI * 0.5


func _update_emp_pulse(delta: float) -> void:
	var tier := SHIP_TIERS[current_tier]
	var interval := float(tier["emp_interval"])
	if interval <= 0.0:
		return
	_emp_pulse_timer -= delta
	if _emp_pulse_timer > 0.0:
		return
	_emp_pulse_timer = interval
	var radius := float(tier["emp_radius"])
	var radius_sq := radius * radius
	var dmg := int(tier["emp_damage"])
	_spawn_evolution_ring(Color(0.35, 0.95, 1.0, 0.85), 14.0, radius, 0.42)
	_spawn_evolution_ring(Color(0.72, 0.55, 1.0, 0.55), 8.0, radius * 0.85, 0.36)

	var targets: Array[Node2D] = []
	for e: Node in get_tree().get_nodes_in_group(&"enemies"):
		if is_instance_valid(e) and not e.is_queued_for_deletion() and e is Node2D:
			var enemy := e as Node2D
			if global_position.distance_squared_to(enemy.global_position) <= radius_sq:
				targets.append(enemy)
	for enemy: Node2D in targets:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.has_method(&"take_damage"):
			enemy.take_damage(dmg)


func _spawn_evolution_ring(ring_color: Color, start_radius: float, end_radius: float, duration: float) -> void:
	# Draw sharp top-level arcs so rings stay crisp at 270px radius and unaffected by ship dash squash-stretch.
	var fx := Node2D.new()
	fx.top_level = true
	fx.global_position = global_position
	fx.z_index = 5
	fx.set_meta("r", start_radius)
	fx.set_meta("w", 5.0)
	fx.set_meta("a", ring_color.a)
	fx.draw.connect(func() -> void:
		var r: float = float(fx.get_meta("r"))
		var w: float = float(fx.get_meta("w"))
		var a: float = float(fx.get_meta("a"))
		var outer := Color(ring_color.r, ring_color.g, ring_color.b, a * 0.35)
		var core := Color(ring_color.r, ring_color.g, ring_color.b, a)
		fx.draw_arc(Vector2.ZERO, r, 0.0, TAU, 56, outer, w * 2.6, true)
		fx.draw_arc(Vector2.ZERO, r, 0.0, TAU, 56, core, w, true)
	)
	add_child(fx)

	var tw := fx.create_tween().set_parallel(true)
	tw.tween_method(func(val: float) -> void:
		if is_instance_valid(fx):
			fx.set_meta("r", val)
			fx.queue_redraw()
	, start_radius, end_radius, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(val: float) -> void:
		if is_instance_valid(fx):
			fx.set_meta("w", val)
	, 5.5, 1.2, duration)
	tw.tween_method(func(val: float) -> void:
		if is_instance_valid(fx):
			fx.set_meta("a", val)
	, ring_color.a, 0.0, duration).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(fx.queue_free)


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


## Applies a permanent boss-reward card by [param upgrade_id] ([code]piercing[/code], [code]ricochet[/code], [code]dash_nova[/code], [code]rocket_core[/code], [code]overclock[/code], [code]nano_repair[/code]).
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
			overclock_stacks = mini(overclock_stacks + 1, MAX_OVERCLOCK_STACKS)
			overclock_fire_mult = 1.0 / (1.0 + float(overclock_stacks) * 0.12)
			overclock_speed_mult = minf(1.0 + float(overclock_stacks) * 0.10, 1.45)
			_update_shoot_cooldown()
		"nano_repair":
			hp += 2
			health_changed.emit(hp)
			nano_repair_active = true


func _update_shoot_cooldown() -> void:
	var tier_interval: float = SHIP_TIERS[current_tier]["shot_interval"]
	var rapid_active := not rapid_fire_timer.is_stopped()
	var rapid_fire_multiplier := 0.68 if rapid_active else 1.0
	var min_floor := MIN_RAPID_FIRE_COOLDOWN if rapid_active else MIN_SHOOT_COOLDOWN
	var computed := _initial_shoot_wait_time * tier_interval * overclock_fire_mult * rapid_fire_multiplier
	shoot_timer.wait_time = maxf(computed, min_floor)


## Tracks space enemy kills for the Nano Repair upgrade, restoring +1 HP every 20 kills.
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
	var root := get_tree().current_scene
	if explosion_scene != null and root != null and get_tree().get_node_count_in_group(&"explosions") < Explosion.MAX_ACTIVE_EXPLOSIONS:
		var blast := explosion_scene.instantiate() as CPUParticles2D
		if blast != null:
			blast.global_position = global_position
			blast.scale = Vector2(2.0, 2.0)
			root.add_child(blast)

	var targets: Array[Node2D] = []
	for e: Node in get_tree().get_nodes_in_group(&"enemies"):
		if is_instance_valid(e) and not e.is_queued_for_deletion() and e is Node2D:
			var enemy := e as Node2D
			if global_position.distance_squared_to(enemy.global_position) <= DASH_NOVA_RADIUS_SQ:
				targets.append(enemy)
	for enemy: Node2D in targets:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.has_method(&"take_damage"):
			enemy.take_damage(2)
