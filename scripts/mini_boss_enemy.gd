class_name MiniBossEnemy
extends CharacterBody2D
## Yendiğimiz ilk 4 boss'un (Sentinel, Charger, Carrier, Prism) küçük düşman versiyonları.
## Apex Overlord (Boss 5) asla bu havuza girmez.
## Her tür kendi boss'unun hafifletilmiş imza yeteneğini kullanır ve Loop başına +2 HP kazanır.

signal defeated(death_position: Vector2, score_value: int)
signal minion_spawned(minion: Node2D)

enum Kind { SENTINEL, CHARGER, CARRIER, PRISM }
enum ChargeState { CHASE, AIM, DASH, STUN }

const TEX_SENTINEL := preload("res://assets/sprites/space/boss1_sentinel.png")
const TEX_CHARGER := preload("res://assets/sprites/space/boss2_crimson_charger.png")
const TEX_CARRIER := preload("res://assets/sprites/space/boss3_hive_carrier.png")
const TEX_PRISM := preload("res://assets/sprites/space/boss4_prism_core.png")

const BASE_STATS: Array[Dictionary] = [
	{
		"hp": 3,
		"score": 3,
		"speed": 105.0,
		"scale": 0.033,
		"thruster": Color(1.0, 0.65, 0.2, 0.85),
	},
	{
		"hp": 4,
		"score": 4,
		"speed": 115.0,
		"scale": 0.035,
		"thruster": Color(1.0, 0.28, 0.18, 0.9),
	},
	{
		"hp": 5,
		"score": 5,
		"speed": 88.0,
		"scale": 0.035,
		"thruster": Color(0.82, 0.32, 1.0, 0.85),
	},
	{
		"hp": 6,
		"score": 6,
		"speed": 78.0,
		"scale": 0.026,
		"thruster": Color(0.45, 0.95, 1.0, 0.85),
	},
]

@export var enemy_bullet_scene: PackedScene
@export var drone_scene: PackedScene

var kind: Kind = Kind.SENTINEL
var max_hp: int = 3
var hp: int = 3
var score_value: int = 3
var speed: float = 105.0
var target: Node2D = null

var _action_timer: float = 0.0
var _prism_offset: float = 0.0
var _charge_state: ChargeState = ChargeState.CHASE
var _charge_timer: float = 1.6
var _charge_dir: Vector2 = Vector2.RIGHT
var _flash_tween: Tween = null

@onready var sprite: Sprite2D = $Visual/Sprite2D
@onready var thruster: CPUParticles2D = $Visual/ThrusterParticles
@onready var aim_line: Line2D = $AimLine


func setup(mini_kind: int, player_target: Node2D, loop_count: int = 0) -> void:
	var safe_kind := clampi(mini_kind, 0, BASE_STATS.size() - 1)
	kind = safe_kind as Kind
	target = player_target
	var stats: Dictionary = BASE_STATS[safe_kind]
	max_hp = int(stats["hp"]) + maxi(loop_count, 0) * 2
	hp = max_hp
	score_value = int(stats["score"])
	speed = float(stats["speed"])


func _ready() -> void:
	aim_line.visible = false
	_apply_kind_visuals()
	_action_timer = randf_range(0.4, 1.2)
	_charge_timer = randf_range(1.3, 2.1)


func _apply_kind_visuals() -> void:
	var stats: Dictionary = BASE_STATS[int(kind)]
	var s := float(stats["scale"])
	sprite.scale = Vector2(s, s)
	thruster.color = stats["thruster"]
	match kind:
		Kind.SENTINEL:
			sprite.texture = TEX_SENTINEL
		Kind.CHARGER:
			sprite.texture = TEX_CHARGER
		Kind.CARRIER:
			sprite.texture = TEX_CARRIER
		Kind.PRISM:
			sprite.texture = TEX_PRISM
			thruster.emitting = false


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return

	match kind:
		Kind.SENTINEL:
			_ai_mini_sentinel(delta)
		Kind.CHARGER:
			_ai_mini_charger(delta)
		Kind.CARRIER:
			_ai_mini_carrier()
		Kind.PRISM:
			_ai_mini_prism(delta)


