class_name Boss
extends CharacterBody2D
## 5 farklı Boss tasarımını ve saldırı yapay zekasını (AI) tek sahnede yönetir.

signal defeated(death_position: Vector2, score_value: int)
signal hp_changed(current_hp: int, max_hp_val: int)
signal minion_spawned(minion: Node2D)

const BOSS_NAMES: Array[String] = [
	"THE SENTINEL",
	"CRIMSON CHARGER",
	"HIVE CARRIER",
	"PRISM CORE",
	"APEX OVERLORD",
]
# Ship tier now upgrades after each boss defeat (Tier 1 vs Boss 1 -> Tier 5 vs Boss 5 -> Tier 6 for Loop 2).
const BOSS_BASE_HP: Array[int] = [70, 140, 220, 300, 440]

@export var enemy_bullet_scene: PackedScene
@export var drone_scene: PackedScene

var boss_index: int = 0
var max_hp: int = 30
var hp: int = 30
var score_value: int = 25
var target: Node2D = null

var _action_timer: float = 0.0
var _secondary_timer: float = 0.0
var _spiral_angle: float = 0.0
var _flash_tween: Tween = null
var _hit_shield: float = 0.0
var _shader_time: float = 0.0

enum ChargeState { CHASE, AIM, DASH, STUN }

var _charge_state := ChargeState.CHASE
var _charge_timer: float = 1.6
var _charge_dir: Vector2 = Vector2.RIGHT

@onready var visuals: Array[Node2D] = [
	$BossVisual/Boss1,
	$BossVisual/Boss2,
	$BossVisual/Boss3,
	$BossVisual/Boss4,
	$BossVisual/Boss5,
]
@onready var aim_line: Line2D = $AimLine


func setup(index: int, player_target: Node2D, hp_multiplier: float = 1.0) -> void:
	boss_index = index % 5
	target = player_target
	max_hp = int(BOSS_BASE_HP[boss_index] * hp_multiplier)
	hp = max_hp
	score_value = 25 + boss_index * 15


func _ready() -> void:
	aim_line.visible = false
	for i in range(visuals.size()):
		visuals[i].visible = (i == boss_index)
	hp_changed.emit(hp, max_hp)


func get_boss_name() -> String:
	return BOSS_NAMES[boss_index]


func _get_active_shader_material() -> ShaderMaterial:
	if boss_index < 0 or boss_index >= visuals.size():
		return null
	var spr := visuals[boss_index].get_node_or_null("Sprite2D") as Sprite2D
	if spr and spr.material is ShaderMaterial:
		return spr.material as ShaderMaterial
	return null


func _process(delta: float) -> void:
	var mat := _get_active_shader_material()
	if mat == null:
		return
	_shader_time += delta
	var hp_ratio := float(hp) / float(maxi(max_hp, 1))
	var rage := clampf((0.40 - hp_ratio) / 0.40, 0.0, 1.0)
	var pulse_speed := lerpf(3.0, 11.0, rage)
	var pulse := lerpf(0.8, 1.8, rage) + sin(_shader_time * pulse_speed) * lerpf(0.35, 0.95, rage)
	_hit_shield = maxf(0.0, _hit_shield - delta * 4.5)
	mat.set_shader_parameter("rage_amount", rage)
	mat.set_shader_parameter("emission_pulse", pulse)
	mat.set_shader_parameter("hit_shield", _hit_shield)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return

	match boss_index:
		0:
			_ai_sentinel(delta)
		1:
			_ai_charger(delta)
		2:
			_ai_carrier(delta)
		3:
			_ai_prism(delta)
		4:
			_ai_overlord(delta)

	# Boss arenanın çok dışına çıkmasın
	var view_size := get_viewport_rect().size
	global_position = global_position.clamp(Vector2(36, 36), view_size - Vector2(36, 36))


# Boss 1: Yavaşça yaklaşır, 3'lü yelpaze mermi sıkar.
func _ai_sentinel(delta: float) -> void:
	var dir := (target.global_position - global_position).normalized()
	velocity = dir * 70.0
	move_and_slide()
	look_at(target.global_position)

	_action_timer += delta
	if _action_timer >= 1.5:
		_action_timer = 0.0
		_fire_fan(dir, 3, 18.0, 320.0)


# Boss 2: Kırmızı nişan çizgisi gösterir, ardından yüksek hızla dash atar ve sersemler.
func _ai_charger(delta: float, chase_speed: float = 110.0) -> void:
	_charge_timer -= delta
	match _charge_state:
		ChargeState.CHASE:
			var dir := (target.global_position - global_position).normalized()
			velocity = dir * chase_speed
			move_and_slide()
			look_at(target.global_position)
			if _charge_timer <= 0.0:
				_charge_state = ChargeState.AIM
				_charge_timer = 0.55
				_charge_dir = dir
				aim_line.visible = true
		ChargeState.AIM:
			velocity = Vector2.ZERO
			_charge_dir = (target.global_position - global_position).normalized()
			look_at(target.global_position)
			if _charge_timer <= 0.0:
				_charge_state = ChargeState.DASH
				_charge_timer = 0.45
				aim_line.visible = false
		ChargeState.DASH:
			velocity = _charge_dir * 720.0
			move_and_slide()
			if _charge_timer <= 0.0:
				_charge_state = ChargeState.STUN
				_charge_timer = 1.0
		ChargeState.STUN:
			velocity = Vector2.ZERO
			if _charge_timer <= 0.0:
				_charge_state = ChargeState.CHASE
				_charge_timer = 1.6


