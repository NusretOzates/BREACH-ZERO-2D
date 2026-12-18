class_name BoardingArena
extends Node2D
## Interior boarding arena for each hostile capital ship (two-bay 2304px corridor).
## Builds per-ship platforms, mirrors 2.5D backdrops and lights with smooth culling,
## manages camera framing across desktop and touch layouts, and tracks combat victory/defeat.

## Emitted after the deck-cleared banner delay when all enemies have been defeated.
signal boarding_cleared
## Emitted after the failure banner delay when the player dies.
signal boarding_failed
## Emitted when the boarding encounter concludes ([param won] is true on clear, false on defeat).
signal boarding_finished(won: bool)

const LEGACY_DECK_WIDTH := 1152.0
const DECK_WIDTH := 2304.0
const FLOOR_Y := 584.0
const TOUCH_JUMP_MARGIN := 160.0

## Per-ship visual color palettes for procedurally built one-way deck platforms.
const THEME_PLATFORM_STYLES: Array[Dictionary] = [
	# 0: The Sentinel (Armored Hangar — Cyan Steel)
	{"body": Color(0.14, 0.17, 0.22, 1.0), "trim": Color(0.09, 0.11, 0.16, 1.0), "glow": Color(0.28, 0.88, 1.0, 0.92)},
	# 1: Crimson Charger (Thruster Engine Bay — Molten Orange)
	{"body": Color(0.24, 0.13, 0.10, 1.0), "trim": Color(0.15, 0.07, 0.06, 1.0), "glow": Color(1.0, 0.56, 0.16, 0.95)},
	# 2: Hive Carrier (Bio-Mechanical Drone Bay — Violet Bio)
	{"body": Color(0.18, 0.11, 0.24, 1.0), "trim": Color(0.11, 0.06, 0.15, 1.0), "glow": Color(0.80, 0.34, 1.0, 0.95)},
	# 3: Prism Core (Crystalline Reactor — Pearl & Gold)
	{"body": Color(0.18, 0.20, 0.28, 1.0), "trim": Color(0.12, 0.13, 0.19, 1.0), "glow": Color(1.0, 0.86, 0.34, 0.95)},
	# 4: Apex Overlord (Obsidian Throne Bridge — Crimson Obsidian)
	{"body": Color(0.17, 0.10, 0.12, 1.0), "trim": Color(0.10, 0.05, 0.07, 1.0), "glow": Color(1.0, 0.24, 0.30, 0.95)},
]

