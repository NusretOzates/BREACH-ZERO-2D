extends VBoxContainer
## Boss yenildiğinde çıkan 3 rastgele ödül kartı ekranı.

signal upgrade_chosen(upgrade_id: String)

const UPGRADES: Array[Dictionary] = [
	{"id": "piercing", "title_key": "upg_piercing_title", "desc_key": "upg_piercing_desc"},
	{"id": "ricochet", "title_key": "upg_ricochet_title", "desc_key": "upg_ricochet_desc"},
	{"id": "dash_nova", "title_key": "upg_dash_nova_title", "desc_key": "upg_dash_nova_desc"},
	{"id": "rocket_core", "title_key": "upg_rocket_core_title", "desc_key": "upg_rocket_core_desc"},
	{"id": "overclock", "title_key": "upg_overclock_title", "desc_key": "upg_overclock_desc"},
	{"id": "nano_repair", "title_key": "upg_nano_repair_title", "desc_key": "upg_nano_repair_desc"},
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


func show_choices(excluded: Array[String]) -> void:
	var pool := UPGRADES.filter(func(item: Dictionary) -> bool: return item["id"] not in excluded)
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
	cards[0].grab_focus()


func _on_language_changed(_lang: String) -> void:
	_apply_localization()


func _apply_localization() -> void:
	title_label.text = Locale.t("upgrade_title")
	for i in range(mini(_current_items.size(), cards.size())):
		var item: Dictionary = _current_items[i]
		cards[i].text = "%s\n\n%s" % [Locale.t(item["title_key"]), Locale.t(item["desc_key"])]


func _on_card_pressed(index: int) -> void:
	if not visible or index >= _current_items.size():
		return
	visible = false
	get_tree().paused = false
	upgrade_chosen.emit(_current_items[index]["id"])
