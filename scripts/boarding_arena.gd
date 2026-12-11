extends Node2D
class_name BoardingArena
## Boss gemisinin içi: 2D yandan görünümlü (side-scroller) çatışma arenası.
## Tüm boss gemisi seviyeleri bu tek scripti paylaşır; sahnedeki `EnemySpawn*` Marker2D'lerini otomatik okur.

signal boarding_cleared
signal boarding_failed
signal boarding_finished(won: bool)

const DECK_WIDTH := 1152.0
const FLOOR_Y := 584.0
const TOUCH_JUMP_MARGIN := 160.0

@export var deck_title_key: String = "deck_title"
@export var deck_subtitle_key: String = "deck_01_sub"
@export var boss_name: String = ""
@export var player_scene: PackedScene = preload("res://scenes/boarding_player.tscn")
@export var enemy_scene: PackedScene = preload("res://scenes/boarding_enemy.tscn")
@export var elite_enemy_scene: PackedScene = preload("res://scenes/boarding_elite_enemy.tscn")
@export var explosion_scene: PackedScene = preload("res://scenes/explosion.tscn")
## 0 veya küçükse sahnedeki tüm EnemySpawn* noktalarına 1'er düşman yerleştirir.
@export var enemy_count: int = 0
@export var enemy_hp_bonus: int = 0

var player: BoardingPlayer = null
var enemy_spawns: Array[Marker2D] = []
var _hp_current: int = 5
var _hp_max: int = 5
var _enemies_remaining: int = 0
var _finished: bool = false
var _banner_key: String = ""
var _parallax_offset: Vector2 = Vector2.ZERO
var _desktop_camera_position: Vector2
var _desktop_hud_font_sizes: Array[int] = []
var _touch_camera_floor_position: float
var _touch_camera_enabled: bool = false

@onready var camera: Camera2D = $Camera2D
@onready var deck_background: Sprite2D = $Backdrop/DeckBackground
@onready var deck_foreground: Sprite2D = get_node_or_null("Foreground/DeckForeground")
@onready var deck_label: Label = $HUD/DeckLabel
@onready var hp_label: Label = $HUD/HPLabel
@onready var hostiles_label: Label = $HUD/HostilesLabel
@onready var status_banner: Label = $HUD/StatusBanner
@onready var controls_hint: Label = $HUD/ControlsHint
@onready var explosion_sfx: AudioStreamPlayer = $ExplosionSFX
@onready var hit_sfx: AudioStreamPlayer = $HitSFX
@onready var player_spawn: Marker2D = $SpawnPoints/PlayerSpawn


func _ready() -> void:
	if get_tree().current_scene == self:
		_ensure_standalone_environment()
		TouchControls.set_mode(TouchControls.Mode.BOARDING)
	Locale.language_changed.connect(_on_language_changed)
	TouchControls.touch_state_changed.connect(_on_touch_state_changed)
	get_viewport().size_changed.connect(_update_touch_framing)
	_desktop_camera_position = camera.position
	for label: Label in [deck_label, hp_label, hostiles_label]:
		_desktop_hud_font_sizes.append(label.get_theme_font_size("font_size"))
	_update_touch_framing()
	status_banner.visible = false
	_collect_enemy_spawns()
	_spawn_player()
	_spawn_enemies()
	_apply_localization()


func _exit_tree() -> void:
	if Locale.language_changed.is_connected(_on_language_changed):
		Locale.language_changed.disconnect(_on_language_changed)
	if TouchControls.touch_state_changed.is_connected(_on_touch_state_changed):
		TouchControls.touch_state_changed.disconnect(_on_touch_state_changed)


func _process(delta: float) -> void:
	if is_instance_valid(player):
		if _touch_camera_enabled:
			_update_touch_camera(delta)
		var target_offset := Vector2(
			clampf((player.global_position.x - 576.0) / 576.0, -1.0, 1.0),
			clampf((player.global_position.y - 420.0) / 324.0, -1.0, 1.0)
		)
		_parallax_offset = _parallax_offset.lerp(target_offset, minf(1.0, delta * 7.0))
		if is_instance_valid(deck_background) and deck_background.material is ShaderMaterial:
			(deck_background.material as ShaderMaterial).set_shader_parameter("parallax_offset", _parallax_offset)
		if is_instance_valid(deck_foreground) and deck_foreground.material is ShaderMaterial:
			(deck_foreground.material as ShaderMaterial).set_shader_parameter("parallax_offset", _parallax_offset)


func is_finishing() -> bool:
	return _finished


func _ensure_standalone_environment() -> void:
	if has_node("WorldEnvironment"):
		return
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.85
	env.glow_bloom = 0.14
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 0.85
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


func _collect_enemy_spawns() -> void:
	enemy_spawns.clear()
	for child in $SpawnPoints.get_children():
		if child is Marker2D and child != player_spawn:
			enemy_spawns.append(child)


func _spawn_player() -> void:
	if player_scene == null:
		return
	player = player_scene.instantiate() as BoardingPlayer
	player.global_position = player_spawn.global_position
	player.health_changed.connect(_on_player_health_changed)
	player.died.connect(_on_player_died)
	add_child(player)
	_hp_current = player.hp
	_hp_max = player.max_hp


func _get_ship_theme_index() -> int:
	match deck_subtitle_key:
		"deck_01_sub":
			return 0
		"deck_02_sub":
			return 1
		"deck_03_sub":
			return 2
		"deck_04_sub":
			return 3
		_:
			return 4