## Hand-authored non-overlapping platform geometry and enemy spawn rosters for all 5 ships (Bay 1 + Bay 2).
const DECK_LAYOUTS: Array[Dictionary] = [
	# 0: THE SENTINEL — 5 Troopers
	{
		"platforms": [
			{"pos": Vector2(330.0, 452.0), "w": 200.0},
			{"pos": Vector2(585.0, 326.0), "w": 220.0},
			{"pos": Vector2(860.0, 446.0), "w": 210.0},
			{"pos": Vector2(1460.0, 454.0), "w": 210.0},
			{"pos": Vector2(1830.0, 326.0), "w": 270.0},
			{"pos": Vector2(2040.0, 458.0), "w": 180.0},
		],
		"spawns": [
			{"pos": Vector2(585.0, 317.0), "kind": "trooper"},
			{"pos": Vector2(860.0, 437.0), "kind": "trooper"},
			{"pos": Vector2(1390.0, FLOOR_Y), "kind": "trooper"},
			{"pos": Vector2(1830.0, 317.0), "kind": "trooper"},
			{"pos": Vector2(2050.0, FLOOR_Y), "kind": "trooper"},
		],
	},
	# 1: CRIMSON CHARGER — 5 Troopers + 1 Elite = 6
	{
		"platforms": [
			{"pos": Vector2(280.0, 456.0), "w": 200.0},
			{"pos": Vector2(576.0, 336.0), "w": 260.0},
			{"pos": Vector2(880.0, 456.0), "w": 200.0},
			{"pos": Vector2(1430.0, 344.0), "w": 220.0},
			{"pos": Vector2(1730.0, 456.0), "w": 230.0},
			{"pos": Vector2(2015.0, 344.0), "w": 220.0},
		],
		"spawns": [
			{"pos": Vector2(576.0, 327.0), "kind": "trooper"},
			{"pos": Vector2(880.0, 447.0), "kind": "trooper"},
			{"pos": Vector2(1430.0, 335.0), "kind": "trooper"},
			{"pos": Vector2(1730.0, 447.0), "kind": "trooper"},
			{"pos": Vector2(2015.0, 335.0), "kind": "trooper"},
			{"pos": Vector2(1900.0, FLOOR_Y), "kind": "elite"},
		],
	},
	# 2: HIVE CARRIER — 4 Troopers + 2 Elites + 2 Jetpacks = 8
	{
		"platforms": [
			{"pos": Vector2(310.0, 456.0), "w": 210.0},
			{"pos": Vector2(640.0, 336.0), "w": 250.0},
			{"pos": Vector2(960.0, 456.0), "w": 190.0},
			{"pos": Vector2(1420.0, 342.0), "w": 220.0},
			{"pos": Vector2(1690.0, 456.0), "w": 220.0},
			{"pos": Vector2(1960.0, 332.0), "w": 230.0},
		],
		"spawns": [
			{"pos": Vector2(520.0, FLOOR_Y), "kind": "trooper"},
			{"pos": Vector2(640.0, 327.0), "kind": "elite"},
			{"pos": Vector2(960.0, 447.0), "kind": "trooper"},
			{"pos": Vector2(1060.0, 435.0), "kind": "jetpack"},
			{"pos": Vector2(1380.0, FLOOR_Y), "kind": "trooper"},
			{"pos": Vector2(1690.0, 447.0), "kind": "trooper"},
			{"pos": Vector2(1750.0, 425.0), "kind": "jetpack"},
			{"pos": Vector2(2020.0, FLOOR_Y), "kind": "elite"},
		],
	},
	# 3: PRISM CORE — 4 Troopers + 2 Elites + 2 Jetpacks = 8
	{
		"platforms": [
			{"pos": Vector2(315.0, 458.0), "w": 200.0},
			{"pos": Vector2(635.0, 344.0), "w": 220.0},
			{"pos": Vector2(965.0, 452.0), "w": 200.0},
			{"pos": Vector2(1450.0, 338.0), "w": 220.0},
			{"pos": Vector2(1728.0, 456.0), "w": 250.0},
			{"pos": Vector2(2005.0, 338.0), "w": 220.0},
		],
		"spawns": [
			{"pos": Vector2(635.0, 335.0), "kind": "trooper"},
			{"pos": Vector2(965.0, FLOOR_Y), "kind": "trooper"},
			{"pos": Vector2(860.0, 430.0), "kind": "jetpack"},
			{"pos": Vector2(1450.0, 329.0), "kind": "trooper"},
			{"pos": Vector2(1728.0, 447.0), "kind": "elite"},
			{"pos": Vector2(1840.0, 425.0), "kind": "jetpack"},
			{"pos": Vector2(2005.0, 329.0), "kind": "trooper"},
			{"pos": Vector2(2020.0, FLOOR_Y), "kind": "elite"},
		],
	},
	# 4: APEX OVERLORD — 4 Troopers + 3 Elites + 2 Jetpacks = 9
	{
		"platforms": [
			{"pos": Vector2(350.0, 452.0), "w": 220.0},
			{"pos": Vector2(820.0, 342.0), "w": 240.0},
			{"pos": Vector2(650.0, 468.0), "w": 180.0},
			{"pos": Vector2(1465.0, 446.0), "w": 250.0},
			{"pos": Vector2(1910.0, 324.0), "w": 300.0},
		],
		"spawns": [
			{"pos": Vector2(540.0, FLOOR_Y), "kind": "trooper"},
			{"pos": Vector2(820.0, 333.0), "kind": "trooper"},
			{"pos": Vector2(980.0, FLOOR_Y), "kind": "elite"},
			{"pos": Vector2(1110.0, 432.0), "kind": "jetpack"},
			{"pos": Vector2(1465.0, 437.0), "kind": "trooper"},
			{"pos": Vector2(1660.0, FLOOR_Y), "kind": "elite"},
			{"pos": Vector2(1790.0, 424.0), "kind": "jetpack"},
			{"pos": Vector2(1910.0, 315.0), "kind": "elite"},
			{"pos": Vector2(2070.0, FLOOR_Y), "kind": "trooper"},
		],
	},
]

