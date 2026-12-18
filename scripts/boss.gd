class_name Boss
extends CharacterBody2D
## Manages all five space boss encounters, their sub-50% HP Phase 2 rage escalation, and unique attack AI.
## Lazy-loads only the active boss's diffuse, normal, and emission textures on [method _ready] to save boot VRAM.

## Emitted immediately after queueing deletion when boss HP reaches zero.
signal defeated(death_position: Vector2, score_value: int)
## Emitted on spawn and whenever HP changes so the HUD boss bar stays synchronized.
signal hp_changed(current_hp: int, max_hp_val: int)
## Emitted whenever Hive Carrier or Apex Overlord spawns a flanking drone minion.
signal minion_spawned(minion: Node2D)

## Display titles for each of the five sector bosses, indexed by [member boss_index].
const BOSS_NAMES: Array[String] = [
	"THE SENTINEL",
	"CRIMSON CHARGER",
	"HIVE CARRIER",
	"PRISM CORE",
	"APEX OVERLORD",
]
## Baseline Loop 1 hit points for each boss (scaled by ship tier progression and loop multiplier).
const BOSS_BASE_HP: Array[int] = [70, 140, 220, 300, 440]
## Lazy-loaded diffuse, normal, emission texture paths and specular shininess per boss archetype.
const BOSS_ASSET_CONFIGS: Array[Dictionary] = [
	{
		"diffuse": "res://assets/sprites/space/boss1_sentinel.png",
		"normal": "res://assets/sprites/maps/space/boss1_sentinel_normal.png",
		"emission": "res://assets/sprites/maps/space/boss1_sentinel_emission.png",
		"specular_shininess": 0.5,
	},
	{
		"diffuse": "res://assets/sprites/space/boss2_crimson_charger.png",
		"normal": "res://assets/sprites/maps/space/boss2_crimson_charger_normal.png",
		"emission": "res://assets/sprites/maps/space/boss2_crimson_charger_emission.png",
		"specular_shininess": 0.55,
	},
	{
		"diffuse": "res://assets/sprites/space/boss3_hive_carrier.png",
		"normal": "res://assets/sprites/maps/space/boss3_hive_carrier_normal.png",
		"emission": "res://assets/sprites/maps/space/boss3_hive_carrier_emission.png",
		"specular_shininess": 0.5,
	},
	{
		"diffuse": "res://assets/sprites/space/boss4_prism_core.png",
		"normal": "res://assets/sprites/maps/space/boss4_prism_core_normal.png",
		"emission": "res://assets/sprites/maps/space/boss4_prism_core_emission.png",
		"specular_shininess": 0.65,
	},
	{
		"diffuse": "res://assets/sprites/space/boss5_apex_overlord.png",
		"normal": "res://assets/sprites/maps/space/boss5_apex_overlord_normal.png",
		"emission": "res://assets/sprites/maps/space/boss5_apex_overlord_emission.png",
		"specular_shininess": 0.55,
	},
]

const LASER_TELEGRAPH_TIME: float = 0.88
const LASER_SWEEP_TIME: float = 1.55
const LASER_HIT_RADIUS: float = 18.0

## Dash combo phases used by Crimson Charger and Apex Overlord.
enum ChargeState { CHASE, AIM, DASH, STUN }
## Sweeping laser beam phases used by The Sentinel and Apex Overlord.
enum LaserState { IDLE, TELEGRAPH, SWEEP }

## Hostile energy bullet scene used by boss fans, rings, spirals, and dash wakes.
@export var enemy_bullet_scene: PackedScene
## Drone enemy scene spawned by Hive Carrier and Apex Overlord.
@export var drone_scene: PackedScene

var boss_index: int = 0
var max_hp: int = 30
var hp: int = 30
var score_value: int = 25
var target: Node2D = null

var _action_timer: float = 0.0
var _secondary_timer: float = 0.0
var _tertiary_timer: float = 0.0
var _spiral_angle: float = 0.0
var _spiral_dir: float = 1.0
var _fan_toggle: bool = false
var _flash_tween: Tween = null
var _hit_shield: float = 0.0
var _shader_time: float = 0.0
var _active_shader_material: ShaderMaterial = null