# Boss 3: Dronlar doğurur ve halka şeklinde mermi saçar.
func _ai_carrier(delta: float) -> void:
	var dir := (target.global_position - global_position).normalized()
	var dist := global_position.distance_to(target.global_position)
	velocity = dir * (65.0 if dist > 220.0 else -25.0)
	move_and_slide()
	look_at(target.global_position)

	_action_timer += delta
	if _action_timer >= 2.4:
		_action_timer = 0.0
		_spawn_minions(2)

	_secondary_timer += delta
	if _secondary_timer >= 2.8:
		_secondary_timer = 0.0
		_fire_ring(8, 250.0)


# Boss 4: Kendi etrafında döner ve mermi spiralleri ateşler.
func _ai_prism(delta: float) -> void:
	var dir := (target.global_position - global_position).normalized()
	velocity = dir * 55.0
	move_and_slide()
	rotation += 1.6 * delta

	_action_timer += delta
	if _action_timer >= 0.22:
		_action_timer = 0.0
		_spiral_angle += 0.35
		_spawn_enemy_bullet(Vector2.RIGHT.rotated(_spiral_angle), 280.0)
		_spawn_enemy_bullet(Vector2.RIGHT.rotated(_spiral_angle + PI), 280.0)


# Boss 5: 2 Fazlı Final Komutanı.
func _ai_overlord(delta: float) -> void:
	var dir := (target.global_position - global_position).normalized()
	var enraged := hp * 2 < max_hp

	if not enraged:
		_ai_charger(delta, 95.0)
		if _charge_state == ChargeState.CHASE:
			_action_timer += delta
		if _charge_state == ChargeState.CHASE and _action_timer >= 1.25:
			_action_timer = 0.0
			_fire_fan(dir, 5, 14.0, 350.0)
	else:
		# Faz 2: Öfkeli spiral + periyodik dronlar!
		aim_line.hide()
		velocity = dir * 115.0
		move_and_slide()
		rotation += 2.2 * delta
		_action_timer += delta
		if _action_timer >= 0.18:
			_action_timer = 0.0
			_spiral_angle += 0.42
			_spawn_enemy_bullet(Vector2.RIGHT.rotated(_spiral_angle), 310.0)
			_spawn_enemy_bullet(Vector2.RIGHT.rotated(_spiral_angle + PI * 0.66), 310.0)
			_spawn_enemy_bullet(Vector2.RIGHT.rotated(_spiral_angle + PI * 1.33), 310.0)
		_secondary_timer += delta
		if _secondary_timer >= 3.2:
			_secondary_timer = 0.0
			_spawn_minions(2)


func _fire_fan(base_dir: Vector2, count: int, step_deg: float, spd: float) -> void:
	var half := (count - 1) * 0.5
	for i in range(count):
		var angle := deg_to_rad((i - half) * step_deg)
		_spawn_enemy_bullet(base_dir.rotated(angle), spd)


func _fire_ring(count: int, spd: float) -> void:
	for i in range(count):
		var angle := TAU * (float(i) / float(count))
		_spawn_enemy_bullet(Vector2.RIGHT.rotated(angle), spd)


func _spawn_enemy_bullet(dir: Vector2, spd: float) -> void:
	if enemy_bullet_scene == null:
		return
	var b := enemy_bullet_scene.instantiate()
	b.global_position = global_position + dir * 28.0
	b.direction = dir
	b.speed = spd
	b.rotation = dir.angle()
	var root := get_tree().current_scene
	root.add_child(b)
	if root.has_method("play_enemy_shoot_sfx"):
		root.play_enemy_shoot_sfx(0.76, 0.94)


func _spawn_minions(count: int) -> void:
	if drone_scene == null or not is_instance_valid(target):
		return
	for i in range(count):
		var offset := Vector2(randf_range(-40, 40), randf_range(-40, 40))
		var m := drone_scene.instantiate()
		m.global_position = global_position + offset
		m.target = target
		m.scale = Vector2(0.75, 0.75)
		m.speed = 230.0
		get_tree().current_scene.add_child(m)
		minion_spawned.emit(m)


func take_damage(amount: int = 1) -> void:
	if is_queued_for_deletion():
		return

	hp = maxi(hp - amount, 0)
	hp_changed.emit(hp, max_hp)

	if hp <= 0:
		queue_free()
		defeated.emit(global_position, score_value)
	else:
		if _get_active_shader_material() != null:
			_hit_shield = 1.0
		else:
			if _flash_tween:
				_flash_tween.kill()
			modulate = Color(2.3, 2.3, 2.3, 1.0)
			_flash_tween = create_tween()
			_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.1)
