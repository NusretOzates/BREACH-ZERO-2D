extends Node
## Global localization manager (Autoload: Locale).
## Supports switching between English ("en") and Turkish ("tr") at runtime
## and persists the selected language to user://settings.cfg.

## Emitted whenever the active language changes via [method set_language].
signal language_changed(lang: String)

## Path to the shared user settings file storing `[general] language` alongside audio preferences.
const SETTINGS_PATH := "user://settings.cfg"
## Ordered list of supported ISO language codes cycled by [method toggle_language].
const SUPPORTED_LANGUAGES: Array[String] = ["en", "tr"]

## Key-first translation table (`key -> { lang -> text }`) keeping all locales side-by-side.
const TRANSLATIONS: Dictionary[String, Dictionary] = {
	"game_title": {
		"en": "BREACH ZERO",
		"tr": "BREACH ZERO",
	},
	"press_to_start": {
		"en": "PRESS TO START",
		"tr": "BAŞLAMAK İÇİN BAS",
	},
	"lang_button": {
		"en": "LANGUAGE: ENGLISH",
		"tr": "DİL: TÜRKÇE",
	},
	"score": {
		"en": "SCORE: %d",
		"tr": "SKOR: %d",
	},
	"best_score": {
		"en": "BEST: %d",
		"tr": "EN İYİ: %d",
	},
	"new_best": {
		"en": "NEW BEST: %d!",
		"tr": "YENİ REKOR: %d!",
	},
	"hp": {
		"en": "HP: %d",
		"tr": "CAN: %d",
	},
	"hp_fraction": {
		"en": "HP: %d / %d",
		"tr": "CAN: %d / %d",
	},
	"game_over": {
		"en": "GAME OVER",
		"tr": "OYUN BİTTİ",
	},
	"play_again": {
		"en": "PLAY AGAIN",
		"tr": "TEKRAR OYNA",
	},
	"paused": {
		"en": "PAUSED",
		"tr": "DURAKLATILDI",
	},
	"resume": {
		"en": "RESUME",
		"tr": "DEVAM ET",
	},
	"music_on": {
		"en": "MUSIC: ON",
		"tr": "MÜZİK: AÇIK",
	},
	"music_off": {
		"en": "MUSIC: OFF",
		"tr": "MÜZİK: KAPALI",
	},
	"sfx_on": {
		"en": "SFX: ON",
		"tr": "SES EFEKTİ: AÇIK",
	},
	"sfx_off": {
		"en": "SFX: OFF",
		"tr": "SES EFEKTİ: KAPALI",
	},
	"exit_game": {
		"en": "EXIT GAME",
		"tr": "OYUNDAN ÇIK",
	},
	"warning_boss": {
		"en": "WARNING: BOSS INCOMING!",
		"tr": "UYARI: BOSS GELİYOR!",
	},
	"upgrade_title": {
		"en": "BOSS DEFEATED! CHOOSE AN UPGRADE",
		"tr": "BOSS YENİLDİ! YÜKSELTME SEÇ",
	},
	"loop_victory_title": {
		"en": "CONGRATULATIONS — LOOP %d CLEAR!",
		"tr": "TEBRİKLER — LOOP %d TAMAMLANDI!",
	},
	"loop_victory_body": {
		"en": "You defeated the final boss %s!\nNow you will begin Loop %d without leaving any of your upgrades, ship tier, or score behind.",
		"tr": "Tebrikler, son boss %s düşmanını öldürdünüz!\nŞimdi hiçbir kazancınızı geride bırakmadan Loop %d'e başlayacaksınız.",
	},
	"loop_victory_continue": {
		"en": "CONTINUE TO LOOP %d",
		"tr": "LOOP %d'E DEVAM ET",
	},
	"skip_intro": {
		"en": "[SPACE / ESC] SKIP",
		"tr": "[SPACE / ESC] GEÇ",
	},
	"skip_intro_touch": {
		"en": "TAP TO SKIP",
		"tr": "GEÇMEK İÇİN DOKUN",
	},
	"deck_title": {
		"en": "HOSTILE VESSEL",
		"tr": "DÜŞMAN GEMİSİ",
	},
	"deck_suffix": {
		"en": "DECK 01",
		"tr": "GÜVERTE 01",
	},
	"deck_01_sub": {
		"en": "ARMORED HANGAR",
		"tr": "ZIRHLI HANGAR",
	},
	"deck_02_sub": {
		"en": "THRUSTER ENGINE BAY",
		"tr": "İTİCİ MOTOR DAİRESİ",
	},
	"deck_03_sub": {
		"en": "BIO-MECHANICAL DRONE BAY",
		"tr": "BİYOMEKANİK DRON KOVANI",
	},
	"deck_04_sub": {
		"en": "CRYSTALLINE REACTOR",
		"tr": "KRİSTAL REAKTÖR ODASI",
	},
	"deck_05_sub": {
		"en": "OBSIDIAN THRONE BRIDGE",
		"tr": "OBSİDYEN TAHT KÖPRÜSÜ",
	},
	"boarding_breach": {
		"en": "HULL BREACHED! BOARDING %s...",
		"tr": "GÖVDE DELİNDİ! %s GEMİSİNE SIZILIYOR...",
	},
	"hostiles_left": {
		"en": "HOSTILES: %d",
		"tr": "DÜŞMAN: %d",
	},
	"deck_cleared": {
		"en": "DECK CLEARED!",
		"tr": "GÜVERTE TEMİZLENDİ!",
	},
	"boarding_failed": {
		"en": "BOARDING FAILED",
		"tr": "BASKIN BAŞARISIZ",
	},
	"boarding_controls": {
		"en": "A/D: Move   |   Space / W: Jump   |   S + Space: Drop Down   |   Ctrl: Dodge   |   LMB / J: Slash",
		"tr": "A/D: Hareket   |   Space / W: Zıpla   |   S + Space: Platformdan İn   |   Ctrl: Dodge   |   Sol Tık / J: Kılıç",
	},
	"boarding_controls_touch": {
		"en": "Hold down + jump to drop through platforms",
		"tr": "Platformdan inmek için aşağı basılıyken zıpla",
	},
	"rotate_title": {
		"en": "Turn your device",
		"tr": "Cihazını döndür",
	},
	"rotate_body": {
		"en": "Play in landscape",
		"tr": "Yatay ekranda oyna",
	},
	"touch_move": {
		"en": "MOVE",
		"tr": "HAREKET",
	},
	"touch_aim_auto": {
		"en": "AIM (AUTO)",
		"tr": "NİŞAN (OTO)",
	},
	"touch_dash": {
		"en": "DASH",
		"tr": "DASH",
	},
	"touch_slash": {
		"en": "SLASH",
		"tr": "KILIÇ",
	},
	"touch_jump": {
		"en": "JUMP",
		"tr": "ZIPLA",
	},
	"touch_dodge": {
		"en": "DODGE",
		"tr": "DODGE",
	},
	"upg_piercing_title": {
		"en": "PIERCING SHOTS",
		"tr": "DELİCİ ATIŞ",
	},
	"upg_piercing_desc": {
		"en": "Bullets pass through\n+1 extra enemy",
		"tr": "Mermiler +1 fazladan\ndüşmanın içinden geçer",
	},
	"upg_ricochet_title": {
		"en": "RICOCHET",
		"tr": "SEKEN MERMİ",
	},
	"upg_ricochet_desc": {
		"en": "Bullets bounce to\n+1 nearby enemy",
		"tr": "Mermiler yakındaki\n+1 düşmana seker",
	},
	"upg_dash_nova_title": {
		"en": "DASH NOVA",
		"tr": "DASH NOVA",
	},
	"upg_dash_nova_desc": {
		"en": "Dashing triggers a\ndamaging shockwave",
		"tr": "Dash attığında yakına\nşok dalgası yayar",
	},
	"upg_rocket_core_title": {
		"en": "ROCKET CORE",
		"tr": "ROKET ÇEKİRDEĞİ",
	},
	"upg_rocket_core_desc": {
		"en": "+20% chance to fire\nexplosive Rockets",
		"tr": "Patlayıcı roket atma\nihtimali +%20 artar",
	},
	"upg_overclock_title": {
		"en": "OVERCLOCK",
		"tr": "HIZ AŞIRTMA",
	},
	"upg_overclock_desc": {
		"en": "+12% fire rate &\n+10% bullet speed (Max 3)",
		"tr": "Atış hızı +%12 &\nmermi hızı +%10 (Maks 3)",
	},
	"upg_nano_repair_title": {
		"en": "NANO REPAIR",
		"tr": "NANO ONARIM",
	},
	"upg_nano_repair_desc": {
		"en": "+2 HP now & +1 HP\nevery 20 kills",
		"tr": "Hemen +2 CAN & her\n20 öldürmede +1 CAN",
	},
}

## Currently active locale code (one of [constant SUPPORTED_LANGUAGES]).
var current_lang: String = "en"


func _ready() -> void:
	_load_language()


## Returns the localized string for [param key], falling back to `"en"` and then to [param key] itself.
func t(key: String) -> String:
	var entry: Dictionary = TRANSLATIONS.get(key, {})
	if entry.has(current_lang):
		return str(entry[current_lang])
	return str(entry.get("en", key))


## Switches the active language to [param lang], persists it to [constant SETTINGS_PATH], and emits [signal language_changed].
func set_language(lang: String) -> void:
	if lang not in SUPPORTED_LANGUAGES or lang == current_lang:
		return
	current_lang = lang
	_save_language()
	language_changed.emit(current_lang)


## Advances to the next locale in [constant SUPPORTED_LANGUAGES] and persists the change.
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
	cfg.load(SETTINGS_PATH)
	cfg.set_value("general", "language", current_lang)
	var err := cfg.save(SETTINGS_PATH)
	if err != OK:
		push_warning("Locale: failed to save language setting to %s (err %d)" % [SETTINGS_PATH, err])