var _charge_state: ChargeState = ChargeState.CHASE
var _charge_timer: float = 1.4
var _charge_dir: Vector2 = Vector2.RIGHT
var _dashes_remaining: int = 2
var _wake_timer: float = 0.0

var _laser_state: LaserState = LaserState.IDLE
var _laser_timer: float = 0.0
var _laser_cooldown: float = 2.0
var _laser_angle: float = 0.0
var _laser_sweep_dir: float = 1.0
var _laser_sweep_speed: float = 1.18
var _laser_twin: bool = false
var _laser_canvas: Node2D = null

var _pending_ring_timer: float = -1.0

var _blink_cooldown: float = 4.2
var _blink_telegraph_timer: float = -1.0
var _blink_target: Vector2 = Vector2.ZERO
var _blink_marker: Line2D = null

var _overlord_mode: int = 0
var _overlord_mode_timer: float = 4.2
var _overlord_phase2_init: bool = false

@onready var visuals: Array[Node2D] = [
	$BossVisual/Boss1,
	$BossVisual/Boss2,
	$BossVisual/Boss3,
	$BossVisual/Boss4,
	$BossVisual/Boss5,
]
@onready var aim_line: Line2D = $AimLine


## Configures boss archetype [param index], target [param player_target], and loop [param hp_multiplier] before tree entry.
func setup(index: int, player_target: Node2D, hp_multiplier: float = 1.0) -> void:
	boss_index = posmod(index, BOSS_NAMES.size())
	target = player_target
	max_hp = int(BOSS_BASE_HP[boss_index] * hp_multiplier)
	hp = max_hp
	score_value = 25 + boss_index * 15


func _ready() -> void:
	aim_line.visible = false
	for i in range(visuals.size()):
		visuals[i].visible = (i == boss_index)
	_load_active_boss_textures()
	_create_laser_nodes()
	hp_changed.emit(hp, max_hp)


## Returns [code]true[/code] once the boss drops to or below 50% of [member max_hp].
func is_phase_two() -> bool:
	return hp * 2 <= max_hp


## Returns the uppercase display title for the active [member boss_index].
func get_boss_name() -> String:
	return BOSS_NAMES[boss_index]


## Returns the currently active boss visual subtree (used to duplicate only the defeated boss's wreck).
func get_active_visual() -> Node2D:
	if boss_index >= 0 and boss_index < visuals.size():
		return visuals[boss_index]
	return null


func _load_active_boss_textures() -> void:
	_active_shader_material = null
	if boss_index < 0 or boss_index >= visuals.size():
		return
	var spr := visuals[boss_index].get_node_or_null("Sprite2D") as Sprite2D
	if spr == null:
		return
	var cfg: Dictionary = BOSS_ASSET_CONFIGS[boss_index]
	var diffuse_tex := load(String(cfg["diffuse"])) as Texture2D
	var normal_tex := load(String(cfg["normal"])) as Texture2D
	var emission_tex := load(String(cfg["emission"])) as Texture2D
	if diffuse_tex != null:
		var canvas_tex := CanvasTexture.new()
		canvas_tex.diffuse_texture = diffuse_tex
		canvas_tex.normal_texture = normal_tex
		canvas_tex.specular_shininess = float(cfg["specular_shininess"])
		spr.texture = canvas_tex
	if spr.material is ShaderMaterial:
		_active_shader_material = spr.material as ShaderMaterial
		_active_shader_material.set_shader_parameter(&"normal_map_tex", normal_tex)
		_active_shader_material.set_shader_parameter(&"emission_mask", emission_tex)
		_active_shader_material.set_shader_parameter(&"rage_amount", 0.0)
		_active_shader_material.set_shader_parameter(&"emission_pulse", 1.2)
		_active_shader_material.set_shader_parameter(&"hit_shield", 0.0)


func _create_laser_nodes() -> void:
	_laser_canvas = Node2D.new()
	_laser_canvas.name = "LaserFX"
	_laser_canvas.top_level = true
	_laser_canvas.z_index = 6
	_laser_canvas.draw.connect(_on_laser_canvas_draw)
	add_child(_laser_canvas)


func _hide_lasers() -> void:
	_laser_state = LaserState.IDLE
	if is_instance_valid(_laser_canvas):
		_laser_canvas.queue_redraw()


