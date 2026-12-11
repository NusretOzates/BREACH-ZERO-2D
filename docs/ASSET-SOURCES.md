# Varlık kaynakları

## Müzik

Dört parça OpenGameArt'tan indirildi. Kaynak sayfalarında hepsi **CC0** olarak yayımlanıyor. Parça sahiplerini ve kullanılan sürümleri burada kaydediyoruz.

| Oyun içindeki kullanım | Parça ve sahibi | Projedeki dosya | Kaynak |
|---|---|---|---|
| Açılış ve Game Over | Space Adventure — MintoDog | [space_adventure_bpm140.ogg](../assets/music/space_adventure_bpm140.ogg) | [OpenGameArt](https://opengameart.org/content/space-adventure) |
| Erken oyun ve ilk boss zaferinden sonra | Brute Force — vitalezzz | [brute_force_loop.mp3](../assets/music/brute_force_loop.mp3) | [OpenGameArt](https://opengameart.org/content/brute-force) |
| Boss arenaya girdikten zafer anına kadar | Empacotatron — Fupi | [empacotatron_loop.ogg](../assets/music/empacotatron_loop.ogg) | [OpenGameArt](https://opengameart.org/content/empacotatron) |
| İkinci boss zaferinden sonra, boss savaşları arasında | Fast fight / battle music — Ville Nousiainen, döngü düzenlemesi XCVG | [fight_looped.wav](../assets/music/fight_looped.wav) | [Döngü sürümü](https://opengameart.org/content/fast-fight-battle-music-looped) · [Orijinal](https://opengameart.org/content/fast-fight-battle-music) |
| Boss 1–4 gemi içi baskın (Boarding) savaşları | NES Shooter Music (5 Tracks, 3 Jingles) | [boarding_action.ogg](../assets/music/boarding_action.ogg) | [OpenGameArt (CC0)](https://opengameart.org/content/nes-shooter-music-5-tracks-3-jingles) |
| Sektör 5 (Apex Overlord alanı), son boss savaşı ve taht odası baskını | Battle Theme A — cynicmusic | [final_boss_battle.mp3](../assets/music/final_boss_battle.mp3) | [OpenGameArt (CC0)](https://opengameart.org/content/battle-theme-a) |
| Loop 2+ uzay dalgaları | Boss Battle Theme — newwby | [loop_space_theme.ogg](../assets/music/loop_space_theme.ogg) | [OpenGameArt (CC0)](https://opengameart.org/content/boss-battle-theme) |

[main.gd](../scripts/main.gd) parça değişimlerini tek bir `MusicPlayer` üzerinden yapıyor. Boss alarmı ayrı bir node'da çalıyor. Boss parçası alarm bittiğinde, normal oyun parçası da boss yenildiğinde devreye giriyor. Müzik **−3 dB** ve seçim ekranında duraklama olsa da çalmaya devam ediyor. Yeni parça eklerken Godot'un **Import** panelinde döngüyü aç ve ana scriptte uygun müzik sabitini değiştir.

`assets/music/bgm.wav` önceki arka plan parçası. Bu proje için yapay zekâ yardımıyla yazılan ses sentezi koduyla üretildi. Dosya projede duruyor ve güncel oyun akışında kullanılmıyor.

## Ses Efektleri (CC0 & Özel)

Boss alarmı, normal lazer atışı ve roket çıkış sesi OpenGameArt üzerindeki **CC0** bilim-kurgu paketlerinden seçilip **44,1 kHz, 16 bit, mono WAV** olarak uyarlandı:

| Dosya | Kaynak ve lisans |
|---|---|
| [boss_alarm.wav](../assets/sfx/boss_alarm.wav) | **Sirens and Alarm Noise (`siren.mp3`)** — aquinn ([OpenGameArt, CC0](https://opengameart.org/content/sirens-and-alarm-noise)), Boss 1–4 alarmı (3,4 sn) |
| [final_boss_alarm.wav](../assets/sfx/final_boss_alarm.wav) | **Sirens and Alarm Noise (`siren.mp3`, 22. sn bölümü)** — aquinn ([OpenGameArt, CC0](https://opengameart.org/content/sirens-and-alarm-noise)), Apex Overlord son boss sireni (3,5 sn) |
| [shoot.wav](../assets/sfx/shoot.wav) | **512 Sound Effects (`sfx_wpn_laser10.wav`)** — Juhani Junkala ([OpenGameArt, CC0](https://opengameart.org/content/512-sound-effects-8-bit-style)) |
| [rocket_shot.wav](../assets/sfx/rocket_shot.wav) | **512 Sound Effects (`sfx_wpn_missilelaunch.wav`)** — Juhani Junkala ([OpenGameArt, CC0](https://opengameart.org/content/512-sound-effects-8-bit-style)) |
| [enemy_shoot.wav](../assets/sfx/enemy_shoot.wav) | **512 Sound Effects (`sfx_wpn_laser1.wav`)** — Juhani Junkala ([OpenGameArt, CC0](https://opengameart.org/content/512-sound-effects-8-bit-style)) |
| [ship_upgrade.wav](../assets/sfx/ship_upgrade.wav) | **512 Sound Effects (`sfx_sounds_powerup16.wav`)** — Juhani Junkala ([OpenGameArt, CC0](https://opengameart.org/content/512-sound-effects-8-bit-style)), gemi tier evrimi sesi |

`explosion.wav`, `hit.wav`, `pickup.wav` ve boarding kılıç/zıplama/dodge efektleri proje içi DSP sentezi ile üretilmiştir.

## Görseller

Gemi ve boss şekilleri ilgili Godot sahnelerinde `Polygon2D` node'ları olarak tanımlı. Patlamalarda [explosion.tscn](../scenes/explosion.tscn) içindeki `CPUParticles2D` kullanılıyor. [cyber_grid.gdshader](../assets/shaders/cyber_grid.gdshader) arka planı çiziyor. Shader, kenar karartması, kare ızgara ve farklı hızlarda kayan iki yıldız katmanı üretiyor.
