class_name MiniBossEnemy
extends CharacterBody2D
## Miniature wave variants of the first four bosses (Sentinel, Charger, Carrier, Prism).
## Unlocked progressively after each boss defeat, scaling +2 HP per completed loop; Apex Overlord never joins this pool.

## Emitted immediately after queueing deletion when HP drops to zero or below.
signal defeated(death_position: Vector2, score_value: int)
## Emitted when a Mini-Carrier releases death drones so the main controller can wire their [signal Enemy.defeated] signal.
signal minion_spawned(minion: Node2D)

## Boss archetype emulated by this mini-boss instance.
enum Kind { SENTINEL, CHARGER, CARRIER, PRISM }
## State machine phases for the Mini-Charger dash attack.
enum ChargeState { CHASE, AIM, DASH, STUN }

## Lazy-loaded diffuse sprite paths indexed by [enum Kind] to avoid pinning boss textures at boot.
const TEX_PATHS: Array[String] = [
	"res://assets/sprites/space/boss1_sentinel.png",
	"res://assets/sprites/space/boss2_crimson_charger.png",
	"res://assets/sprites/space/boss3_hive_carrier.png",
	"res://assets/sprites/space/boss4_prism_core.png",
]

## Per-archetype baseline HP, score reward, move speed, sprite scale, and thruster tint.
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

const CHARGER_DASH_RANGE_SQ: float = 440.0 * 440.0

## Projectile scene fired by Mini-Sentinel and Mini-Prism variants.
@export var enemy_bullet_scene: PackedScene
## Drone enemy scene released on death by the Mini-Carrier variant.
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


## Configures archetype [param mini_kind], pursuit [param player_target], and loop HP scaling before adding to the tree.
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
	var kind_idx := int(kind)
	var stats: Dictionary = BASE_STATS[kind_idx]
	var s := float(stats["scale"])
	sprite.scale = Vector2(s, s)
	thruster.color = stats["thruster"]
	sprite.texture = load(TEX_PATHS[kind_idx]) as Texture2D
	if kind == Kind.PRISM:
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


## Chases the player and fires single aimed bolts while inside the viewport.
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


## Executes the Chase -> Aim telegraph -> Dash -> Stun loop within range of the player.
func _ai_mini_charger(delta: float) -> void:
	_charge_timer -= delta
	var to_target := target.global_position - global_position
	var dist_sq := to_target.length_squared()
	var dir := to_target.normalized() if dist_sq > 0.001 else Vector2.RIGHT

	match _charge_state:
		ChargeState.CHASE:
			velocity = dir * speed
			move_and_slide()
			look_at(target.global_position)
			if _charge_timer <= 0.0 and _is_on_screen() and dist_sq <= CHARGER_DASH_RANGE_SQ:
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


## Pursues the player steadily until destroyed, at which point it splits into two fast drones.
func _ai_mini_carrier() -> void:
	var dir := (target.global_position - global_position).normalized()
	velocity = dir * speed
	move_and_slide()
	look_at(target.global_position)


## Rotates while chasing and emits alternating 4-way cross volleys once on screen.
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
	var root := get_tree().current_scene
	if root == null:
		return
	var b := enemy_bullet_scene.instantiate() as EnemyBullet
	if b == null:
		return
	b.global_position = global_position + dir * 20.0
	b.direction = dir
	b.speed = spd
	b.rotation = dir.angle()
	root.add_child(b)
	b.reset_physics_interpolation()
	if root.has_method(&"play_enemy_shoot_sfx"):
		root.play_enemy_shoot_sfx(0.96, 1.14)


func _spawn_death_drones() -> void:
	if drone_scene == null or not is_instance_valid(target):
		return
	var parent := get_tree().current_scene
	if parent == null:
		return
	var active_count := get_tree().get_node_count_in_group(&"enemies")
	for i in range(2):
		if active_count >= Enemy.MAX_ACTIVE_ENEMIES:
			break
		var offset := Vector2(-22.0 if i == 0 else 22.0, randf_range(-16.0, 16.0))
		var m := drone_scene.instantiate() as Enemy
		if m == null:
			continue
		m.global_position = global_position + offset
		m.target = target
		m.scale = Vector2(0.72, 0.72)
		m.speed = 205.0
		active_count += 1
		MiniBossEnemy._add_minion_deferred.call_deferred(parent, m)
		minion_spawned.emit(m)


static func _add_minion_deferred(parent: Node, minion: Enemy) -> void:
	if not is_instance_valid(minion):
		return
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		minion.free()
		return
	parent.add_child(minion)
	minion.reset_physics_interpolation()


## Applies [param amount] damage, spawning death drones for Mini-Carriers on defeat and emitting [signal defeated].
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
		if is_instance_valid(_flash_tween):
			_flash_tween.kill()
		modulate = Color(2.3, 2.3, 2.3, 1.0)
		_flash_tween = create_tween()
		_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.12)