func _clear_blink_marker() -> void:
	if is_instance_valid(_blink_marker):
		_blink_marker.queue_free()
	_blink_marker = null


func _get_laser_beam_length() -> float:
	return get_viewport_rect().size.length() + 100.0


func _process(delta: float) -> void:
	if _active_shader_material == null:
		return
	_shader_time += delta
	var hp_ratio := float(hp) / float(maxi(max_hp, 1))
	var rage := clampf((0.50 - hp_ratio) / 0.50, 0.0, 1.0)
	var pulse_speed := lerpf(3.0, 11.5, rage)
	var pulse := lerpf(0.8, 1.85, rage) + sin(_shader_time * pulse_speed) * lerpf(0.35, 0.95, rage)
	_hit_shield = maxf(0.0, _hit_shield - delta * 4.5)
	_active_shader_material.set_shader_parameter(&"rage_amount", rage)
	_active_shader_material.set_shader_parameter(&"emission_pulse", pulse)
	_active_shader_material.set_shader_parameter(&"hit_shield", _hit_shield)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		_hide_lasers()
		return

	match boss_index:
		0:
			_ai_sentinel(delta)
		1:
			_ai_charger(delta, 115.0, false)
		2:
			_ai_carrier(delta)
		3:
			_ai_prism(delta)
		4:
			_ai_overlord(delta)

	var view_size := get_viewport_rect().size
	global_position = global_position.clamp(Vector2(44, 44), view_size - Vector2(44, 44))


func _get_lead_dir(projectile_speed: float) -> Vector2:
	var to_target := target.global_position - global_position
	var dist := to_target.length()
	var predicted := target.global_position
	if target is CharacterBody2D:
		var travel_time := clampf(dist / maxf(projectile_speed, 1.0), 0.0, 0.52)
		predicted += (target as CharacterBody2D).velocity * travel_time * 0.62
	var dir := predicted - global_position
	return dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT


## Boss 1 (The Sentinel): fires staggered bullet fans and periodic telegraphed sweeping laser beams.
func _ai_sentinel(delta: float) -> void:
	var p2 := is_phase_two()
	var dir := (target.global_position - global_position).normalized()

	if _laser_state != LaserState.IDLE:
		velocity = Vector2.ZERO
		_process_sweeping_laser(delta)
		return

	velocity = dir * (88.0 if p2 else 74.0)
	move_and_slide()
	look_at(target.global_position)

	_action_timer += delta
	var fan_cd := 1.20 if p2 else 1.45
	if _action_timer >= fan_cd:
		_action_timer = 0.0
		_fan_toggle = not _fan_toggle
		if p2:
			var count := 5 if _fan_toggle else 4
			_fire_fan(_get_lead_dir(340.0), count, 15.0, 345.0)
		else:
			_fire_fan(dir, 3, 18.0, 325.0)

	_laser_cooldown -= delta
	if _laser_cooldown <= 0.0:
		_laser_cooldown = 3.2 if p2 else 4.0
		_start_sweeping_laser(false, 1.32 if p2 else 1.16)


func _start_sweeping_laser(twin: bool, sweep_rad_per_sec: float) -> void:
	var base_angle := (target.global_position - global_position).angle()
	_laser_sweep_dir = 1.0 if randf() < 0.5 else -1.0
	var half_arc := deg_to_rad(48.0)
	_laser_angle = base_angle - _laser_sweep_dir * half_arc
	_laser_sweep_speed = sweep_rad_per_sec
	_laser_twin = twin
	_laser_state = LaserState.TELEGRAPH
	_laser_timer = LASER_TELEGRAPH_TIME
	rotation = _laser_angle
	if is_instance_valid(_laser_canvas):
		_laser_canvas.queue_redraw()


