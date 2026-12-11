extends Control
## Pause menüsü kontrolcüsü.
## Oyun duraklatıldığında (get_tree().paused = true) bile çalışmaya devam edebilmek için
## `process_mode = PROCESS_MODE_ALWAYS` olarak ayarlanmıştır.

@onready var pause_label: Label = $PauseBox/PauseLabel
@onready var resume_button: Button = $PauseBox/ResumeButton
@onready var language_button: Button = $PauseBox/LanguageButton
@onready var music_button: Button = $PauseBox/MusicButton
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
	exit_button.text = Locale.t("exit_game")


func _is_music_muted() -> bool:
	var main_node := get_tree().current_scene
	if main_node and main_node.has_method("is_music_muted"):
		return main_node.is_music_muted()
	return false


func _on_music_toggled() -> void:
	var main_node := get_tree().current_scene
	if main_node and main_node.has_method("toggle_music_muted"):
		main_node.toggle_music_muted()
	_apply_localization()


func _on_exit_pressed() -> void:
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if TouchControls.is_orientation_blocked():
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		if start_panel.visible or game_over_panel.visible or upgrade_panel.visible or (loop_complete_panel and loop_complete_panel.visible) or (boss_intro_overlay and boss_intro_overlay.visible):
			return
		var main_node := get_tree().current_scene
		if main_node and main_node.has_method("is_boarding_transition_active") and main_node.is_boarding_transition_active():
			return
		_toggle_pause()
		get_viewport().set_input_as_handled()


func _toggle_pause() -> void:
	var new_paused := not get_tree().paused
	get_tree().paused = new_paused
	visible = new_paused
	if new_paused:
		_apply_localization()
		resume_button.grab_focus()
