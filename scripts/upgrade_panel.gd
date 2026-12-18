extends VBoxContainer
## Post-boss permanent upgrade selection modal displaying up to three randomized reward cards.
## Runs with `PROCESS_MODE_ALWAYS` and pauses gameplay until the player selects a card.

## Emitted when the player picks an upgrade card, passing its catalog identifier (`id`).
signal upgrade_chosen(upgrade_id: String)

## Full catalog of permanent upgrades with localization keys for each card's title and description.
const UPGRADES: Array[Dictionary] = [
	{"id": "piercing", "title_key": "upg_piercing_title", "desc_key": "upg_piercing_desc"},
	{"id": "ricochet", "title_key": "upg_ricochet_title", "desc_key": "upg_ricochet_desc"},
	{"id": "dash_nova", "title_key": "upg_dash_nova_title", "desc_key": "upg_dash_nova_desc"},
	{"id": "rocket_core", "title_key": "upg_rocket_core_title", "desc_key": "upg_rocket_core_desc"},
	{"id": "overclock", "title_key": "upg_overclock_title", "desc_key": "upg_overclock_desc"},
	{"id": "nano_repair", "title_key": "upg_nano_repair_title", "desc_key": "upg_nano_repair_desc"},
]

const _UNPAUSE_RELEASE_ACTIONS: Array[StringName] = [
	&"dash",
	&"jump",
	&"dodge",
	&"attack",
	&"shoot",
]

var _current_items: Array[Dictionary] = []

@onready var title_label: Label = $TitleLabel
@onready var cards: Array[Button] = [
	$CardsRow/Card1,
	$CardsRow/Card2,
	$CardsRow/Card3,
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	for i in range(cards.size()):
		cards[i].pressed.connect(_on_card_pressed.bind(i))
	Locale.language_changed.connect(_on_language_changed)
	_apply_localization()


func _exit_tree() -> void:
	if Locale.language_changed.is_connected(_on_language_changed):
		Locale.language_changed.disconnect(_on_language_changed)


## Populates up to three randomized upgrade cards excluding [param excluded] IDs, then pauses and shows the modal.
func show_choices(excluded: Array[String]) -> void:
	var pool: Array[Dictionary] = []
	for item: Dictionary in UPGRADES:
		if str(item["id"]) not in excluded:
			pool.append(item)
	if pool.is_empty():
		pool = UPGRADES.duplicate()
	pool.shuffle()

	_current_items.clear()
	var count := mini(cards.size(), pool.size())
	for i in range(cards.size()):
		if i < count:
			_current_items.append(pool[i])
			cards[i].visible = true
		else:
			cards[i].visible = false

	_apply_localization()
	visible = true
	get_tree().paused = true
	if count > 0:
		cards[0].grab_focus()


func _on_language_changed(_lang: String) -> void:
	_apply_localization()


func _apply_localization() -> void:
	title_label.text = Locale.t("upgrade_title")
	for i in range(mini(_current_items.size(), cards.size())):
		var item: Dictionary = _current_items[i]
		cards[i].text = "%s\n\n%s" % [Locale.t(str(item["title_key"])), Locale.t(str(item["desc_key"]))]


func _on_card_pressed(index: int) -> void:
	if not visible or index >= _current_items.size():
		return
	var chosen_id := str(_current_items[index]["id"])
	visible = false
	for action: StringName in _UNPAUSE_RELEASE_ACTIONS:
		Input.action_release(action)
	get_tree().paused = false
	upgrade_chosen.emit(chosen_id)