func _process_sweeping_laser(delta: float) -> void:
	_laser_timer -= delta
	var beam_len := _get_laser_beam_length()

	if _laser_state == LaserState.TELEGRAPH:
		if _laser_timer <= 0.0:
			_laser_state = LaserState.SWEEP
			_laser_timer = LASER_SWEEP_TIME
			var root := get_tree().current_scene
			if root != null and root.has_method(&"play_enemy_shoot_sfx"):
				root.play_enemy_shoot_sfx(0.50, 0.60)
	elif _laser_state == LaserState.SWEEP:
		_laser_angle += _laser_sweep_dir * _laser_sweep_speed * delta
		rotation = _laser_angle
		var dir1 := Vector2.RIGHT.rotated(_laser_angle)
		var start1 := global_position + dir1 * 28.0
		var end1 := global_position + dir1 * beam_len
		# Deal damage throughout the full sweep except the final 0.14s power-down fade.
		if _laser_timer > 0.14:
			_check_laser_hit(start1, end1)
			if _laser_twin:
				var dir2 := -dir1
				_check_laser_hit(global_position + dir2 * 28.0, global_position + dir2 * beam_len)
		if _laser_timer <= 0.0:
			_hide_lasers()
			return

	if is_instance_valid(_laser_canvas):
		_laser_canvas.queue_redraw()


func _on_laser_canvas_draw() -> void:
	if _laser_state == LaserState.IDLE or not is_instance_valid(_laser_canvas):
		return
	var dir1 := Vector2.RIGHT.rotated(_laser_angle)
	_draw_single_laser(dir1)
	if _laser_twin:
		_draw_single_laser(-dir1)


func _draw_single_laser(dir: Vector2) -> void:
	var start_pt := global_position + dir * 28.0
	var max_len := _get_laser_beam_length()

	if _laser_state == LaserState.TELEGRAPH:
		var p := clampf(1.0 - (_laser_timer / LASER_TELEGRAPH_TIME), 0.0, 1.0)
		var flicker := 0.45 + 0.55 * absf(sin(_laser_timer * lerpf(18.0, 56.0, p)))
		var alpha := clampf(lerpf(0.14, 0.92, pow(p, 1.15)) * flicker, 0.06, 0.96)
		var core_w := lerpf(2.0, 7.5, p * p)
		var dash_len := lerpf(16.0, 120.0, p * p)
		var gap_len := lerpf(46.0, 2.0, p)
		var step := dash_len + gap_len
		var offset := fmod((1.0 - p) * 260.0, step)
		var dist := -offset
		var outer_col := Color(1.0, 0.06, 0.10, alpha * 0.38)
		var inner_col := Color(1.0, 0.16, 0.18, alpha)
		while dist < max_len:
			var seg_a := maxf(dist, 0.0)
			var seg_b := minf(dist + dash_len, max_len)
			if seg_b > seg_a + 1.0:
				var pa := start_pt + dir * seg_a
				var pb := start_pt + dir * seg_b
				_laser_canvas.draw_line(pa, pb, outer_col, core_w * 2.4, true)
				_laser_canvas.draw_line(pa, pb, inner_col, core_w, true)
			dist += step
		var orb_r := lerpf(4.0, 15.0, p)
		_laser_canvas.draw_circle(start_pt, orb_r * 1.45, Color(1.0, 0.08, 0.12, alpha * 0.45))
		_laser_canvas.draw_circle(start_pt, orb_r * 0.65, Color(1.0, 0.72, 0.72, alpha * 0.85))
	elif _laser_state == LaserState.SWEEP:
		var end_pt := start_pt + dir * max_len
		var power_scale := 1.0
		if _laser_timer < 0.16:
			power_scale = clampf(_laser_timer / 0.16, 0.0, 1.0)
		elif _laser_timer > LASER_SWEEP_TIME - 0.10:
			power_scale = 1.25
		var pulse := 1.0 + sin(_laser_timer * 44.0) * 0.12
		var w := power_scale * pulse
		_laser_canvas.draw_line(start_pt, end_pt, Color(1.0, 0.05, 0.10, 0.34 * power_scale), 30.0 * w, true)
		_laser_canvas.draw_line(start_pt, end_pt, Color(1.0, 0.10, 0.14, 0.94 * power_scale), 16.0 * w, true)
		_laser_canvas.draw_line(start_pt, end_pt, Color(1.0, 0.90, 0.92, 0.98 * power_scale), 6.0 * w, true)
		_laser_canvas.draw_circle(start_pt, 18.0 * w, Color(1.0, 0.12, 0.14, 0.88 * power_scale))
		_laser_canvas.draw_circle(start_pt, 8.5 * w, Color(1.0, 0.95, 0.95, 0.98 * power_scale))


