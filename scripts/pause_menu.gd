extends Control
## Pause menu controller for the overlay HUD.
## Runs with `PROCESS_MODE_ALWAYS` so pause/resume, audio, and language toggles remain active while paused.

const _UNPAUSE_RELEASE_ACTIONS: Array[StringName] = [
	&"dash",
	&"jump",
	&"dodge",
	&"attack",
	&"shoot",
]

@onready var pause_label: Label = $PauseBox/PauseLabel
@onready var resume_button: Button = $PauseBox/ResumeButton
@onready var language_button: Button = $PauseBox/LanguageButton
@onready var music_button: Button = $PauseBox/MusicButton
@onready var sfx_button: Button = $PauseBox/SfxButton
@onready var exit_button: Button = $PauseBox/ExitButton
@onready var start_panel: Control = $"../StartPanel"
@onready var game_over_panel: Control = $"../GameOverPanel"
@onready var upgrade_panel: Control = $"../UpgradePanel"
@onready var loop_complete_panel: Control = $"../LoopCompletePanel"
@onready var boss_intro_overlay: Control = $"../BossIntroOverlay"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	resume_button.pressed.connect(_toggle_pause)
	language_button.pressed.connect(Locale.toggle_language)
	music_button.pressed.connect(_on_music_toggled)
	sfx_button.pressed.connect(_on_sfx_toggled)
	exit_button.pressed.connect(_on_exit_pressed)
	if OS.has_feature("web"):
		exit_button.visible = false
	Locale.language_changed.connect(_on_language_changed)
	_apply_localization()


func _exit_tree() -> void:
	if Locale.language_changed.is_connected(_on_language_changed):
		Locale.language_changed.disconnect(_on_language_changed)


func _on_language_changed(_lang: String) -> void:
	_apply_localization()


func _apply_localization() -> void:
	pause_label.text = Locale.t("paused")
	resume_button.text = Locale.t("resume")
	language_button.text = Locale.t("lang_button")
	music_button.text = Locale.t("music_off" if _is_music_muted() else "music_on")
	sfx_button.text = Locale.t("sfx_off" if _is_sfx_muted() else "sfx_on")
	exit_button.text = Locale.t("exit_game")


func _is_music_muted() -> bool:
	var main_node := get_tree().current_scene
	if main_node != null and main_node.has_method("is_music_muted"):
		return bool(main_node.call("is_music_muted"))
	return false


func _is_sfx_muted() -> bool:
	var main_node := get_tree().current_scene
	if main_node != null and main_node.has_method("is_sfx_muted"):
		return bool(main_node.call("is_sfx_muted"))
	return false


func _on_music_toggled() -> void:
	var main_node := get_tree().current_scene
	if main_node != null and main_node.has_method("toggle_music_muted"):
		main_node.call("toggle_music_muted")
	_apply_localization()


func _on_sfx_toggled() -> void:
	var main_node := get_tree().current_scene
	if main_node != null and main_node.has_method("toggle_sfx_muted"):
		main_node.call("toggle_sfx_muted")
	_apply_localization()


func _on_exit_pressed() -> void:
	get_tree().quit()


## Returns true when the pause menu is allowed to open or close without racing modal overlays or transitions.
func _can_toggle_pause() -> bool:
	if TouchControls.is_orientation_blocked():
		return false
	if not visible and get_tree().paused:
		return false
	if start_panel.visible or game_over_panel.visible or upgrade_panel.visible or (loop_complete_panel and loop_complete_panel.visible) or (boss_intro_overlay and boss_intro_overlay.visible):
		return false
	var main_node := get_tree().current_scene
	if main_node != null and main_node.has_method("is_boarding_transition_active") and bool(main_node.call("is_boarding_transition_active")):
		return false
	return true


## Opens the pause menu if gameplay is active and no blocking modal or transition is running.
func open_pause_if_possible() -> void:
	if not visible and not get_tree().paused and _can_toggle_pause():
		_toggle_pause()


## Handles mobile/Android back navigation by toggling the pause menu when allowed.
func handle_back_request() -> void:
	if _can_toggle_pause():
		_toggle_pause()


func _unhandled_input(event: InputEvent) -> void:
	var is_start_press := false
	var is_joy_back_press := false
	var is_non_start_joy_button := false
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		is_start_press = jb.pressed and jb.button_index == JOY_BUTTON_START
		is_joy_back_press = visible and jb.pressed and jb.button_index == JOY_BUTTON_B
		is_non_start_joy_button = jb.button_index != JOY_BUTTON_START

	# Ignore non-Start joypad buttons on ui_cancel while unpaused so JOY_BUTTON_B stays dedicated to dodge;
	# allow JOY_BUTTON_B to back out and resume once the pause menu is already open.
	var is_cancel_press := event.is_action_pressed(&"ui_cancel") and not event.is_echo() and (visible or not is_non_start_joy_button)
	if is_start_press or is_joy_back_press or is_cancel_press:
		if not _can_toggle_pause():
			return
		_toggle_pause()
		get_viewport().set_input_as_handled()


## Toggles menu visibility and scene-tree pause state, releasing overlapping gameplay actions on resume.
func _toggle_pause() -> void:
	var new_paused := not visible
	if not new_paused:
		_release_gameplay_actions()
	get_tree().paused = new_paused
	visible = new_paused
	if new_paused:
		_apply_localization()
		resume_button.grab_focus()


## Releases gameplay actions that overlap menu confirm/cancel inputs so resuming never leaks a ghost action.
func _release_gameplay_actions() -> void:
	for action: StringName in _UNPAUSE_RELEASE_ACTIONS:
		Input.action_release(action)