## Fallback localization key for the HUD deck title when [member boss_name] is empty.
@export var deck_title_key: String = "deck_title"
## Localization key identifying the deck subtitle and ship theme index (`deck_01_sub`..`deck_05_sub`).
@export var deck_subtitle_key: String = "deck_01_sub"
## Display name of the boarded boss shown in the HUD header.
@export var boss_name: String = ""
## PackedScene instantiated for the playable boarding character.
@export var player_scene: PackedScene = preload("res://scenes/boarding_player.tscn")
## PackedScene instantiated for standard troopers and jetpack troopers.
@export var enemy_scene: PackedScene = preload("res://scenes/boarding_enemy.tscn")
## PackedScene instantiated for heavy elite enemies.
@export var elite_enemy_scene: PackedScene = preload("res://scenes/boarding_elite_enemy.tscn")
## PackedScene instantiated on enemy defeat for explosion VFX.
@export var explosion_scene: PackedScene = preload("res://scenes/explosion.tscn")
## Optional override for total spawned enemies (`0` uses the deck layout's default roster size).
@export var enemy_count: int = 0
## Bonus HP added to spawned enemies based on campaign/loop progression.
@export var enemy_hp_bonus: int = 0

var player: BoardingPlayer = null
var _hp_current: int = 5
var _hp_max: int = 5
var _enemies_remaining: int = 0
var _finished: bool = false
var _banner_key: String = ""
var _parallax_offset: Vector2 = Vector2.ZERO
var _desktop_camera_position: Vector2 = Vector2(576.0, 324.0)
var _desktop_hud_font_sizes: Array[int] = []
var _touch_camera_floor_position: float = 0.0
var _touch_camera_enabled: bool = false
var _deck_bg_mirror: Sprite2D = null
var _deck_fg_mirror: Sprite2D = null
var _bg_mat: ShaderMaterial = null
var _bg_mirror_mat: ShaderMaterial = null
var _fg_mat: ShaderMaterial = null
var _fg_mirror_mat: ShaderMaterial = null
var _deck_lights: Array[PointLight2D] = []
var _deck_light_base_energy: Array[float] = []
var _deck_light_radius: Array[float] = []
var _active_enemies: Array[BoardingEnemy] = []
var _last_shader_parallax: Vector2 = Vector2(999.0, 999.0)
var _base_hud_offsets: Dictionary[String, float] = {}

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
	_setup_wide_deck()
	_desktop_camera_position = Vector2(576.0, 324.0)
	camera.position = _desktop_camera_position
	for label: Label in [deck_label, hp_label, hostiles_label]:
		_desktop_hud_font_sizes.append(label.get_theme_font_size("font_size"))
	_base_hud_offsets = {
		"hp_left": hp_label.offset_left,
		"hp_top": hp_label.offset_top,
		"deck_top": deck_label.offset_top,
		"hostiles_right": hostiles_label.offset_right,
		"hostiles_top": hostiles_label.offset_top,
	}
	controls_hint.resize_font_to_fit = true
	controls_hint.minimum_font_size = 10
	controls_hint.maximum_font_size = 14
	status_banner.visible = false
	_spawn_player()
	_spawn_enemies()
	_update_touch_framing()
	_apply_localization()


func _exit_tree() -> void:
	if Locale.language_changed.is_connected(_on_language_changed):
		Locale.language_changed.disconnect(_on_language_changed)
	if TouchControls.touch_state_changed.is_connected(_on_touch_state_changed):
		TouchControls.touch_state_changed.disconnect(_on_touch_state_changed)
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_update_touch_framing):
		vp.size_changed.disconnect(_update_touch_framing)