func _check_laser_hit(start_pt: Vector2, end_pt: Vector2) -> void:
	if not is_instance_valid(target) or not target.has_method(&"take_hit"):
		return
	var closest := Geometry2D.get_closest_point_to_segment(target.global_position, start_pt, end_pt)
	if closest.distance_squared_to(target.global_position) <= LASER_HIT_RADIUS * LASER_HIT_RADIUS:
		target.take_hit()


## Boss 2 (Crimson Charger): chains 2-dash (P1) or 3-dash (P2) lead-aimed charges shedding orthogonal wake shots.
func _ai_charger(delta: float, chase_speed: float = 115.0, burst_on_stop: bool = false) -> void:
	var p2 := is_phase_two()
	_charge_timer -= delta
	match _charge_state:
		ChargeState.CHASE:
			var dir := (target.global_position - global_position).normalized()
			velocity = dir * (chase_speed * (1.15 if p2 else 1.0))
			move_and_slide()
			look_at(target.global_position)
			if _charge_timer <= 0.0:
				_dashes_remaining = 3 if p2 else 2
				_enter_charge_aim()
		ChargeState.AIM:
			velocity = Vector2.ZERO
			_charge_dir = _get_lead_dir(740.0)
			rotation = _charge_dir.angle()
			if _charge_timer <= 0.0:
				_charge_state = ChargeState.DASH
				_charge_timer = 0.40
				_wake_timer = 0.08
				aim_line.visible = false
		ChargeState.DASH:
			velocity = _charge_dir * (780.0 if p2 else 730.0)
			move_and_slide()
			_wake_timer -= delta
			if _wake_timer <= 0.0:
				_wake_timer = 0.13
				var perp := _charge_dir.orthogonal()
				_spawn_enemy_bullet(perp, 185.0)
				_spawn_enemy_bullet(-perp, 185.0)
			if _charge_timer <= 0.0:
				if burst_on_stop:
					_fire_ring(8, 260.0)
				_dashes_remaining -= 1
				if _dashes_remaining > 0:
					_enter_charge_aim()
				else:
					_charge_state = ChargeState.STUN
					_charge_timer = 0.65
		ChargeState.STUN:
			velocity = Vector2.ZERO
			if _charge_timer <= 0.0:
				_charge_state = ChargeState.CHASE
				_charge_timer = 1.15 if p2 else 1.40


func _enter_charge_aim() -> void:
	_charge_state = ChargeState.AIM
	_charge_timer = 0.42
	_charge_dir = (target.global_position - global_position).normalized()
	rotation = _charge_dir.angle()
	aim_line.visible = true


## Boss 3 (Hive Carrier): strafes at medium range while deploying flanking drones, offset double rings, and P2 lead fans.
func _ai_carrier(delta: float) -> void:
	var p2 := is_phase_two()
	var dir := (target.global_position - global_position).normalized()
	var dist := global_position.distance_to(target.global_position)
	var strafe := dir.orthogonal() * sin(_shader_time * 1.4) * 55.0
	velocity = dir * (72.0 if dist > 230.0 else -30.0) + strafe
	move_and_slide()
	look_at(target.global_position)

	_action_timer += delta
	if _action_timer >= (2.1 if p2 else 2.5):
		_action_timer = 0.0
		_spawn_flanking_minions(2)

	_secondary_timer += delta
	if _secondary_timer >= (2.3 if p2 else 2.7):
		_secondary_timer = 0.0
		_fire_ring(10, 255.0, 0.0)
		_pending_ring_timer = 0.42

	if _pending_ring_timer > 0.0:
		_pending_ring_timer -= delta
		if _pending_ring_timer <= 0.0:
			_fire_ring(10, 275.0, TAU / 20.0)

	if p2:
		_tertiary_timer += delta
		if _tertiary_timer >= 2.1:
			_tertiary_timer = 0.0
			_fire_fan(_get_lead_dir(360.0), 3, 12.0, 360.0)


