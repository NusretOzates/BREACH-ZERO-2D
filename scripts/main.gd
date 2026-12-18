extends Node2D
## Root orchestrator for BREACH ZERO's dual-phase space-shooter and side-scrolling boarding loop.
## Coordinates enemy waves, 5 sector bosses, boss intro cutscenes, boarding transitions, upgrades, audio buses, and persistence.

## Standard fast drone enemy scene spawned during space waves.
@export var enemy_scene: PackedScene
## Heavy armored tank enemy scene unlocked after score 10 or Boss 1.
@export var tank_enemy_scene: PackedScene
## Shared boss scene configured per sector index (0..4) with lazy-loaded textures.
@export var boss_scene: PackedScene
## Reusable one-shot explosion particle scene for enemy kills and boss chain-blasts.
@export var explosion_scene: PackedScene
## Space power-up crate scene (Health, Rapid Fire, Rocket Volley).
@export var pickup_scene: PackedScene
## Hard lower floor for the space enemy spawn timer interval in seconds.
@export var min_spawn_wait: float = 0.34
## Debug-only toggle (gated by [method OS.is_debug_build]) that compresses boss score gaps for testing.
@export var debug_fast_bosses: bool = false

const BOSS_DEFEAT_EFFECTS := preload("res://scenes/boss_defeat_effects.tscn")
const MINI_BOSS_SCENE := preload("res://scenes/mini_boss_enemy.tscn")
## Lazy-loaded boarding arena scene paths indexed by sector boss index (0..4).
const BOARDING_LEVEL_PATHS: Array[String] = [
	"res://scenes/boarding_arena.tscn",
	"res://scenes/boarding_charger.tscn",
	"res://scenes/boarding_hive.tscn",
	"res://scenes/boarding_prism.tscn",
	"res://scenes/boarding_overlord.tscn",
]
## Lazy-loaded Ogg Theora boss intro video paths played once per boss per run.
const BOSS_INTRO_PATHS: Array[String] = [
	"res://assets/videos/sentinel_intro.ogv",
	"res://assets/videos/crimson_charger_intro.ogv",
	"res://assets/videos/hive_carrier_intro.ogv",
	"res://assets/videos/prism_core_intro.ogv",
	"res://assets/videos/apex_overlord_intro.ogv",
]
## Lazy-loaded space backdrop textures crossfaded when advancing between sectors.
const SPACE_BG_PATHS: Array[String] = [
	"res://assets/sprites/space/space_bg.png",
	"res://assets/sprites/space/space_bg_charger.png",
	"res://assets/sprites/space/space_bg_hive.png",
	"res://assets/sprites/space/space_bg_prism.png",
	"res://assets/sprites/space/space_bg_overlord.png",
]
const MENU_MUSIC := preload("res://assets/music/space_adventure_bpm140.ogg")
const EARLY_MUSIC := preload("res://assets/music/brute_force_loop.mp3")
const BOSS_MUSIC := preload("res://assets/music/empacotatron_loop.ogg")
const LATE_MUSIC := preload("res://assets/music/fight_looped.ogg")
const BOARDING_MUSIC := preload("res://assets/music/boarding_action.ogg")
const FINAL_BOSS_MUSIC := preload("res://assets/music/final_boss_battle.mp3")
const LOOP_MUSIC := preload("res://assets/music/loop_space_theme.ogg")
const UI_CLICK_SFX := preload("res://assets/sfx/ui_click.wav")
const UI_HOVER_SFX := preload("res://assets/sfx/ui_hover.wav")
const WARMUP_SHADERS: Array[Shader] = [
	preload("res://assets/shaders/boss_surface.gdshader"),
	preload("res://assets/shaders/boarding_enemy_theme.gdshader"),
	preload("res://assets/shaders/boarding_deck_25d.gdshader"),
]
## Post-boss score deltas required to trigger each Loop 1 sector boss (0..4).
const BOSS_SCORE_GAPS: Array[int] = [85, 145, 200, 290, 380]
## Post-boss score delta required for every boss in Loop 2 and beyond.
const LOOP_BOSS_SCORE_GAP: int = 430
## Compressed score gaps used only when [member debug_fast_bosses] and [method OS.is_debug_build] are both true.
const DEBUG_BOSS_SCORE_GAPS: Array[int] = [20, 35, 50, 65, 80]
## Space wave spawn intervals in seconds indexed by current sector (0..4).
const WAVE_SPAWN_INTERVALS: Array[float] = [0.78, 0.62, 0.52, 0.45, 0.40]
## Space wave spawn interval in seconds during Loop 2+.
const LOOP_SPAWN_INTERVAL: float = 0.36
const TANK_SPAWN_CHANCE: float = 0.15
## Probability of spawning an unlocked Mini-Boss enemy based on defeated boss count (0..4).
const MINI_BOSS_CHANCES: Array[float] = [0.0, 0.15, 0.22, 0.28, 0.35]
## Maximum active space enemies allowed concurrently (mirrors [constant Enemy.MAX_ACTIVE_ENEMIES]).
const MAX_SPACE_ENEMIES: int = Enemy.MAX_ACTIVE_ENEMIES
## Maximum active explosions allowed concurrently (mirrors [constant Explosion.MAX_ACTIVE_EXPLOSIONS]).
const MAX_ACTIVE_EXPLOSIONS: int = Explosion.MAX_ACTIVE_EXPLOSIONS

const SAVE_PATH := "user://save.cfg"
const SETTINGS_PATH := "user://settings.cfg"

var score: int = 0
var best_score: int = 0
var _is_new_best: bool = false
var _best_score_dirty: bool = false
var _last_best_save_ms: int = 0
var _music_muted: bool = false
var _sfx_muted: bool = false
var _hit_stop_active: bool = false
var _ui_button_tweens: Dictionary[int, Tween] = {}
var _base_hud_offsets: Dictionary[StringName, Variant] = {}
var next_boss_index: int = 0
var next_boss_score: int = BOSS_SCORE_GAPS[0]
var active_boss: Boss = null
var active_boarding: BoardingArena = null
var _boss_incoming: bool = false
var _boss_defeat_pending: bool = false
var _played_boss_intros: Dictionary[int, bool] = {}
var _pending_wreck: Node2D = null
var _warning_mode: String = "boss"
var _breach_boss_name: String = ""
var _restarting: bool = false
var _last_enemy_shoot_ms: int = 0
var _bg_fade_tween: Tween = null
var _fade_tween: Tween = null
var _current_bg_sector: int = 0
var _boarding_transition_active: bool = false

