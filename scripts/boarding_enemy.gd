extends CharacterBody2D
class_name BoardingEnemy
## Boss gemisi içindeki düşman mürettebat (Cyborg Trooper).
## Finite State Machine (PATROL -> CHASE -> WINDUP -> ATTACK -> HURT),
## yakınlık sensörü (Proximity Aggro), ayrışma kuvveti ve akıllı platform Jump AI kullanır.

signal damaged(amount: int)
signal defeated(enemy: BoardingEnemy)

enum State { PATROL, CHASE, WINDUP, ATTACK, HURT }

const THEME_SHADER := preload("res://assets/shaders/boarding_enemy_theme.gdshader")
const SHIP_THEMES: Array[Dictionary] = [
	# 0: The Sentinel (Soğuk Kobalt Mavi Zırh + Elektrik Cyan Bıçak/Vizör)
	{
		"strength": 1.0,
		"armor": Color(0.10, 0.62, 1.0),
		"desat": 0.0,
		"bright": 1.18,
		"blade": Color(0.32, 0.98, 1.0),
		"boost": 1.32,
		"metal": Color(0.72, 0.90, 1.24),
		"metal_str": 0.55,
		"metal_bright": 1.06,
	},
	# 1: Crimson Charger (Erimiş Kehribar-Turuncu Zırh + Güneş Sarısı Plazma)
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
	# 2: Hive Carrier (Biyo-Mor Kitin Zırh + Toksik Asit Yeşili Plazma)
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
	# 3: Prism Core (Parlak İnci-Beyaz Kristal Zırh + Altın/Prizma Plazma)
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
	# 4: Apex Overlord (Orijinal Obsidyen & Kan Kızılı)
	{
		"strength": 0.0,
		"rim": 0.78,
	},
]

@export_group("Statlar")
@export var max_hp: int = 6
@export var attack_damage: int = 1
@export var ship_theme_index: int = 4

@export_group("Devriye & Yakınlık Sensörü")
@export var aggro_radius: float = 300.0
@export var patrol_distance: float = 68.0
@export var patrol_speed_mult: float = 0.42
@export var patrol_pause_time: float = 0.7

@export_group("Hareket & Jump AI")
@export var move_speed: float = 175.0
@export var jump_velocity: float = -690.0
@export var gravity: float = 1400.0
@export var attack_range: float = 78.0
@export var jump_cooldown: float = 1.4
@export var separation_radius: float = 68.0
@export var separation_strength: float = 165.0

@export_group("Saldırı Zamanlaması")
@export var windup_time: float = 0.34
@export var attack_time: float = 0.28
@export var attack_cooldown: float = 0.9
@export var hurt_stagger_time: float = 0.22

var hp: int
var target: CharacterBody2D = null
var facing_dir: int = -1
var state: State = State.PATROL

var _spawn_origin: Vector2 = Vector2.ZERO
var _patrol_dir: int = -1
var _patrol_wait_timer: float = 0.0

# Her düşmanın birbirinin klonu gibi davranmaması için bireysel varyasyonlar
var _personal_speed: float = 175.0
var _personal_attack_cd: float = 0.9
var _preferred_side: float = 0.0
var _platform_react_timer: float = 0.0
var _platform_react_delay: float = 0.45

var _state_timer: float = 0.0
var _attack_cd_timer: float = 0.0
var _jump_cd_timer: float = 0.0
var _has_hit_this_attack: bool = false
var _flash_tween: Tween = null
var _alert_base_y: float = -146.0

@onready var visual: Node2D = $Visual
@onready var anim_sprite: AnimatedSprite2D = $Visual/AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var hp_bar: ProgressBar = $HPBar
@onready var alert_label: Label = $AlertLabel