## Boss 4 (Prism Core): fires reversing 2-arm (P1) or 4-arm (P2) spirals punctuated by telegraphed Phase-Blink teleports.
func _ai_prism(delta: float) -> void:
	var p2 := is_phase_two()
	if _process_blink(delta, true):
		return

	var dir := (target.global_position - global_position).normalized()
	velocity = dir * (68.0 if p2 else 56.0)
	move_and_slide()
	rotation += (2.1 if p2 else 1.6) * _spiral_dir * delta

	_secondary_timer += delta
	if _secondary_timer >= 3.2:
		_secondary_timer = 0.0
		_spiral_dir *= -1.0

	_action_timer += delta
	var fire_cd := 0.22 if p2 else 0.20
	if _action_timer >= fire_cd:
		_action_timer = 0.0
		_spiral_angle += 0.34 * _spiral_dir
		var arms := 4 if p2 else 2
		for i in range(arms):
			var a := _spiral_angle + TAU * (float(i) / float(arms))
			_spawn_enemy_bullet(Vector2.RIGHT.rotated(a), 300.0 if p2 else 280.0)

	_blink_cooldown -= delta
	if _blink_cooldown <= 0.0:
		_blink_cooldown = 3.7 if p2 else 4.8
		_start_blink_telegraph()


func _start_blink_telegraph() -> void:
	var view := get_viewport_rect().size
	var best := Vector2(view.x * 0.5, view.y * 0.5)
	var furthest_cand := best
	var furthest_dist := -1.0
	var found_ideal := false
	for _i in range(10):
		var cand := Vector2(randf_range(96.0, view.x - 96.0), randf_range(96.0, view.y - 96.0))
		var dist_target := cand.distance_to(target.global_position)
		if dist_target > furthest_dist:
			furthest_dist = dist_target
			furthest_cand = cand
		if dist_target >= 260.0 and cand.distance_to(global_position) >= 240.0:
			best = cand
			found_ideal = true
			break
	if not found_ideal:
		best = furthest_cand
	_blink_target = best
	_blink_telegraph_timer = 0.55

	_clear_blink_marker()
	var ring := Line2D.new()
	ring.top_level = true
	ring.closed = true
	ring.width = 3.5
	ring.default_color = Color(0.35, 0.96, 1.0, 0.9)
	ring.z_index = 5
	var pts := PackedVector2Array()
	for i in range(28):
		var a := TAU * float(i) / 28.0
		pts.append(Vector2(cos(a), sin(a)) * 42.0)
	ring.points = pts
	ring.global_position = _blink_target
	add_child(ring)
	_blink_marker = ring


func _process_blink(delta: float, burst_after: bool) -> bool:
	if _blink_telegraph_timer < 0.0:
		return false
	velocity = Vector2.ZERO
	_blink_telegraph_timer -= delta
	if is_instance_valid(_blink_marker):
		var s := clampf(_blink_telegraph_timer / 0.55, 0.15, 1.0)
		_blink_marker.scale = Vector2.ONE * (0.45 + s * 0.85)
	if _blink_telegraph_timer <= 0.0:
		_blink_telegraph_timer = -1.0
		_clear_blink_marker()
		global_position = _blink_target
		reset_physics_interpolation()
		if burst_after:
			_fire_ring(8, 265.0)
		return false
	return true


## Boss 5 (Apex Overlord): opens with dashes and 5-shot fans (P1), then cycles Blink+Twin Lasers, 3-arm Vortex+Drones, and Triple Dash+Nova (P2).
func _ai_overlord(delta: float) -> void:
	if not is_phase_two():
		_ai_charger(delta, 100.0, false)
		if _charge_state == ChargeState.CHASE:
			_action_timer += delta
			if _action_timer >= 1.20:
				_action_timer = 0.0
				_fire_fan(_get_lead_dir(360.0), 5, 13.0, 360.0)
		return

	if not _overlord_phase2_init:
		_overlord_phase2_init = true
		aim_line.visible = false
		_charge_state = ChargeState.CHASE
		_overlord_mode = 0
		_overlord_mode_timer = 3.2
		_start_blink_telegraph()
		_laser_cooldown = 0.25

	if _process_blink(delta, false):
		return

	if _laser_state != LaserState.IDLE:
		velocity = Vector2.ZERO
		_process_sweeping_laser(delta)
		return

	_overlord_mode_timer -= delta
	if _overlord_mode_timer <= 0.0 and _charge_state != ChargeState.DASH:
		aim_line.visible = false
		_hide_lasers()
		_overlord_mode = (_overlord_mode + 1) % 3
		if _overlord_mode == 0:
			_overlord_mode_timer = 3.2
			_start_blink_telegraph()
			_laser_cooldown = 0.25
		elif _overlord_mode == 1:
			_overlord_mode_timer = 4.2
			_action_timer = 0.0
			_secondary_timer = 1.4
		else:
			_overlord_mode_timer = 4.4
			_charge_state = ChargeState.CHASE
			_charge_timer = 0.25

	match _overlord_mode:
		0:
			_laser_cooldown -= delta
			if _laser_cooldown <= 0.0:
				_laser_cooldown = 99.0
				_overlord_mode_timer = 0.15
				_start_sweeping_laser(true, 1.18)
		1:
			var dir := (target.global_position - global_position).normalized()
			velocity = dir * 105.0
			move_and_slide()
			rotation += 2.3 * delta
			_action_timer += delta
			if _action_timer >= 0.17:
				_action_timer = 0.0
				_spiral_angle += 0.42
				for i in range(3):
					_spawn_enemy_bullet(Vector2.RIGHT.rotated(_spiral_angle + TAU * (float(i) / 3.0)), 320.0)
			_secondary_timer += delta
			if _secondary_timer >= 2.2:
				_secondary_timer = 0.0
				_spawn_flanking_minions(2)
		2:
			_ai_charger(delta, 115.0, true)