@onready var background_layer: CanvasLayer = $BackgroundLayer
@onready var space_backdrop: TextureRect = $BackgroundLayer/SpaceBackdrop
@onready var space_backdrop_fade: TextureRect = $BackgroundLayer/SpaceBackdropFade
@onready var music_player: AudioStreamPlayer = $MusicPlayer
@onready var start_panel: Control = $OverlayHUD/StartPanel
@onready var start_title_label: Label = $OverlayHUD/StartPanel/StartBox/Title
@onready var start_best_label: Label = $OverlayHUD/StartPanel/StartBox/BestLabel
@onready var start_button: Button = $OverlayHUD/StartPanel/StartBox/StartButton
@onready var start_language_button: Button = $OverlayHUD/StartPanel/StartBox/LanguageButton
@onready var camera: ShakeCamera2D = $Camera2D
@onready var player: Player = $Player
@onready var spawn_timer: Timer = $SpawnTimer
@onready var pickup_spawn_timer: Timer = $PickupSpawnTimer
@onready var score_label: Label = $HUD/ScoreLabel
@onready var best_score_label: Label = $HUD/BestScoreLabel
@onready var health_label: Label = $HUD/HealthLabel
@onready var game_over_panel: VBoxContainer = $OverlayHUD/GameOverPanel
@onready var game_over_label: Label = $OverlayHUD/GameOverPanel/GameOverLabel
@onready var game_over_best_label: Label = $OverlayHUD/GameOverPanel/BestResultLabel
@onready var restart_button: Button = $OverlayHUD/GameOverPanel/RestartButton
@onready var explosion_sfx: AudioStreamPlayer = $ExplosionSFX
@onready var boss_alarm: AudioStreamPlayer = $BossAlarm
@onready var final_boss_alarm: AudioStreamPlayer = $FinalBossAlarm
@onready var enemy_shoot_sfx: AudioStreamPlayer = $EnemyShootSFX
@onready var hit_sfx: AudioStreamPlayer = $HitSFX
@onready var boss_bar_container: VBoxContainer = $HUD/BossBarContainer
@onready var boss_name_label: Label = $HUD/BossBarContainer/BossNameLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarContainer/BossHPBar
@onready var warning_label: Label = $HUD/WarningLabel
@onready var upgrade_panel: VBoxContainer = $OverlayHUD/UpgradePanel
@onready var loop_complete_panel: ColorRect = $OverlayHUD/LoopCompletePanel
@onready var loop_title_label: Label = $OverlayHUD/LoopCompletePanel/LoopBox/TitleLabel
@onready var loop_body_label: Label = $OverlayHUD/LoopCompletePanel/LoopBox/BodyLabel
@onready var loop_continue_button: Button = $OverlayHUD/LoopCompletePanel/LoopBox/ContinueButton
@onready var boss_intro_overlay: ColorRect = $OverlayHUD/BossIntroOverlay
@onready var skip_intro_label: Label = $OverlayHUD/BossIntroOverlay/SkipLabel
@onready var transition_fade: ColorRect = $OverlayHUD/TransitionFade
@onready var overlay_hud: CanvasLayer = $OverlayHUD
@onready var pause_panel: Control = $OverlayHUD/PausePanel

var _current_hp_display: int = 3


func _ready() -> void:
	next_boss_score = _get_boss_score_gap(0)
	_update_spawn_interval()
	player.died.connect(_on_player_died)
	player.damaged.connect(_on_player_damaged)
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	pickup_spawn_timer.timeout.connect(_on_pickup_spawn_timer_timeout)
	restart_button.pressed.connect(_on_restart_pressed)
	upgrade_panel.upgrade_chosen.connect(_on_upgrade_chosen)
	game_over_panel.visible = false
	player.health_changed.connect(_on_player_health_changed)
	start_button.pressed.connect(_on_start_pressed)
	start_language_button.pressed.connect(Locale.toggle_language)
	_load_best_score()
	_load_audio_settings()
	_apply_audio_bus_states()
	_setup_overlay_ui_polish()
	_cache_base_hud_offsets()
	get_viewport().size_changed.connect(_apply_safe_area_hud)
	_apply_safe_area_hud()
	get_tree().quit_on_go_back = false
	Locale.language_changed.connect(_on_language_changed)
	TouchControls.touch_state_changed.connect(_on_touch_state_changed)
	_apply_localization()
	player.hide()
	score_label.hide()
	best_score_label.hide()
	health_label.hide()
	get_tree().paused = true
	TouchControls.set_mode(TouchControls.Mode.HIDDEN)
	_play_music(MENU_MUSIC)
	start_button.grab_focus()
	_warmup_webgl_shaders.call_deferred()


## Applies Godot 4.8 Theme Sounds and offset_transform spring polish to all OverlayHUD buttons.
func _setup_overlay_ui_polish() -> void:
	var ui_theme := Theme.new()
	ui_theme.set_sound(&"pressed_sound", &"Button", UI_CLICK_SFX)
	ui_theme.set_sound(&"hover_sound", &"Button", UI_HOVER_SFX)
	ui_theme.set_sound(&"focus_sound", &"Button", UI_HOVER_SFX)
	for child: Node in overlay_hud.get_children():
		if child is Control:
			var ctrl := child as Control
			if ctrl.theme == null:
				ctrl.theme = ui_theme
	var cards_row := upgrade_panel.get_node_or_null("CardsRow") as Control
	if cards_row != null and cards_row.theme != null:
		cards_row.theme.set_sound(&"pressed_sound", &"Button", UI_CLICK_SFX)
		cards_row.theme.set_sound(&"hover_sound", &"Button", UI_HOVER_SFX)
		cards_row.theme.set_sound(&"focus_sound", &"Button", UI_HOVER_SFX)
	for node: Node in overlay_hud.find_children("*", "BaseButton", true, false):
		var btn := node as BaseButton
		btn.offset_transform_enabled = true
		btn.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
		btn.mouse_entered.connect(_animate_ui_button.bind(btn, Vector2(1.05, 1.05), 0.10))
		btn.mouse_exited.connect(_animate_ui_button.bind(btn, Vector2.ONE, 0.12))
		btn.focus_entered.connect(_animate_ui_button.bind(btn, Vector2(1.05, 1.05), 0.10))
		btn.focus_exited.connect(_animate_ui_button.bind(btn, Vector2.ONE, 0.12))
		btn.button_down.connect(_animate_ui_button.bind(btn, Vector2(0.95, 0.95), 0.06))
		btn.button_up.connect(_on_ui_button_up.bind(btn))