func _ready() -> void:
	hp = max_hp
	_spawn_origin = global_position
	_alert_base_y = alert_label.position.y
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	hp_bar.visible = false
	alert_label.visible = false
	attack_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)

	_personal_speed = move_speed * randf_range(0.84, 1.15)
	_personal_attack_cd = attack_cooldown * randf_range(0.85, 1.35)
	_platform_react_delay = randf_range(0.35, 0.95)
	_preferred_side = [-1.0, 0.0, 1.0][randi() % 3]
	_patrol_dir = -1 if randf() < 0.5 else 1
	facing_dir = _patrol_dir
	_apply_facing()
	apply_ship_theme(ship_theme_index)


func apply_ship_theme(theme_idx: int) -> void:
	ship_theme_index = clampi(theme_idx, 0, SHIP_THEMES.size() - 1)
	if anim_sprite == null or not is_instance_valid(anim_sprite):
		return
	var cfg: Dictionary = SHIP_THEMES[ship_theme_index]
	var strength := float(cfg.get("strength", 0.0))
	var mat := ShaderMaterial.new()
	mat.shader = THEME_SHADER
	mat.set_shader_parameter("theme_strength", strength)
	mat.set_shader_parameter("rim_strength", float(cfg.get("rim", 0.0)))
	if strength > 0.0:
		mat.set_shader_parameter("armor_tint", cfg["armor"])
		mat.set_shader_parameter("armor_desaturate", float(cfg["desat"]))
		mat.set_shader_parameter("armor_brightness", float(cfg["bright"]))
		mat.set_shader_parameter("blade_color", cfg["blade"])
		mat.set_shader_parameter("blade_boost", float(cfg["boost"]))
		mat.set_shader_parameter("metal_tint", cfg["metal"])
		mat.set_shader_parameter("metal_tint_strength", float(cfg["metal_str"]))
		mat.set_shader_parameter("metal_brightness", float(cfg.get("metal_bright", 1.0)))
	anim_sprite.material = mat


func _physics_process(delta: float) -> void:
	if hp <= 0:
		return

	_attack_cd_timer = maxf(0.0, _attack_cd_timer - delta)
	_jump_cd_timer = maxf(0.0, _jump_cd_timer - delta)

	if not is_on_floor():
		velocity.y += gravity * delta

	if not is_instance_valid(target) or ("hp" in target and target.hp <= 0):
		velocity.x = 0.0
		attack_hitbox.monitoring = false
		if anim_sprite.animation != "idle":
			anim_sprite.play("idle")
		move_and_slide()
		return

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

	if anim_sprite.animation == "run":
		anim_sprite.speed_scale = clampf(absf(velocity.x) / maxf(_personal_speed, 1.0), 0.55, 1.35)
	else:
		anim_sprite.speed_scale = 1.0

	var target_rot := 0.0
	if state == State.WINDUP:
		target_rot = -float(facing_dir) * 0.12
	elif state == State.ATTACK:
		target_rot = float(facing_dir) * 0.10
	elif (state == State.PATROL or state == State.CHASE) and absf(velocity.x) > 18.0:
		target_rot = float(facing_dir) * clampf(absf(velocity.x) / maxf(_personal_speed, 1.0), 0.0, 1.0) * 0.075
	visual.rotation = lerpf(visual.rotation, target_rot, minf(1.0, delta * 14.0))


func _process_patrol(delta: float) -> void:
	# Yakınlık sensörü: Oyuncu aggro_radius içine girerse alarm verip takibe geç!
	if global_position.distance_to(target.global_position) <= aggro_radius:
		_trigger_alert()
		return

	if patrol_distance <= 4.0:
		velocity.x = 0.0
		if anim_sprite.animation != "idle":
			anim_sprite.play("idle")
		return

	if _patrol_wait_timer > 0.0:
		_patrol_wait_timer -= delta
		velocity.x = 0.0
		if anim_sprite.animation != "idle":
			anim_sprite.play("idle")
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
	if anim_sprite.animation != "run":
		anim_sprite.play("run")