func _fire_fan(base_dir: Vector2, count: int, step_deg: float, spd: float) -> void:
	var half := (count - 1) * 0.5
	for i in range(count):
		var angle := deg_to_rad((i - half) * step_deg)
		_spawn_enemy_bullet(base_dir.rotated(angle), spd)


func _fire_ring(count: int, spd: float, angle_offset: float = 0.0) -> void:
	for i in range(count):
		var angle := angle_offset + TAU * (float(i) / float(count))
		_spawn_enemy_bullet(Vector2.RIGHT.rotated(angle), spd)


func _spawn_enemy_bullet(dir: Vector2, spd: float) -> void:
	if enemy_bullet_scene == null:
		return
	var root := get_tree().current_scene
	if root == null:
		return
	var b := enemy_bullet_scene.instantiate() as EnemyBullet
	if b == null:
		return
	b.global_position = global_position + dir * 28.0
	b.direction = dir
	b.speed = spd
	b.rotation = dir.angle()
	root.add_child(b)
	b.reset_physics_interpolation()
	if root.has_method(&"play_enemy_shoot_sfx"):
		root.play_enemy_shoot_sfx(0.76, 0.94)


func _spawn_flanking_minions(count: int) -> void:
	if drone_scene == null or not is_instance_valid(target):
		return
	var root := get_tree().current_scene
	if root == null:
		return
	var active_count := get_tree().get_node_count_in_group(&"enemies")
	var to_player := (target.global_position - global_position).normalized()
	var perp := to_player.orthogonal()
	var view := get_viewport_rect().size
	for i in range(count):
		if active_count >= Enemy.MAX_ACTIVE_ENEMIES:
			break
		var side := -1.0 if (i % 2 == 0) else 1.0
		var spawn_pos := (global_position + perp * side * 95.0 + to_player * 24.0).clamp(Vector2(28, 28), view - Vector2(28, 28))
		var m := drone_scene.instantiate() as Enemy
		if m == null:
			continue
		m.global_position = spawn_pos
		m.target = target
		m.scale = Vector2(0.76, 0.76)
		m.speed = 250.0
		root.add_child(m)
		m.reset_physics_interpolation()
		active_count += 1
		minion_spawned.emit(m)


## Applies [param amount] damage, triggering the Fresnel shield flash or freeing the boss and emitting [signal defeated].
func take_damage(amount: int = 1) -> void:
	if is_queued_for_deletion():
		return

	hp = maxi(hp - amount, 0)
	hp_changed.emit(hp, max_hp)

	if hp <= 0:
		_hide_lasers()
		_clear_blink_marker()
		queue_free()
		defeated.emit(global_position, score_value)
	else:
		if _active_shader_material != null:
			_hit_shield = 1.0
		else:
			if is_instance_valid(_flash_tween):
				_flash_tween.kill()
			modulate = Color(2.3, 2.3, 2.3, 1.0)
			_flash_tween = create_tween()
			_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.1)