func _is_on_screen() -> bool:
	var rect := Rect2(Vector2(12, 12), get_viewport_rect().size - Vector2(24, 24))
	return rect.has_point(global_position)


func _ai_mini_sentinel(delta: float) -> void:
	var dir := (target.global_position - global_position).normalized()
	velocity = dir * speed
	move_and_slide()
	look_at(target.global_position)

	if not _is_on_screen():
		return
	_action_timer += delta
	if _action_timer >= 2.6:
		_action_timer = 0.0
		_spawn_enemy_bullet(dir, 260.0)


func _ai_mini_charger(delta: float) -> void:
	_charge_timer -= delta
	var to_target := target.global_position - global_position
	var dir := to_target.normalized() if to_target.length_squared() > 0.001 else Vector2.RIGHT

	match _charge_state:
		ChargeState.CHASE:
			velocity = dir * speed
			move_and_slide()
			look_at(target.global_position)
			if _charge_timer <= 0.0 and _is_on_screen() and to_target.length() <= 440.0:
				_charge_state = ChargeState.AIM
				_charge_timer = 0.48
				_charge_dir = dir
				aim_line.visible = true
		ChargeState.AIM:
			velocity = Vector2.ZERO
			_charge_dir = dir
			look_at(target.global_position)
			if _charge_timer <= 0.0:
				_charge_state = ChargeState.DASH
				_charge_timer = 0.32
				aim_line.visible = false
		ChargeState.DASH:
			velocity = _charge_dir * 470.0
			move_and_slide()
			if _charge_timer <= 0.0:
				_charge_state = ChargeState.STUN
				_charge_timer = 0.85
		ChargeState.STUN:
			velocity = Vector2.ZERO
			if _charge_timer <= 0.0:
				_charge_state = ChargeState.CHASE
				_charge_timer = 1.8


func _ai_mini_carrier() -> void:
	var dir := (target.global_position - global_position).normalized()
	velocity = dir * speed
	move_and_slide()
	look_at(target.global_position)


func _ai_mini_prism(delta: float) -> void:
	var dir := (target.global_position - global_position).normalized()
	velocity = dir * speed
	move_and_slide()
	rotation += 1.4 * delta

	if not _is_on_screen():
		return
	_action_timer += delta
	if _action_timer >= 2.1:
		_action_timer = 0.0
		for i in range(4):
			var angle := _prism_offset + float(i) * (PI * 0.5)
			_spawn_enemy_bullet(Vector2.RIGHT.rotated(angle), 220.0)
		_prism_offset += PI * 0.25


func _spawn_enemy_bullet(dir: Vector2, spd: float) -> void:
	if enemy_bullet_scene == null:
		return
	var b := enemy_bullet_scene.instantiate()
	b.global_position = global_position + dir * 20.0
	b.direction = dir
	b.speed = spd
	b.rotation = dir.angle()
	var root := get_tree().current_scene
	root.add_child(b)
	if root.has_method("play_enemy_shoot_sfx"):
		root.play_enemy_shoot_sfx(0.96, 1.14)


func _spawn_death_drones() -> void:
	if drone_scene == null or not is_instance_valid(target):
		return
	var parent := get_tree().current_scene
	if parent == null:
		return
	for i in range(2):
		var offset := Vector2(-22.0 if i == 0 else 22.0, randf_range(-16.0, 16.0))
		var m := drone_scene.instantiate()
		m.global_position = global_position + offset
		m.target = target
		m.scale = Vector2(0.72, 0.72)
		m.speed = 205.0
		parent.add_child.call_deferred(m)
		minion_spawned.emit(m)


func take_damage(amount: int = 1) -> void:
	if is_queued_for_deletion():
		return

	hp -= amount
	if hp <= 0:
		if kind == Kind.CARRIER:
			_spawn_death_drones()
		queue_free()
		defeated.emit(global_position, score_value)
	else:
		if _flash_tween:
			_flash_tween.kill()
		modulate = Color(2.3, 2.3, 2.3, 1.0)
		_flash_tween = create_tween()
		_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.12)
