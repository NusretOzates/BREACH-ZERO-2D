extends ColorRect
## Full-screen 16:9 boss intro video overlay with guarded skip input and orientation-block syncing.
## Routes video audio through the `SFX` bus and disconnects from `TouchControls` on exit.

## Emitted once playback completes, is skipped, or receives a null stream.
signal intro_finished

@onready var video_player: VideoStreamPlayer = $AspectContainer/VideoPlayer
@onready var skip_label: Label = $SkipLabel

var _is_playing: bool = false
var _skip_delay: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	video_player.bus = &"SFX"
	video_player.finished.connect(_finish_intro)
	TouchControls.orientation_block_changed.connect(_on_orientation_block_changed)


func _exit_tree() -> void:
	if _is_playing and is_instance_valid(video_player):
		_is_playing = false
		video_player.stop()
		video_player.stream = null
	if TouchControls.orientation_block_changed.is_connected(_on_orientation_block_changed):
		TouchControls.orientation_block_changed.disconnect(_on_orientation_block_changed)


## Starts playback of [param stream] with a short skip guard, or emits [signal intro_finished] immediately if null.
func play_intro(stream: VideoStream) -> void:
	if stream == null:
		intro_finished.emit()
		return

	_is_playing = true
	_skip_delay = 0.45
	visible = true
	skip_label.visible = true
	video_player.stream = stream
	video_player.play()
	video_player.paused = TouchControls.is_orientation_blocked()


func _process(delta: float) -> void:
	if not _is_playing or TouchControls.is_orientation_blocked():
		return
	if _skip_delay > 0.0:
		_skip_delay = maxf(0.0, _skip_delay - delta)


func _input(event: InputEvent) -> void:
	if not _is_playing or TouchControls.is_orientation_blocked():
		return

	var is_skip_key := false
	if event is InputEventKey:
		var key_event := event as InputEventKey
		is_skip_key = (
			key_event.pressed
			and not key_event.is_echo()
			and (
				key_event.keycode == KEY_SPACE
				or key_event.keycode == KEY_ENTER
				or key_event.keycode == KEY_KP_ENTER
				or key_event.keycode == KEY_ESCAPE
			)
		)

	var is_skip_click := false
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		is_skip_click = mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		is_skip_click = (event as InputEventScreenTouch).pressed
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		is_skip_click = jb.pressed and (
			jb.button_index == JOY_BUTTON_A
			or jb.button_index == JOY_BUTTON_B
			or jb.button_index == JOY_BUTTON_START
		)

	if is_skip_key or is_skip_click:
		get_viewport().set_input_as_handled()
		if _skip_delay <= 0.0:
			_finish_intro()


## Stops video playback, releases the stream reference, hides the overlay, and emits [signal intro_finished].
func _finish_intro() -> void:
	if not _is_playing:
		return
	_is_playing = false
	video_player.stop()
	video_player.stream = null
	visible = false
	intro_finished.emit()


func _on_orientation_block_changed(blocked: bool) -> void:
	if _is_playing:
		video_player.paused = blocked