## Expands the single-bay scene into a mirrored 2304px two-bay deck with duplicated
## shader materials, smooth-culled Bay 2 lights, expanded bounds, and themed platforms.
func _setup_wide_deck() -> void:
	var theme_idx := _get_ship_theme_index()

	# 1. Bay 1 + mirrored Bay 2 (2304px) scaled to 1152x648 regardless of source texture dimensions.
	var bay_scale := Vector2(0.3, 0.3)
	if is_instance_valid(deck_background) and deck_background.texture != null:
		var tex_size := deck_background.texture.get_size()
		bay_scale = Vector2(LEGACY_DECK_WIDTH / maxf(tex_size.x, 1.0), 648.0 / maxf(tex_size.y, 1.0))
		deck_background.scale = bay_scale
		deck_background.position = Vector2(LEGACY_DECK_WIDTH * 0.5, 324.0)
		if deck_background.material is ShaderMaterial:
			_bg_mat = (deck_background.material as ShaderMaterial).duplicate() as ShaderMaterial
			deck_background.material = _bg_mat
		var mirror := deck_background.duplicate() as Sprite2D
		mirror.name = "DeckBackgroundBay2"
		mirror.flip_h = true
		mirror.position = Vector2(LEGACY_DECK_WIDTH * 1.5, 324.0)
		if mirror.material is ShaderMaterial:
			_bg_mirror_mat = (mirror.material as ShaderMaterial).duplicate() as ShaderMaterial
			mirror.material = _bg_mirror_mat
		deck_background.get_parent().add_child(mirror)
		_deck_bg_mirror = mirror

	# 2. Ship 1 (The Sentinel) uses a 2.5D foreground pillar depth mask; Ships 2-5 disable it.
	if is_instance_valid(deck_foreground):
		if theme_idx == 0:
			deck_foreground.visible = true
			deck_foreground.scale = bay_scale
			deck_foreground.position = Vector2(LEGACY_DECK_WIDTH * 0.5, 324.0)
			if deck_foreground.material is ShaderMaterial:
				_fg_mat = (deck_foreground.material as ShaderMaterial).duplicate() as ShaderMaterial
				_fg_mat.set_shader_parameter(&"fg_depth_min", 0.65)
				_fg_mat.set_shader_parameter(&"fg_side_margin", 0.115)
				_fg_mat.set_shader_parameter(&"fg_floor_y_min", 0.945)
				deck_foreground.material = _fg_mat
			var fg_mirror := deck_foreground.duplicate() as Sprite2D
			fg_mirror.name = "DeckForegroundBay2"
			fg_mirror.flip_h = true
			fg_mirror.position = Vector2(LEGACY_DECK_WIDTH * 1.5, 324.0)
			if fg_mirror.material is ShaderMaterial:
				_fg_mirror_mat = (fg_mirror.material as ShaderMaterial).duplicate() as ShaderMaterial
				fg_mirror.material = _fg_mirror_mat
			deck_foreground.get_parent().add_child(fg_mirror)
			_deck_fg_mirror = fg_mirror
		else:
			deck_foreground.visible = false

	var outer_hull := get_node_or_null("Backdrop/OuterHull") as ColorRect
	if outer_hull:
		outer_hull.offset_left = -500.0
		outer_hull.offset_top = -300.0
		outer_hull.offset_right = DECK_WIDTH + 500.0
		outer_hull.offset_bottom = 900.0

	# 3. Mirror Bay 1 PointLight2Ds into Bay 2 and cache base energy + world radius for pop-free culling.
	var orig_lights: Array[PointLight2D] = []
	for child: Node in get_children():
		if child is PointLight2D:
			var light := child as PointLight2D
			orig_lights.append(light)
			_register_deck_light(light)
	for light: PointLight2D in orig_lights:
		var m_light := light.duplicate() as PointLight2D
		m_light.name = light.name + "Bay2"
		m_light.position = Vector2(DECK_WIDTH - light.position.x, light.position.y)
		add_child(m_light)
		_register_deck_light(m_light)

	# 4. Expand arena boundary colliders to 2304px and construct ship-specific one-way platforms.
	var env := get_node_or_null("Environment")
	if env:
		var legacy_platforms: Array[Node] = []
		for child: Node in env.get_children():
			if not (child is StaticBody2D):
				continue
			var body := child as StaticBody2D
			var col := body.get_node_or_null("CollisionShape2D") as CollisionShape2D
			match body.name:
				"Floor":
					body.position = Vector2(DECK_WIDTH * 0.5, 616.0)
					if col and col.shape is RectangleShape2D:
						var s := (col.shape as RectangleShape2D).duplicate() as RectangleShape2D
						s.size = Vector2(DECK_WIDTH + 80.0, 64.0)
						col.shape = s
				"Ceiling":
					body.position = Vector2(DECK_WIDTH * 0.5, -24.0)
					if col and col.shape is RectangleShape2D:
						var s := (col.shape as RectangleShape2D).duplicate() as RectangleShape2D
						s.size = Vector2(DECK_WIDTH + 80.0, 64.0)
						col.shape = s
				"LeftWall":
					body.position = Vector2(68.0, 324.0)
					if col and col.shape is RectangleShape2D:
						var s := (col.shape as RectangleShape2D).duplicate() as RectangleShape2D
						s.size = Vector2(64.0, 760.0)
						col.shape = s
				"RightWall":
					body.position = Vector2(DECK_WIDTH - 68.0, 324.0)
					if col and col.shape is RectangleShape2D:
						var s := (col.shape as RectangleShape2D).duplicate() as RectangleShape2D
						s.size = Vector2(64.0, 760.0)
						col.shape = s
				_:
					legacy_platforms.append(body)

		for old_p: Node in legacy_platforms:
			env.remove_child(old_p)
			old_p.queue_free()

		var style: Dictionary = THEME_PLATFORM_STYLES[theme_idx]
		var layout: Dictionary = DECK_LAYOUTS[theme_idx]
		var platforms: Array = layout["platforms"]
		for idx: int in range(platforms.size()):
			var cfg: Dictionary = platforms[idx]
			_create_themed_platform(env, "DeckPlat_%d" % idx, cfg["pos"] as Vector2, float(cfg["w"]), style)

	player_spawn.position = Vector2(170.0, FLOOR_Y)