func _spawn_enemies() -> void:
	if enemy_scene == null or enemy_spawns.is_empty():
		return
	var total := enemy_count if enemy_count > 0 else enemy_spawns.size()
	var theme_idx := _get_ship_theme_index()
	_enemies_remaining = 0
	for i in range(total):
		var spawn_marker := enemy_spawns[i % enemy_spawns.size()]
		var is_elite := spawn_marker.name.begins_with("EliteSpawn") and elite_enemy_scene != null
		var chosen_scene := elite_enemy_scene if is_elite else enemy_scene
		var enemy := chosen_scene.instantiate() as BoardingEnemy
		var spread_x := float((i / enemy_spawns.size()) * 46)
		enemy.global_position = spawn_marker.global_position + Vector2(-spread_x, 0.0)
		enemy.max_hp += enemy_hp_bonus
		enemy.ship_theme_index = theme_idx
		enemy.target = player
		enemy.damaged.connect(_on_enemy_damaged)
		enemy.defeated.connect(_on_enemy_defeated)
		add_child(enemy)
		_enemies_remaining += 1


func _on_player_health_changed(current_hp: int, max_hp_value: int) -> void:
	var took_hit := current_hp < _hp_current
	_hp_current = current_hp
	_hp_max = max_hp_value
	hp_label.text = Locale.t("hp_fraction") % [_hp_current, _hp_max]
	if took_hit:
		camera.shake(10.0)
		hit_sfx.play()


func _on_enemy_damaged(_amount: int) -> void:
	camera.shake(5.0)


func _on_enemy_defeated(enemy: BoardingEnemy) -> void:
	_enemies_remaining = maxi(0, _enemies_remaining - 1)
	hostiles_label.text = Locale.t("hostiles_left") % _enemies_remaining
	camera.shake(9.0)
	explosion_sfx.pitch_scale = randf_range(0.88, 1.12)
	explosion_sfx.play()

	if explosion_scene:
		var fx := explosion_scene.instantiate()
		fx.global_position = enemy.global_position + Vector2(0.0, -40.0)
		add_child.call_deferred(fx)

	if _enemies_remaining <= 0 and not _finished:
		_finished = true
		_banner_key = "deck_cleared"
		status_banner.text = Locale.t(_banner_key)
		status_banner.add_theme_color_override("font_color", Color(0.35, 1.0, 0.72, 1.0))
		status_banner.visible = true
		await get_tree().create_timer(1.25, false).timeout
		if not is_inside_tree():
			return
		boarding_cleared.emit()
		boarding_finished.emit(true)


func _on_player_died() -> void:
	if _finished:
		return
	_finished = true
	_banner_key = "boarding_failed"
	status_banner.text = Locale.t(_banner_key)
	status_banner.add_theme_color_override("font_color", Color(1.0, 0.3, 0.35, 1.0))
	status_banner.visible = true
	await get_tree().create_timer(1.0, false).timeout
	if not is_inside_tree():
		return
	boarding_failed.emit()
	boarding_finished.emit(false)


func _on_language_changed(_lang: String) -> void:
	_apply_localization()


func _on_touch_state_changed(_active: bool) -> void:
	_update_touch_framing()
	_apply_localization()


func _update_touch_framing() -> void:
	var touch := TouchControls.is_touch_active()
	controls_hint.visible = not touch
	var viewport_size := get_viewport_rect().size
	_touch_camera_enabled = touch and viewport_size.x >= viewport_size.y
	if _touch_camera_enabled:
		var scale_factor := minf(1.0, viewport_size.x / DECK_WIDTH)
		var floor_screen_y := viewport_size.y - TouchControls.BOARDING_CONTROL_HEIGHT - 20.0
		camera.zoom = Vector2.ONE * scale_factor
		_touch_camera_floor_position = FLOOR_Y - (floor_screen_y - viewport_size.y * 0.5) / scale_factor
		camera.position.y = _touch_camera_floor_position
		if is_instance_valid(player):
			_update_touch_camera(0.0)
	else:
		camera.zoom = Vector2.ONE
		camera.position = _desktop_camera_position
	var hud_labels: Array[Label] = [deck_label, hp_label, hostiles_label]
	for i in hud_labels.size():
		hud_labels[i].add_theme_font_size_override("font_size", 26 if touch else _desktop_hud_font_sizes[i])
	camera.force_update_scroll()


func _update_touch_camera(delta: float) -> void:
	var half_height := get_viewport_rect().size.y * 0.5
	var hero_limit := player.global_position.y + (half_height - TOUCH_JUMP_MARGIN) / camera.zoom.y
	var return_y := move_toward(camera.global_position.y, _touch_camera_floor_position, delta * 480.0)
	camera.global_position.y = minf(hero_limit, return_y)


func _apply_localization() -> void:
	var sub := Locale.t(deck_subtitle_key) if deck_subtitle_key != "" else Locale.t("deck_suffix")
	if boss_name != "":
		deck_label.text = "%s // %s" % [boss_name, sub]
	else:
		deck_label.text = "%s // %s" % [Locale.t(deck_title_key), sub]
	hp_label.text = Locale.t("hp_fraction") % [_hp_current, _hp_max]
	hostiles_label.text = Locale.t("hostiles_left") % _enemies_remaining
	controls_hint.text = Locale.t("boarding_controls")
	if status_banner.visible and _banner_key != "":
		status_banner.text = Locale.t(_banner_key)
