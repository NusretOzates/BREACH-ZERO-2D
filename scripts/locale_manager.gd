extends Node
## Global localization manager (Autoload: Locale).
## Supports switching between English ("en") and Turkish ("tr") at runtime
## and persists the selected language to user://settings.cfg.

signal language_changed(lang: String)

const SETTINGS_PATH := "user://settings.cfg"
const SUPPORTED_LANGUAGES: Array[String] = ["en", "tr"]

const TRANSLATIONS: Dictionary = {
	"en": {
		"game_title": "FIRST SHOOTER GAME",
		"press_to_start": "PRESS TO START",
		"lang_button": "LANGUAGE: ENGLISH",
		"score": "SCORE: %d",
		"best_score": "BEST: %d",
		"new_best": "NEW BEST: %d!",
		"hp": "HP: %d",
		"hp_fraction": "HP: %d / %d",
		"game_over": "GAME OVER",
		"play_again": "PLAY AGAIN",
		"paused": "PAUSED",
		"resume": "RESUME",
		"exit_game": "EXIT GAME",
		"warning_boss": "WARNING: BOSS INCOMING!",
		"upgrade_title": "BOSS DEFEATED! CHOOSE AN UPGRADE",
		"skip_intro": "[SPACE / ESC] SKIP",
		"skip_intro_touch": "TAP TO SKIP",
		"deck_title": "HOSTILE VESSEL",
		"deck_suffix": "DECK 01",
		"deck_01_sub": "ARMORED HANGAR",
		"deck_02_sub": "THRUSTER ENGINE BAY",
		"deck_03_sub": "BIO-MECHANICAL DRONE BAY",
		"deck_04_sub": "CRYSTALLINE REACTOR",
		"deck_05_sub": "OBSIDIAN THRONE BRIDGE",
		"boarding_breach": "HULL BREACHED! BOARDING %s...",
		"hostiles_left": "HOSTILES: %d",
		"deck_cleared": "DECK CLEARED!",
		"boarding_failed": "BOARDING FAILED",
		"boarding_controls": "A/D: Move   |   Space / W: Jump   |   S + Space: Drop Down   |   Ctrl: Dodge   |   LMB / J: Slash",
		"boarding_controls_touch": "Stick: Move   |   Down + Jump: Drop Down   |   Right: Slash / Jump / Dodge",
		"touch_move": "MOVE",
		"touch_aim_auto": "AIM (AUTO)",
		"touch_dash": "DASH",
		"touch_slash": "SLASH",
		"touch_jump": "JUMP",
		"touch_dodge": "DODGE",
		"upg_piercing_title": "PIERCING SHOTS",
		"upg_piercing_desc": "Bullets pass through\n+1 extra enemy",
		"upg_ricochet_title": "RICOCHET",
		"upg_ricochet_desc": "Bullets bounce to\n+1 nearby enemy",
		"upg_dash_nova_title": "DASH NOVA",
		"upg_dash_nova_desc": "Dashing triggers a\ndamaging shockwave",
		"upg_rocket_core_title": "ROCKET CORE",
		"upg_rocket_core_desc": "+20% chance to fire\nexplosive Rockets",
		"upg_overclock_title": "OVERCLOCK",
		"upg_overclock_desc": "+20% fire rate &\n+15% bullet speed",
		"upg_nano_repair_title": "NANO REPAIR",
		"upg_nano_repair_desc": "+2 HP now & +1 HP\nevery 20 kills",
	},
	"tr": {
		"game_title": "FIRST SHOOTER GAME",
		"press_to_start": "BAŞLAMAK İÇİN BAS",
		"lang_button": "DİL: TÜRKÇE",
		"score": "SKOR: %d",
		"best_score": "EN İYİ: %d",
		"new_best": "YENİ REKOR: %d!",
		"hp": "CAN: %d",
		"hp_fraction": "CAN: %d / %d",
		"game_over": "OYUN BİTTİ",
		"play_again": "TEKRAR OYNA",
		"paused": "DURAKLATILDI",
		"resume": "DEVAM ET",
		"exit_game": "OYUNDAN ÇIK",
		"warning_boss": "UYARI: BOSS GELİYOR!",
		"upgrade_title": "BOSS YENİLDİ! YÜKSELTME SEÇ",
		"skip_intro": "[SPACE / ESC] GEÇ",
		"skip_intro_touch": "GEÇMEK İÇİN DOKUN",
		"deck_title": "DÜŞMAN GEMİSİ",
		"deck_suffix": "GÜVERTE 01",
		"deck_01_sub": "ZIRHLI HANGAR",
		"deck_02_sub": "İTİCİ MOTOR DAİRESİ",
		"deck_03_sub": "BİYOMEKANİK DRON KOVANI",
		"deck_04_sub": "KRİSTAL REAKTÖR ODASI",
		"deck_05_sub": "OBSİDYEN TAHT KÖPRÜSÜ",
		"boarding_breach": "GÖVDE DELİNDİ! %s GEMİSİNE SIZILIYOR...",
		"hostiles_left": "DÜŞMAN: %d",
		"deck_cleared": "GÜVERTE TEMİZLENDİ!",
		"boarding_failed": "BASKIN BAŞARISIZ",
		"boarding_controls": "A/D: Hareket   |   Space / W: Zıpla   |   S + Space: Platformdan İn   |   Ctrl: Dodge   |   Sol Tık / J: Kılıç",
		"boarding_controls_touch": "Joystick: Hareket   |   Aşağı + Zıpla: İn   |   Sağ: Kılıç / Zıpla / Dodge",
		"touch_move": "HAREKET",
		"touch_aim_auto": "NİŞAN (OTO)",
		"touch_dash": "DASH",
		"touch_slash": "KILIÇ",
		"touch_jump": "ZIPLA",
		"touch_dodge": "DODGE",
		"upg_piercing_title": "DELİCİ ATIŞ",
		"upg_piercing_desc": "Mermiler +1 fazladan\ndüşmanın içinden geçer",
		"upg_ricochet_title": "SEKEN MERMİ",
		"upg_ricochet_desc": "Mermiler yakındaki\n+1 düşmana seker",
		"upg_dash_nova_title": "DASH NOVA",
		"upg_dash_nova_desc": "Dash attığında yakına\nşok dalgası yayar",
		"upg_rocket_core_title": "ROKET ÇEKİRDEĞİ",
		"upg_rocket_core_desc": "Patlayıcı roket atma\nihtimali +%20 artar",
		"upg_overclock_title": "HIZ AŞIRTMA",
		"upg_overclock_desc": "Atış hızı +%20 &\nmermi hızı +%15",
		"upg_nano_repair_title": "NANO ONARIM",
		"upg_nano_repair_desc": "Hemen +2 CAN & her\n20 öldürmede +1 CAN",
	},
}

var current_lang: String = "en"


func _ready() -> void:
	_load_language()


func t(key: String) -> String:
	var table: Dictionary = TRANSLATIONS.get(current_lang, TRANSLATIONS["en"])
	if table.has(key):
		return table[key]
	return TRANSLATIONS["en"].get(key, key)


func set_language(lang: String) -> void:
	if lang not in SUPPORTED_LANGUAGES or lang == current_lang:
		return
	current_lang = lang
	_save_language()
	language_changed.emit(current_lang)


func toggle_language() -> void:
	var next_index := (SUPPORTED_LANGUAGES.find(current_lang) + 1) % SUPPORTED_LANGUAGES.size()
	set_language(SUPPORTED_LANGUAGES[next_index])


func _load_language() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var saved := str(cfg.get_value("general", "language", "en"))
		if saved in SUPPORTED_LANGUAGES:
			current_lang = saved


func _save_language() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("general", "language", current_lang)
	cfg.save(SETTINGS_PATH)