func _register_deck_light(light: PointLight2D) -> void:
	_deck_lights.append(light)
	_deck_light_base_energy.append(light.energy)
	var half_tex := light.texture.get_size().x * 0.5 if light.texture != null else 128.0
	_deck_light_radius.append(half_tex * light.texture_scale)


## Builds a single one-way [StaticBody2D] platform styled with [param style] colors.
func _create_themed_platform(env: Node, plat_name: String, pos: Vector2, w: float, style: Dictionary) -> void:
	var plat := StaticBody2D.new()
	plat.name = plat_name
	plat.position = pos
	var half_w := w * 0.5

	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(w, 18.0)
	col.shape = rect
	col.one_way_collision = true
	plat.add_child(col)

	var shadow := ColorRect.new()
	shadow.offset_left = -half_w + 2.0
	shadow.offset_top = 8.0
	shadow.offset_right = half_w - 2.0
	shadow.offset_bottom = 14.0
	shadow.color = Color(0.01, 0.012, 0.025, 0.68)
	plat.add_child(shadow)

	var body_rect := ColorRect.new()
	body_rect.offset_left = -half_w
	body_rect.offset_top = -9.0
	body_rect.offset_right = half_w
	body_rect.offset_bottom = 9.0
	body_rect.color = style["body"]
	plat.add_child(body_rect)

	var inner_trim := ColorRect.new()
	inner_trim.offset_left = -half_w + 4.0
	inner_trim.offset_top = -3.0
	inner_trim.offset_right = half_w - 4.0
	inner_trim.offset_bottom = 5.0
	inner_trim.color = style["trim"]
	plat.add_child(inner_trim)

	var top_glow := ColorRect.new()
	top_glow.offset_left = -half_w
	top_glow.offset_top = -9.0
	top_glow.offset_right = half_w
	top_glow.offset_bottom = -6.0
	top_glow.color = style["glow"]
	plat.add_child(top_glow)

	env.add_child(plat)


func _process(delta: float) -> void:
	if is_instance_valid(player):
		var view_size := get_viewport_rect().size
		_update_camera(delta, view_size)
		_update_deck_light_culling(view_size.x)

		var half_deck := DECK_WIDTH * 0.5
		var target_offset := Vector2(
			clampf((player.global_position.x - half_deck) / half_deck, -1.0, 1.0),
			clampf((player.global_position.y - 420.0) / 324.0, -1.0, 1.0)
		)
		_parallax_offset = _parallax_offset.lerp(target_offset, 1.0 - exp(-7.0 * delta))
		if _parallax_offset.distance_squared_to(_last_shader_parallax) > 0.000004:
			_last_shader_parallax = _parallax_offset
			var mirror_offset := Vector2(-_parallax_offset.x, _parallax_offset.y)
			if _bg_mat != null:
				_bg_mat.set_shader_parameter(&"parallax_offset", _parallax_offset)
			if _bg_mirror_mat != null:
				_bg_mirror_mat.set_shader_parameter(&"parallax_offset", mirror_offset)
			if _fg_mat != null and is_instance_valid(deck_foreground) and deck_foreground.visible:
				_fg_mat.set_shader_parameter(&"parallax_offset", _parallax_offset)
			if _fg_mirror_mat != null and is_instance_valid(_deck_fg_mirror) and _deck_fg_mirror.visible:
				_fg_mirror_mat.set_shader_parameter(&"parallax_offset", mirror_offset)