func _on_ui_button_up(btn: BaseButton) -> void:
	if not is_instance_valid(btn):
		return
	var target_scale := Vector2(1.05, 1.05) if (btn.is_hovered() or btn.has_focus()) else Vector2.ONE
	_animate_ui_button(btn, target_scale, 0.10)


func _animate_ui_button(btn: BaseButton, target_scale: Vector2, duration: float) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	var id := btn.get_instance_id()
	var prev: Tween = _ui_button_tweens.get(id, null)
	if is_instance_valid(prev):
		prev.kill()
	var tw := btn.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	tw.tween_property(btn, "offset_transform_scale", target_scale, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ui_button_tweens[id] = tw


func _cache_base_hud_offsets() -> void:
	_base_hud_offsets = {
		&"score": Vector2(score_label.offset_left, score_label.offset_top),
		&"health": Vector2(health_label.offset_left, health_label.offset_top),
		&"best": Vector2(best_score_label.offset_right, best_score_label.offset_top),
		&"boss_top": boss_bar_container.offset_top,
		&"warn_top": warning_label.offset_top,
	}


## Returns display safe-area insets converted into UI viewport coordinates (`left`, `top`, `right`, `bottom`).
func get_safe_area_insets() -> Dictionary[String, float]:
	var zero: Dictionary[String, float] = {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if DisplayServer.get_name() == "headless":
		return zero
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var screen := Vector2(DisplayServer.screen_get_size())
	if safe.size.x <= 0.0 or safe.size.y <= 0.0 or screen.x <= 0.0 or screen.y <= 0.0:
		return zero
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return zero
	var to_ui := vp / screen
	return {
		"left": maxf(0.0, safe.position.x * to_ui.x),
		"top": maxf(0.0, safe.position.y * to_ui.y),
		"right": maxf(0.0, (screen.x - safe.end.x) * to_ui.x),
		"bottom": maxf(0.0, (screen.y - safe.end.y) * to_ui.y),
	}


func _apply_safe_area_hud() -> void:
	if _base_hud_offsets.is_empty():
		return
	var insets := get_safe_area_insets()
	var pad_l: float = insets["left"]
	var pad_t: float = insets["top"]
	var pad_r: float = insets["right"]
	var base_score: Vector2 = _base_hud_offsets[&"score"]
	var base_health: Vector2 = _base_hud_offsets[&"health"]
	var base_best: Vector2 = _base_hud_offsets[&"best"]
	score_label.offset_left = base_score.x + pad_l
	score_label.offset_top = base_score.y + pad_t
	health_label.offset_left = base_health.x + pad_l
	health_label.offset_top = base_health.y + pad_t
	best_score_label.offset_right = base_best.x - pad_r
	best_score_label.offset_left = best_score_label.offset_right - 240.0
	best_score_label.offset_top = base_best.y + pad_t
	boss_bar_container.offset_top = float(_base_hud_offsets[&"boss_top"]) + pad_t
	warning_label.offset_top = float(_base_hud_offsets[&"warn_top"]) + pad_t


## Coroutine that briefly slows [member Engine.time_scale] to [param slow_scale] for [param duration] real seconds.
func trigger_hit_stop(duration: float = 0.055, slow_scale: float = 0.05) -> void:
	if _hit_stop_active or DisplayServer.get_name() == "headless":
		return
	_hit_stop_active = true
	Engine.time_scale = slow_scale
	await get_tree().create_timer(duration, true, false, true).timeout
	if not is_inside_tree():
		return
	Engine.time_scale = 1.0
	_hit_stop_active = false


## Triggers gamepad rumble ([param weak], [param strong], [param duration]) and optional mobile haptic vibration ([param handheld_ms]).
func trigger_rumble(weak: float, strong: float, duration: float, handheld_ms: int = 0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not Input.get_connected_joypads().is_empty():
		Input.start_joy_vibration(0, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), duration)
	if handheld_ms > 0 and TouchControls.is_touch_active() and (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		Input.vibrate_handheld(handheld_ms)


func _warmup_webgl_shaders() -> void:
	# WebGL'de ilk patlama/boss/shader derlemesinden kaynaklanan anlık donmaları başlangıç ekranında sessizce önle
	if DisplayServer.get_name() == "headless":
		return
	var holder := Node2D.new()
	holder.name = "WebGLWarmup"
	holder.process_mode = Node.PROCESS_MODE_ALWAYS
	holder.position = Vector2(-64.0, -64.0)
	holder.modulate = Color(1.0, 1.0, 1.0, 0.01)
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	for sh in WARMUP_SHADERS:
		var spr := Sprite2D.new()
		spr.texture = tex
		var mat := ShaderMaterial.new()
		mat.shader = sh
		spr.material = mat
		holder.add_child(spr)
	if explosion_scene != null:
		var exp_fx := explosion_scene.instantiate() as CPUParticles2D
		exp_fx.amount = 2
		exp_fx.lifetime = 0.05
		var fl := exp_fx.get_node_or_null("FlashLight") as PointLight2D
		if fl:
			fl.energy = 0.01
		holder.add_child(exp_fx)
	add_child(holder)
	for _i in range(3):
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if is_instance_valid(holder):
		holder.queue_free()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_hit_stop_active = false
	_flush_best_score(true)
	if is_instance_valid(_pending_wreck) and not _pending_wreck.is_inside_tree():
		_pending_wreck.free()
	_pending_wreck = null
	if Locale.language_changed.is_connected(_on_language_changed):
		Locale.language_changed.disconnect(_on_language_changed)
	if TouchControls.touch_state_changed.is_connected(_on_touch_state_changed):
		TouchControls.touch_state_changed.disconnect(_on_touch_state_changed)
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_apply_safe_area_hud):
		vp.size_changed.disconnect(_apply_safe_area_hud)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_flush_best_score(true)
			if DisplayServer.get_name() != "headless" and is_instance_valid(pause_panel) and pause_panel.has_method(&"open_pause_if_possible"):
				pause_panel.open_pause_if_possible()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if is_instance_valid(start_panel) and start_panel.visible:
				get_tree().quit()
			elif is_instance_valid(pause_panel) and pause_panel.has_method(&"handle_back_request"):
				pause_panel.handle_back_request()


func _get_boss_score_gap(boss_idx: int) -> int:
	var use_fast_gaps := OS.is_debug_build() and debug_fast_bosses
	var gaps := DEBUG_BOSS_SCORE_GAPS if use_fast_gaps else BOSS_SCORE_GAPS
	if boss_idx < gaps.size():
		return gaps[boss_idx]
	return 85 if use_fast_gaps else LOOP_BOSS_SCORE_GAP


func _update_spawn_interval() -> void:
	var target_wait := WAVE_SPAWN_INTERVALS[next_boss_index] if next_boss_index < WAVE_SPAWN_INTERVALS.size() else LOOP_SPAWN_INTERVAL
	spawn_timer.wait_time = maxf(min_spawn_wait, target_wait)


func _on_start_pressed() -> void:
	if not start_panel.visible:
		return

	start_panel.hide()
	player.show()
	score_label.show()
	best_score_label.show()
	health_label.show()
	get_tree().paused = false
	TouchControls.set_mode(TouchControls.Mode.SPACE)
	spawn_timer.start()
	pickup_spawn_timer.start()
	_play_music(_get_space_wave_music())


func _get_space_wave_music() -> AudioStream:
	var bosses_per_loop := BOSS_SCORE_GAPS.size()
	var sector := next_boss_index % bosses_per_loop
	var loop_count := next_boss_index / bosses_per_loop
	# Sektör 5 (Apex Overlord alanı): Battle Theme A
	if sector == bosses_per_loop - 1:
		return FINAL_BOSS_MUSIC
	# Loop 2+ normal uzay dalgaları: Boss Battle Theme
	if loop_count >= 1:
		return LOOP_MUSIC
	return LATE_MUSIC if next_boss_index >= 2 else EARLY_MUSIC


func _play_music(track: AudioStream) -> void:
	if _music_muted:
		music_player.stream = track
		music_player.stop()
		return
	if music_player.stream == track and music_player.playing:
		return
	music_player.stream = track
	music_player.stream_paused = false
	music_player.play()


func _apply_audio_bus_states() -> void:
	var music_bus := AudioServer.get_bus_index(&"Music")
	if music_bus >= 0:
		AudioServer.set_bus_mute(music_bus, _music_muted)
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	if sfx_bus >= 0:
		AudioServer.set_bus_mute(sfx_bus, _sfx_muted)
	var ui_bus := AudioServer.get_bus_index(&"UI")
	if ui_bus >= 0:
		AudioServer.set_bus_mute(ui_bus, _sfx_muted)


## Returns [code]true[/code] when the Music audio bus is muted.
func is_music_muted() -> bool:
	return _music_muted


## Updates and persists music mute state, muting the [code]Music[/code] bus and starting/stopping playback cleanly.
func set_music_muted(muted: bool) -> void:
	_music_muted = muted
	_save_audio_settings()
	_apply_audio_bus_states()
	if _music_muted:
		music_player.stop()
	elif music_player.stream != null and not boss_intro_overlay.visible:
		music_player.stream_paused = false
		music_player.play()


## Toggles music mute state and returns the new muted boolean.
func toggle_music_muted() -> bool:
	set_music_muted(not _music_muted)
	return _music_muted


## Returns [code]true[/code] when the SFX and UI audio buses are muted.
func is_sfx_muted() -> bool:
	return _sfx_muted


## Updates and persists SFX/UI mute state across both the [code]SFX[/code] and [code]UI[/code] audio buses.
func set_sfx_muted(muted: bool) -> void:
	_sfx_muted = muted
	_save_audio_settings()
	_apply_audio_bus_states()


## Toggles SFX/UI mute state and returns the new muted boolean.
func toggle_sfx_muted() -> bool:
	set_sfx_muted(not _sfx_muted)
	return _sfx_muted


## Plays a centralized, 75 ms-throttled enemy shot sound with randomized pitch in [param pitch_min]..[param pitch_max].
func play_enemy_shoot_sfx(pitch_min: float = 0.88, pitch_max: float = 1.12) -> void:
	if not is_instance_valid(enemy_shoot_sfx) or game_over_panel.visible:
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_enemy_shoot_ms < 75:
		return
	_last_enemy_shoot_ms = now_ms
	enemy_shoot_sfx.pitch_scale = randf_range(pitch_min, pitch_max)
	enemy_shoot_sfx.play()


func _transition_space_sector(sector_idx: int) -> void:
	var target_sector := sector_idx % SPACE_BG_PATHS.size()
	if target_sector == _current_bg_sector:
		return
	var next_tex := load(SPACE_BG_PATHS[target_sector]) as Texture2D
	if next_tex == null:
		return
	_current_bg_sector = target_sector
	if is_instance_valid(_bg_fade_tween):
		_bg_fade_tween.kill()
	space_backdrop_fade.texture = next_tex
	space_backdrop_fade.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_bg_fade_tween = create_tween()
	_bg_fade_tween.tween_property(space_backdrop_fade, "modulate:a", 1.0, 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bg_fade_tween.tween_callback(func() -> void:
		if is_instance_valid(space_backdrop) and is_instance_valid(space_backdrop_fade):
			space_backdrop.texture = next_tex
			space_backdrop_fade.modulate = Color(1.0, 1.0, 1.0, 0.0)
			space_backdrop_fade.texture = null
	)


func _on_spawn_timer_timeout() -> void:
	if enemy_scene == null or game_over_panel.visible or not is_instance_valid(player):
		return
	if get_tree().get_node_count_in_group(&"enemies") >= MAX_SPACE_ENEMIES:
		return

	var loop_count := next_boss_index / BOSS_SCORE_GAPS.size()
	# Only the first 4 defeated bosses join the mini-boss wave pool; Boss 5 (Apex Overlord) never does.
	var unlocked_minis := mini(next_boss_index, 4)
	var mini_chance: float = MINI_BOSS_CHANCES[unlocked_minis]
	var tank_chance: float = TANK_SPAWN_CHANCE if (score >= 10 or next_boss_index > 0) and tank_enemy_scene != null else 0.0
	var roll := randf()

	if unlocked_minis > 0 and roll < mini_chance:
		var mini := MINI_BOSS_SCENE.instantiate() as MiniBossEnemy
		var mini_kind := randi() % unlocked_minis
		mini.setup(mini_kind, player, loop_count)
		mini.speed += minf(next_boss_index * 8.0, 45.0)
		mini.global_position = _get_random_edge_position()
		mini.defeated.connect(_on_enemy_defeated)
		mini.minion_spawned.connect(_on_boss_minion_spawned)
		add_child(mini)
		mini.reset_physics_interpolation()
	elif roll < mini_chance + tank_chance:
		var tank := tank_enemy_scene.instantiate() as Enemy
		tank.global_position = _get_random_edge_position()
		tank.target = player
		tank.max_hp += loop_count
		tank.speed += minf(next_boss_index * 12.0, 70.0)
		tank.defeated.connect(_on_enemy_defeated)
		add_child(tank)
		tank.reset_physics_interpolation()
	else:
		var drone := enemy_scene.instantiate() as Enemy
		drone.global_position = _get_random_edge_position()
		drone.target = player
		drone.speed += minf(next_boss_index * 14.0 + score * 0.08, 110.0)
		drone.defeated.connect(_on_enemy_defeated)
		add_child(drone)
		drone.reset_physics_interpolation()

	_update_spawn_interval()


func _get_random_edge_position() -> Vector2:
	var size := get_viewport_rect().size
	var margin := 30.0
	var side := randi() % 4

	match side:
		0: # Top edge
			return Vector2(randf_range(0.0, size.x), -margin)
		1: # Bottom edge
			return Vector2(randf_range(0.0, size.x), size.y + margin)
		2: # Left edge
			return Vector2(-margin, randf_range(0.0, size.y))
		_: # Right edge
			return Vector2(size.x + margin, randf_range(0.0, size.y))


func _on_enemy_defeated(death_position: Vector2, points: int) -> void:
	if game_over_panel.visible:
		return
	_award_defeat_points(points)
	
	camera.shake(4.0)
	explosion_sfx.pitch_scale = randf_range(0.85, 1.15)
	explosion_sfx.play()
	
	if explosion_scene != null and get_tree().get_node_count_in_group(&"explosions") < MAX_ACTIVE_EXPLOSIONS:
		var explosion := explosion_scene.instantiate() as CPUParticles2D
		if explosion != null:
			explosion.global_position = death_position
			add_child.call_deferred(explosion)

	_check_boss_threshold()


func _award_defeat_points(points: int) -> void:
	score += points
	score_label.text = Locale.t("score") % score
	if score > best_score:
		best_score = score
		_is_new_best = true
		_best_score_dirty = true
		_flush_best_score(false)
		best_score_label.text = Locale.t("best_score") % best_score
	if is_instance_valid(player):
		player.on_enemy_killed()


func _flush_best_score(force: bool) -> void:
	if not _best_score_dirty:
		return
	var now_ms := Time.get_ticks_msec()
	if not force and (now_ms - _last_best_save_ms) < 10000:
		return
	_best_score_dirty = false
	_last_best_save_ms = now_ms
	_save_best_score()


## Checks whether [member score] reached [member next_boss_score] and starts the boss warning alarm sequence.
func _check_boss_threshold() -> bool:
	if _boss_incoming or _boss_defeat_pending or active_boss != null:
		return false
	if upgrade_panel.visible or game_over_panel.visible:
		return false
	if score < next_boss_score or boss_scene == null or not is_instance_valid(player):
		return false

	_boss_incoming = true
	spawn_timer.stop()
	warning_label.show()
	var is_final_boss := (next_boss_index % BOSS_SCORE_GAPS.size()) == (BOSS_SCORE_GAPS.size() - 1)
	var alarm_player := final_boss_alarm if is_final_boss else boss_alarm
	alarm_player.play()
	var alarm_duration := alarm_player.stream.get_length() if alarm_player.stream != null else 2.5
	get_tree().create_timer(alarm_duration, false).timeout.connect(_spawn_boss)
	return true


func _spawn_boss() -> void:
	_boss_incoming = false
	warning_label.hide()
	if game_over_panel.visible or not is_instance_valid(player):
		return

	if next_boss_index < BOSS_INTRO_PATHS.size() and not _played_boss_intros.has(next_boss_index):
		_played_boss_intros[next_boss_index] = true
		var intro_stream := load(BOSS_INTRO_PATHS[next_boss_index]) as VideoStream
		if intro_stream != null:
			boss_alarm.stop()
			final_boss_alarm.stop()
			music_player.stream_paused = true
			get_tree().paused = true
			boss_intro_overlay.intro_finished.connect(_on_boss_intro_finished, CONNECT_ONE_SHOT)
			boss_intro_overlay.play_intro(intro_stream)
			return

	_spawn_boss_now()


func _on_boss_intro_finished() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	while TouchControls.is_orientation_blocked():
		await TouchControls.orientation_block_changed
		if not is_inside_tree():
			return
	Input.action_release(&"dash")
	get_tree().paused = false
	if not _music_muted:
		music_player.stream_paused = false
	if game_over_panel.visible or not is_instance_valid(player):
		return
	_spawn_boss_now()


func _spawn_boss_now() -> void:
	var boss := boss_scene.instantiate() as Boss
	var loop_count := next_boss_index / BOSS_SCORE_GAPS.size()
	boss.setup(next_boss_index, player, 1.0 + loop_count * 0.5)
	boss.global_position = _get_random_edge_position()
	boss.hp_changed.connect(_on_boss_hp_changed)
	boss.defeated.connect(_on_boss_defeated)
	boss.minion_spawned.connect(_on_boss_minion_spawned)
	add_child(boss)
	boss.reset_physics_interpolation()

	active_boss = boss
	var is_final_boss := (next_boss_index % BOSS_SCORE_GAPS.size()) == (BOSS_SCORE_GAPS.size() - 1)
	if is_final_boss:
		_play_music(FINAL_BOSS_MUSIC)
	else:
		_play_music(BOSS_MUSIC)
	boss_bar_container.visible = true
	if loop_count > 0:
		boss_name_label.text = "%s  [LOOP %d]" % [boss.get_boss_name(), loop_count + 1]
	else:
		boss_name_label.text = boss.get_boss_name()
	boss_hp_bar.max_value = boss.max_hp
	boss_hp_bar.value = boss.hp


func _on_boss_hp_changed(current_hp: int, max_hp_val: int) -> void:
	boss_hp_bar.max_value = max_hp_val
	boss_hp_bar.value = current_hp


func _on_boss_minion_spawned(minion: Node2D) -> void:
	minion.defeated.connect(_on_enemy_defeated)


func _on_boss_defeated(death_position: Vector2, points: int) -> void:
	if not is_instance_valid(active_boss):
		return
	_boss_defeat_pending = true
	var boss_visual := active_boss.get_active_visual()
	var wreck: Node2D = null
	if boss_visual != null:
		wreck = boss_visual.duplicate(0) as Node2D
		wreck.transform = boss_visual.global_transform
	if is_instance_valid(_pending_wreck) and _pending_wreck != wreck:
		_free_pending_wreck(_pending_wreck)
	_pending_wreck = wreck
	var defeated_boss_name := active_boss.get_boss_name()
	var defeated_boss_index := active_boss.boss_index
	_finish_boss_defeat.call_deferred(death_position, points, wreck, defeated_boss_name, defeated_boss_index)


func _free_pending_wreck(wreck: Node2D) -> void:
	if is_instance_valid(wreck):
		if wreck.is_inside_tree():
			wreck.queue_free()
		else:
			wreck.free()
	if _pending_wreck == wreck:
		_pending_wreck = null


func _spawn_docking_fx(target_pos: Vector2) -> Node2D:
	var fx := Node2D.new()
	fx.name = "DockingFX"
	fx.global_position = target_pos
	fx.z_index = 5
	fx.set_meta("r", 64.0)
	fx.set_meta("a", 0.85)
	fx.draw.connect(func() -> void:
		var r: float = float(fx.get_meta("r"))
		var a: float = float(fx.get_meta("a"))
		fx.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(0.28, 0.92, 1.0, a * 0.35), 7.0, true)
		fx.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(0.55, 0.98, 1.0, a), 2.5, true)
	)

	# Hasarlı boss gövdesinden çıkan hafif kıvılcımlar (sızma öncesi devre dışı gemi hissi)
	var sparks := CPUParticles2D.new()
	sparks.emitting = true
	sparks.amount = 16
	sparks.lifetime = 0.45
	sparks.spread = 180.0
	sparks.gravity = Vector2.ZERO
	sparks.initial_velocity_min = 24.0
	sparks.initial_velocity_max = 75.0
	sparks.scale_amount_min = 2.0
	sparks.scale_amount_max = 4.0
	sparks.color = Color(1.0, 0.65, 0.25, 0.9)
	fx.add_child(sparks)
	add_child(fx)

	var ring_tw := fx.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP).set_loops()
	ring_tw.tween_method(func(val: float) -> void:
		if is_instance_valid(fx):
			fx.set_meta("r", val)
			fx.queue_redraw()
	, 72.0, 42.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	ring_tw.tween_method(func(val: float) -> void:
		if is_instance_valid(fx):
			fx.set_meta("r", val)
			fx.queue_redraw()
	, 42.0, 68.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return fx


## Coroutine that docks the player ship alongside the disabled boss wreck and fades to black before boarding.
func _play_boarding_approach(death_position: Vector2, wreck: Node2D) -> Vector2:
	_boarding_transition_active = true
	var final_pos := death_position

	var docking_fx: Node2D = null
	if is_instance_valid(wreck):
		var saved_xform := wreck.transform
		if wreck.get_parent() == null:
			add_child(wreck)
		wreck.global_transform = saved_xform
		wreck.modulate = Color(0.80, 0.74, 0.78, 1.0)
		docking_fx = _spawn_docking_fx(death_position)
		camera.shake(8.0)
		trigger_hit_stop(0.075, 0.08)
		trigger_rumble(0.55, 0.85, 0.24, 55)
		if is_instance_valid(explosion_sfx):
			explosion_sfx.pitch_scale = 0.88
			explosion_sfx.play()

	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP).set_parallel(true)

	if is_instance_valid(player):
		player.prepare_for_docking()

		var view_size := get_viewport_rect().size
		var from_boss := player.global_position - death_position
		var approach_dir := from_boss.normalized() if from_boss.length_squared() > 16.0 else Vector2.LEFT
		var dock_pos := (death_position + approach_dir * 72.0).clamp(Vector2(36.0, 36.0), view_size - Vector2(36.0, 36.0))
		var target_rot := (death_position - dock_pos).angle()
		var smooth_rot := player.rotation + angle_difference(player.rotation, target_rot)

		tw.tween_property(player, "rotation", smooth_rot, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(player, "global_position", dock_pos, 1.18).set_delay(0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		var drone := player.get_drone_node()
		if is_instance_valid(drone) and drone.visible:
			var drone_dock := dock_pos + approach_dir.orthogonal() * 34.0
			tw.tween_property(drone, "global_position", drone_dock, 1.15).set_delay(0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

		if is_instance_valid(wreck):
			var drift_pos := (death_position - approach_dir * 14.0).clamp(Vector2(56.0, 56.0), view_size - Vector2(56.0, 56.0))
			final_pos = drift_pos
			tw.tween_property(wreck, "global_position", drift_pos, 1.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(wreck, "rotation", wreck.rotation + 0.12, 1.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			if is_instance_valid(docking_fx):
				tw.tween_property(docking_fx, "global_position", drift_pos, 1.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	if is_instance_valid(transition_fade):
		tw.tween_property(transition_fade, "color:a", 1.0, 0.48).set_delay(1.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		tw.tween_interval(1.9)

	await tw.finished
	if not is_inside_tree():
		return final_pos

	if is_instance_valid(docking_fx):
		docking_fx.queue_free()
	if is_instance_valid(wreck) and wreck.get_parent() == self:
		var final_xform := wreck.global_transform
		remove_child(wreck)
		wreck.modulate = Color.WHITE
		wreck.transform = final_xform
		final_pos = final_xform.origin
	return final_pos


## End-to-end coroutine managing boss docking, boarding assault, wreck explosion, loop modal, and upgrade selection.
func _finish_boss_defeat(death_position: Vector2, points: int, wreck: Node2D, defeated_boss_name: String, defeated_boss_index: int) -> void:
	active_boss = null
	if game_over_panel.visible:
		_free_pending_wreck(wreck)
		_boss_defeat_pending = false
		return

	_clear_space_hazards()
	spawn_timer.stop()
	pickup_spawn_timer.stop()
	_warning_mode = "breach"
	_breach_boss_name = defeated_boss_name
	warning_label.text = Locale.t("boarding_breach") % defeated_boss_name
	warning_label.show()
	death_position = await _play_boarding_approach(death_position, wreck)
	if not is_inside_tree():
		_free_pending_wreck(wreck)
		return
	warning_label.hide()
	_warning_mode = "boss"
	warning_label.text = Locale.t("warning_boss")

	if game_over_panel.visible:
		_free_pending_wreck(wreck)
		if is_instance_valid(transition_fade):
			transition_fade.color.a = 0.0
		_boarding_transition_active = false
		_boss_defeat_pending = false
		return

	_clear_space_hazards()

	var boarding_won := await _run_boarding_phase(defeated_boss_name, defeated_boss_index, true)
	if not is_inside_tree():
		_free_pending_wreck(wreck)
		return
	if not boarding_won:
		_free_pending_wreck(wreck)
		_boss_defeat_pending = false
		_on_player_died()
		return

	_award_defeat_points(points)
	_flush_best_score(true)

	next_boss_index += 1
	_play_music(_get_space_wave_music())
	next_boss_score = score + _get_boss_score_gap(next_boss_index)
	_update_spawn_interval()

	if is_instance_valid(wreck):
		_pending_wreck = null
		var effects := BOSS_DEFEAT_EFFECTS.instantiate() as BossDefeatEffects
		add_child(effects)
		effects.global_position = death_position
		await effects.play(wreck, explosion_scene, explosion_sfx, camera.shake)
		if not is_inside_tree():
			return
	if not game_over_panel.visible:
		boss_bar_container.hide()
		await get_tree().create_timer(0.35, false).timeout
		if not is_inside_tree():
			return
	_boss_defeat_pending = false
	if game_over_panel.visible or not is_instance_valid(player):
		return

	var bosses_per_loop := BOSS_SCORE_GAPS.size()
	if next_boss_index > 0 and next_boss_index % bosses_per_loop == 0:
		var completed_loop := next_boss_index / bosses_per_loop
		await _show_loop_complete_modal(defeated_boss_name, completed_loop)
		if not is_inside_tree() or game_over_panel.visible or not is_instance_valid(player):
			return

	var excluded: Array[String] = []
	if player.has_dash_nova:
		excluded.append("dash_nova")
	if player.rocket_chance >= 0.80:
		excluded.append("rocket_core")
	if player.overclock_stacks >= player.MAX_OVERCLOCK_STACKS:
		excluded.append("overclock")
	if player.nano_repair_active:
		excluded.append("nano_repair")
	upgrade_panel.show_choices(excluded)


func _show_loop_complete_modal(final_boss_name: String, completed_loop: int) -> void:
	var next_loop := completed_loop + 1
	loop_title_label.text = Locale.t("loop_victory_title") % completed_loop
	loop_body_label.text = Locale.t("loop_victory_body") % [final_boss_name, next_loop]
	loop_continue_button.text = Locale.t("loop_victory_continue") % next_loop
	loop_complete_panel.visible = true
	TouchControls.set_mode(TouchControls.Mode.HIDDEN)
	get_tree().paused = true
	loop_continue_button.grab_focus()
	await loop_continue_button.pressed
	if not is_inside_tree():
		return
	loop_complete_panel.visible = false
	while TouchControls.is_orientation_blocked():
		await TouchControls.orientation_block_changed
		if not is_inside_tree():
			return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	Input.action_release(&"dash")
	get_tree().paused = false
	TouchControls.set_mode(TouchControls.Mode.SPACE)


func _clear_space_hazards() -> void:
	for enemy: Node in get_tree().get_nodes_in_group(&"enemies"):
		if is_instance_valid(enemy):
			enemy.queue_free()
	for fx: Node in get_tree().get_nodes_in_group(&"explosions"):
		if is_instance_valid(fx):
			fx.queue_free()
	for child: Node in get_children():
		if child is Area2D:
			child.queue_free()


func _fade_screen(target_alpha: float, duration: float) -> void:
	if not is_instance_valid(transition_fade):
		return
	if is_instance_valid(_fade_tween):
		_fade_tween.kill()
	_fade_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_fade_tween.tween_property(transition_fade, "color:a", target_alpha, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _fade_tween.finished


## Returns [code]true[/code] while a boarding fade transition or arena completion banner is blocking pause input.
func is_boarding_transition_active() -> bool:
	return _boarding_transition_active or (
		is_instance_valid(active_boarding) and active_boarding.is_finishing()
	)


## Coroutine that swaps out space mode, runs the sector boarding arena, and restores space mode on completion.
func _run_boarding_phase(defeated_boss_name: String, defeated_boss_index: int, already_faded_out: bool = false) -> bool:
	_boarding_transition_active = true
	if not already_faded_out:
		await _fade_screen(1.0, 0.28)
		if not is_inside_tree():
			return false

	_set_space_mode_active(false)
	_clear_space_hazards()

	var level_scene := load(BOARDING_LEVEL_PATHS[defeated_boss_index % BOARDING_LEVEL_PATHS.size()]) as PackedScene
	var arena := level_scene.instantiate() as BoardingArena
	arena.boss_name = defeated_boss_name
	arena.enemy_hp_bonus = next_boss_index * 2
	active_boarding = arena
	add_child(arena)
	arena.camera.make_current()
	TouchControls.set_mode(TouchControls.Mode.BOARDING)
	var is_final_ship := (defeated_boss_index % BOSS_SCORE_GAPS.size()) == (BOSS_SCORE_GAPS.size() - 1)
	if is_final_ship:
		_play_music(FINAL_BOSS_MUSIC)
	else:
		_play_music(BOARDING_MUSIC)

	await _fade_screen(0.0, 0.35)
	if not is_inside_tree():
		return false
	_boarding_transition_active = false

	var won: bool = await arena.boarding_finished
	if not is_inside_tree():
		return false

	_boarding_transition_active = true
	await _fade_screen(1.0, 0.42)
	if not is_inside_tree():
		return false

	active_boarding = null
	if is_instance_valid(arena):
		arena.queue_free()
	if won:
		_set_space_mode_active(true)
		camera.make_current()
		TouchControls.set_mode(TouchControls.Mode.SPACE)
	else:
		background_layer.visible = true
		camera.make_current()

	await _fade_screen(0.0, 0.55)
	if not is_inside_tree():
		return false
	_boarding_transition_active = false
	return won


func _set_space_mode_active(active: bool) -> void:
	background_layer.visible = active
	score_label.visible = active
	best_score_label.visible = active
	health_label.visible = active
	boss_bar_container.visible = active and _boss_defeat_pending
	if is_instance_valid(player):
		player.set_space_active(active)


func _on_upgrade_chosen(upgrade_id: String) -> void:
	if not is_instance_valid(player):
		return
	player.apply_upgrade(upgrade_id)
	_transition_space_sector(next_boss_index)
	var target_tier := mini(next_boss_index, player.ship_tiers.size() - 1)
	if target_tier > player.current_tier:
		await get_tree().create_timer(0.16, false).timeout
		if not is_inside_tree() or game_over_panel.visible or not is_instance_valid(player):
			return
		camera.shake(7.0)
		await player.evolve_to_tier(target_tier)
		if not is_inside_tree() or game_over_panel.visible:
			return
		await get_tree().create_timer(0.25, false).timeout
		if not is_inside_tree() or game_over_panel.visible:
			return
	if not game_over_panel.visible:
		pickup_spawn_timer.start()
	if not _check_boss_threshold():
		spawn_timer.start()


func _on_player_died() -> void:
	spawn_timer.stop()
	pickup_spawn_timer.stop()
	boss_alarm.stop()
	final_boss_alarm.stop()
	warning_label.hide()
	boss_bar_container.hide()
	if is_instance_valid(player):
		player.set_space_active(false)
	_flush_best_score(true)
	_update_best_score_labels()
	TouchControls.set_mode(TouchControls.Mode.HIDDEN)
	game_over_panel.visible = true
	_play_music(MENU_MUSIC)
	restart_button.grab_focus()


func _on_pickup_spawn_timer_timeout() -> void:
	if pickup_scene == null or not is_instance_valid(player):
		return

	var pickup := pickup_scene.instantiate() as Pickup
	var size := get_viewport_rect().size
	var margin := 64.0
	pickup.global_position = Vector2(
		randf_range(margin, size.x - margin),
		randf_range(margin, size.y - margin)
	)
	pickup.type = (randi() % 3) as Pickup.Type
	add_child(pickup)
	pickup.reset_physics_interpolation()

func _on_player_health_changed(new_hp: int) -> void:
	_current_hp_display = new_hp
	health_label.text = Locale.t("hp") % new_hp


func _on_language_changed(_lang: String) -> void:
	_apply_localization()


func _on_touch_state_changed(_active: bool) -> void:
	_apply_localization()


func _apply_localization() -> void:
	start_title_label.text = Locale.t("game_title")
	start_button.text = Locale.t("press_to_start")
	start_language_button.text = Locale.t("lang_button")
	score_label.text = Locale.t("score") % score
	health_label.text = Locale.t("hp") % _current_hp_display
	game_over_label.text = Locale.t("game_over")
	restart_button.text = Locale.t("play_again")
	if _warning_mode == "breach" and _breach_boss_name != "":
		warning_label.text = Locale.t("boarding_breach") % _breach_boss_name
	else:
		warning_label.text = Locale.t("warning_boss")
	skip_intro_label.text = Locale.t("skip_intro_touch" if TouchControls.is_touch_active() else "skip_intro")
	_flush_best_score(true)
	_update_best_score_labels()


func _update_best_score_labels() -> void:
	var best_text := Locale.t("best_score") % best_score
	best_score_label.text = best_text
	start_best_label.text = best_text
	start_best_label.visible = best_score > 0
	if _is_new_best and score > 0:
		game_over_best_label.text = Locale.t("new_best") % best_score
	else:
		game_over_best_label.text = best_text


func _load_best_score() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_score = int(cfg.get_value("progress", "best_score", 0))


func _save_best_score() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("progress", "best_score", best_score)
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Failed to save best score to %s (error %d)." % [SAVE_PATH, err])


func _load_audio_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_music_muted = bool(cfg.get_value("audio", "music_muted", false))
		_sfx_muted = bool(cfg.get_value("audio", "sfx_muted", false))


func _save_audio_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("audio", "music_muted", _music_muted)
	cfg.set_value("audio", "sfx_muted", _sfx_muted)
	var err := cfg.save(SETTINGS_PATH)
	if err != OK:
		push_warning("Failed to save audio settings to %s (error %d)." % [SETTINGS_PATH, err])


func _on_player_damaged() -> void:
	camera.shake(12.0)
	hit_sfx.play()
	trigger_rumble(0.35, 0.65, 0.16, 35)


func _on_restart_pressed() -> void:
	if _restarting:
		return
	_restarting = true
	restart_button.disabled = true
	var tree := get_tree()
	if tree.reload_current_scene() == OK:
		tree.scene_changed.connect(
			func() -> void:
				if is_instance_valid(tree.current_scene) and tree.current_scene.has_method(&"_on_start_pressed"):
					tree.current_scene._on_start_pressed(),
			CONNECT_ONE_SHOT
		)
	else:
		_restarting = false
		restart_button.disabled = false