func _trigger_alert() -> void:
	if state != State.PATROL:
		return
	state = State.CHASE
	_attack_cd_timer = randf_range(0.25, 0.55)
	visual.scale = Vector2(0.88, 1.16)

	# Ünlem (!) uyarı pop-up'ı
	alert_label.visible = true
	alert_label.modulate = Color.WHITE
	alert_label.position.y = _alert_base_y
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(alert_label, "position:y", _alert_base_y - 20.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(alert_label, "modulate:a", 0.0, 0.45).set_delay(0.25)
	tw.chain().tween_callback(alert_label.hide)


func _process_chase(delta: float) -> void:
	var raw_dx := target.global_position.x - global_position.x
	var dy := target.global_position.y - global_position.y
	var abs_raw_dx := absf(raw_dx)

	var desired_x := target.global_position.x + _preferred_side * (attack_range * 0.65)
	var move_dx := desired_x - global_position.x

	if abs_raw_dx > 8.0:
		facing_dir = 1 if raw_dx > 0.0 else -1
		_apply_facing()

	# Akıllı Platform Jump AI
	var player_perched_above := target.is_on_floor() and dy < -80.0 and abs_raw_dx < 290.0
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
		elif target.is_on_floor() and dy > 80.0 and global_position.y < 520.0:
			position.y += 2.0
			_jump_cd_timer = randf_range(0.5, 1.0)

	if abs_raw_dx <= attack_range and absf(dy) < 56.0 and _attack_cd_timer <= 0.0 and is_on_floor():
		_enter_windup()
		return

	var chase_vx := 0.0
	if absf(move_dx) > 18.0:
		chase_vx = signf(move_dx) * _personal_speed

	var sep_vx := _compute_separation_x()
	velocity.x = clampf(chase_vx + sep_vx, -_personal_speed * 1.25, _personal_speed * 1.25)

	if absf(velocity.x) > 18.0:
		if anim_sprite.animation != "run":
			anim_sprite.play("run")
	else:
		if anim_sprite.animation != "idle":
			anim_sprite.play("idle")


func _compute_separation_x() -> float:
	var push_x := 0.0
	for other in get_tree().get_nodes_in_group("boarding_enemies"):
		if other == self or not is_instance_valid(other):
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


func _enter_windup() -> void:
	state = State.WINDUP
	_state_timer = windup_time
	velocity.x = 0.0
	if anim_sprite.sprite_frames.has_animation("windup"):
		anim_sprite.play("windup")
	else:
		anim_sprite.play("idle")
	anim_sprite.modulate = Color(1.6, 0.75, 0.55, 1.0)
	visual.scale = Vector2(0.9, 1.12)


func _process_windup(delta: float) -> void:
	velocity.x = 0.0
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_attack()


func _enter_attack() -> void:
	state = State.ATTACK
	_state_timer = attack_time
	_attack_cd_timer = _personal_attack_cd * randf_range(0.85, 1.2)
	_has_hit_this_attack = false
	anim_sprite.modulate = Color.WHITE
	anim_sprite.play("attack")
	velocity.x = float(facing_dir) * 140.0
	visual.scale = Vector2(1.16, 0.9)


func _process_attack(delta: float) -> void:
	_state_timer -= delta
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 10.0))
	var active := _state_timer > 0.05 and _state_timer <= (attack_time * 0.85)
	attack_hitbox.monitoring = active
	if _state_timer <= 0.0:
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


func take_damage(amount: int, knockback_dir: float = 0.0) -> void:
	if hp <= 0:
		return

	hp = maxi(0, hp - amount)
	hp_bar.value = hp
	hp_bar.visible = hp > 0 and hp < max_hp
	damaged.emit(amount)

	if _flash_tween:
		_flash_tween.kill()
	anim_sprite.modulate = Color(2.4, 2.4, 2.4, 1.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(anim_sprite, "modulate", Color.WHITE, 0.12)

	if hp <= 0:
		attack_hitbox.set_deferred("monitoring", false)
		defeated.emit(self)
		queue_free()
		return

	attack_hitbox.set_deferred("monitoring", false)
	state = State.HURT
	_state_timer = hurt_stagger_time
	if knockback_dir != 0.0:
		velocity.x = signf(knockback_dir) * 260.0
		velocity.y = -180.0
	visual.scale = Vector2(0.84, 1.18)