## Smoothly fades off-screen deck lights to zero energy before hiding them to avoid pop-in/out.
func _update_deck_light_culling(viewport_width: float) -> void:
	var cam_x := camera.position.x
	var half_view_w := (viewport_width * 0.5) / maxf(camera.zoom.x, 0.1)
	for i: int in range(_deck_lights.size()):
		var light := _deck_lights[i]
		if not is_instance_valid(light):
			continue
		var radius := _deck_light_radius[i]
		var cull_dist := half_view_w + radius
		var dist := absf(light.position.x - cam_x)
		if dist >= cull_dist:
			if light.visible:
				light.energy = 0.0
				light.visible = false
		else:
			var fade_start := half_view_w + radius * 0.45
			var factor := 1.0 if dist <= fade_start else clampf((cull_dist - dist) / maxf(cull_dist - fade_start, 1.0), 0.0, 1.0)
			if not light.visible:
				light.visible = true
			light.energy = _deck_light_base_energy[i] * factor


## Returns true once the encounter has ended (deck cleared or player defeated) and is awaiting transition.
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


## Instantiates [member player_scene] at [member player_spawn] and connects health/death signals.
func _spawn_player() -> void:
	if player_scene == null:
		return
	player = player_scene.instantiate() as BoardingPlayer
	player.global_position = player_spawn.global_position
	player.health_changed.connect(_on_player_health_changed)
	player.died.connect(_on_player_died)
	add_child(player)
	player.reset_physics_interpolation()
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


## Spawns the ship's trooper, elite, and jetpack roster from [constant DECK_LAYOUTS].
func _spawn_enemies() -> void:
	if enemy_scene == null:
		return
	var theme_idx := _get_ship_theme_index()
	var layout: Dictionary = DECK_LAYOUTS[theme_idx]
	var spawns: Array = layout["spawns"]
	var total := enemy_count if enemy_count > 0 else spawns.size()
	_enemies_remaining = 0
	_active_enemies.clear()

	for i: int in range(total):
		var cfg: Dictionary = spawns[i % spawns.size()]
		var kind := str(cfg["kind"])
		var is_elite := (kind == "elite") and elite_enemy_scene != null
		var is_jp := (kind == "jetpack")
		var chosen_scene := elite_enemy_scene if is_elite else enemy_scene
		var enemy := chosen_scene.instantiate() as BoardingEnemy
		var lap := floori(float(i) / float(spawns.size()))
		var spread_x := float(lap * 52)
		enemy.global_position = (cfg["pos"] as Vector2) + Vector2(-spread_x, 0.0)
		enemy.is_elite = is_elite
		enemy.is_jetpack = is_jp
		if is_jp:
			enemy.max_hp = maxi(4, 5 + floori(float(enemy_hp_bonus) * 0.5))
		else:
			enemy.max_hp += enemy_hp_bonus
		enemy.ship_theme_index = theme_idx
		enemy.target = player
		enemy.peer_enemies = _active_enemies
		enemy.damaged.connect(_on_enemy_damaged)
		enemy.defeated.connect(_on_enemy_defeated)
		add_child(enemy)
		enemy.reset_physics_interpolation()
		_active_enemies.append(enemy)
		_enemies_remaining += 1


func _clear_boarding_projectiles() -> void:
	for proj: Node in get_tree().get_nodes_in_group(&"boarding_projectiles"):
		if is_instance_valid(proj):
			proj.queue_free()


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
	_active_enemies.erase(enemy)
	_enemies_remaining = maxi(0, _enemies_remaining - 1)
	hostiles_label.text = Locale.t("hostiles_left") % _enemies_remaining
	camera.shake(9.0)
	explosion_sfx.pitch_scale = randf_range(0.88, 1.12)
	explosion_sfx.play()

	if explosion_scene:
		var fx := explosion_scene.instantiate() as Node2D
		if fx != null:
			fx.global_position = enemy.global_position + Vector2(0.0, -40.0)
			add_child.call_deferred(fx)

	if _enemies_remaining <= 0 and not _finished:
		_finished = true
		_clear_boarding_projectiles()
		if is_instance_valid(player):
			player.set_victory_invincible(true)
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
	_clear_boarding_projectiles()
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


## Adjusts camera zoom, floor offset, HUD font sizing, and safe-area margins for touch vs desktop play.
func _update_touch_framing() -> void:
	var touch := TouchControls.is_touch_active()
	controls_hint.visible = not touch
	var viewport_size := get_viewport_rect().size
	_touch_camera_enabled = touch and viewport_size.x >= viewport_size.y
	if _touch_camera_enabled:
		var scale_factor := minf(1.0, viewport_size.x / LEGACY_DECK_WIDTH)
		var floor_screen_y := viewport_size.y - TouchControls.BOARDING_CONTROL_HEIGHT - 20.0
		camera.zoom = Vector2.ONE * scale_factor
		_touch_camera_floor_position = FLOOR_Y - (floor_screen_y - viewport_size.y * 0.5) / scale_factor
		camera.position.y = _touch_camera_floor_position
		if is_instance_valid(player):
			camera.position.x = _clamped_camera_x(player.global_position.x, viewport_size.x)
			_update_camera(0.0, viewport_size)
	else:
		camera.zoom = Vector2.ONE
		if is_instance_valid(player):
			camera.position = Vector2(_clamped_camera_x(player.global_position.x, viewport_size.x), _desktop_camera_position.y)
		else:
			camera.position = _desktop_camera_position
	var hud_labels: Array[Label] = [deck_label, hp_label, hostiles_label]
	for i: int in hud_labels.size():
		hud_labels[i].add_theme_font_size_override("font_size", 26 if touch else _desktop_hud_font_sizes[i])
	_apply_safe_area_hud()
	camera.reset_physics_interpolation()
	camera.force_update_scroll()


func _apply_safe_area_hud() -> void:
	if _base_hud_offsets.is_empty():
		return
	var insets: Dictionary = {"left": 0.0, "top": 0.0, "right": 0.0}
	var main_node := get_tree().current_scene
	if main_node != null and main_node.has_method("get_safe_area_insets"):
		insets = main_node.get_safe_area_insets()
	var pad_l := float(insets.get("left", 0.0))
	var pad_t := float(insets.get("top", 0.0))
	var pad_r := float(insets.get("right", 0.0))
	hp_label.offset_left = _base_hud_offsets["hp_left"] + pad_l
	hp_label.offset_top = _base_hud_offsets["hp_top"] + pad_t
	deck_label.offset_top = _base_hud_offsets["deck_top"] + pad_t
	hostiles_label.offset_right = _base_hud_offsets["hostiles_right"] - pad_r
	hostiles_label.offset_left = hostiles_label.offset_right - 196.0
	hostiles_label.offset_top = _base_hud_offsets["hostiles_top"] + pad_t


func _clamped_camera_x(target_x: float, viewport_width: float) -> float:
	var half_view_w := (viewport_width * 0.5) / maxf(camera.zoom.x, 0.1)
	var min_x := half_view_w
	var max_x := maxf(min_x, DECK_WIDTH - half_view_w)
	return clampf(target_x, min_x, max_x)


## Smoothly tracks the player horizontally across both bays and tracks high jumps in touch mode.
func _update_camera(delta: float, view_size: Vector2) -> void:
	var target_x := _clamped_camera_x(player.global_position.x, view_size.x)
	if delta > 0.0:
		camera.position.x = lerpf(camera.position.x, target_x, 1.0 - exp(-7.5 * delta))
	else:
		camera.position.x = target_x

	if _touch_camera_enabled:
		var half_height := view_size.y * 0.5
		var hero_limit := player.global_position.y + (half_height - TOUCH_JUMP_MARGIN) / camera.zoom.y
		var return_y := move_toward(camera.position.y, _touch_camera_floor_position, delta * 480.0)
		camera.position.y = minf(hero_limit, return_y)
	else:
		camera.position.y = _desktop_camera_position.y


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
