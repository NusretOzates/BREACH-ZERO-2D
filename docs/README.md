# BREACH ZERO — Türkçe Rehber

> **Kısa Özet:** **Godot 4.8** (GDScript, GL Compatibility) ile geliştirilmiş 2D uzay çatışması ve yandan görünümlü savaş gemisi baskını (boarding) oyunu. Ayrıntılı İngilizce teknik dokümantasyon için: [Architecture](ARCHITECTURE.md) · [Gameplay Systems](GAMEPLAY-SYSTEMS.md) · [Development & Testing](DEVELOPMENT.md) · [Asset Sources](ASSET-SOURCES.md).

---

## Oyun Döngüsü

```mermaid
flowchart LR
    Basla["Açılış Ekranı"] --> Uzay["Uzay Dalgaları"]
    Uzay -->|"Skor Eşiği"| Alarm["Boss Alarmı + İntro Video"]
    Alarm --> Boss["Boss Savaşı (Faz 1 / Faz 2)"]
    Boss -->|"Gemi Devre Dışı"| Kenet["Yanaşma Geçişi"]
    Kenet --> Baskin["Gemi Baskını (2304px Güverte)"]
    Baskin -->|"Güverte Temiz"| Odul["Enkaz Patlaması + Kart Seçimi"]
    Odul -->|"Gemi Evrimi + Yeni Sektör"| Uzay
    Baskin -->|"Can = 0"| Bitti["Oyun Bitti"]
    Uzay -->|"Can = 0"| Bitti
```

---

## Projeyi Çalıştırma

1. **Godot 4.8** (Standart GDScript sürümü) ile kök dizindeki [project.godot](../project.godot) dosyasını aç.
2. İlk açılışta Godot'un varlıkları içe aktarmasını bekle, ardından **F5** ile [scenes/main.tscn](../scenes/main.tscn) sahnesini başlat.
3. **PRESS TO START / BAŞLAMAK İÇİN BAS** düğmesine tıkla (veya **Enter** / Gamepad **A**). **PLAY AGAIN / TEKRAR OYNA** yeni koşuyu doğrudan başlatır.

---

## Kontroller

| Eylem | Uzay Çatışması | Gemi Baskını |
|---|---|---|
| **Hareket** | `WASD` / Oklar / Sol Analog / D-Pad / Sol Dokunmatik Joystick | `A` / `D` / Sol-Sağ Ok / Sol Analog / D-Pad / Sol Joystick |
| **Nişan & Saldırı** | Fare + Sol Tık basılı, Sağ Analog (otomatik ateş) / `RT` / `RB`, Mobilde otomatik nişan + Sağ Joystick | Sol Tık / `J` / Gamepad `X` / `RB` / Dokunmatik `KILIÇ` (3'lü kombo) |
| **Atılma / Kaçınma** | `Space` / `LT` / `LB` / `A` / `DASH` (yön yoksa nişan yönüne) | `Ctrl` / `B` / `LB` / `DODGE` (kombo iptali + CRIT penceresi) |
| **Zıplama** | — | `Space` / `W` / Yukarı Ok / `A` / `ZIPLA` (bırakınca kısa zıplama) |
| **Platformdan İnme** | — | `S` / Aşağı / Joystick Aşağı basılıyken Zıpla |
| **Duraklatma** | `Esc` / Gamepad `Start` / Dokunmatik `II` (`B` devam ettirir) | `Esc` / Gamepad `Start` / Dokunmatik `II` (`B` devam ettirir) |
| **Boss İntro Geçme** | `Space` / `Enter` / `Esc` / Sol Tık / Dokun / `A` / `B` / `Start` (0.45 sn sonra) | — |
| **Tam Ekran / Mobil Önizleme** | `F11` (`Alt+Enter`) / `F9` | `F11` (`Alt+Enter`) / `F9` |

- **Duraklatma Menüsü:** Dil (`EN / TR`), **Müzik** (`Music` bus) ve **Ses Efekti** (`SFX` + `UI` bus) açma/kapama ayarları `user://settings.cfg` içine, en iyi skor `user://save.cfg` içine kaydedilir.
- **Mobil Yatay Kilit:** Dokunmatik modda ekran dikey çevrilince yıldızlı yönlendirme ekranı açılır ve oyun durur; yataya dönünce önceki duraklatma durumu korunur. Klavye veya Gamepad kullanıldığında (`F9` zorlaması yoksa) dokunmatik katman otomatik gizlenir.

---

## İlerleme, Boss'lar ve Güverteler

### Gemi Evrim Kademeleri (`SHIP_TIERS` — [scripts/player.gd](../scripts/player.gd))

İlk 5 başarılı baskının ardından ödül kartı seçildiğinde gemi bir üst kademeye evrilir (Kademe 5 / `Tier6` son kademedir):

| Kademe | Silah & Özel Sistemler | Hasar | Hız Bonusu | Atış / Dash CD |
|---:|---|---:|---:|---:|
| **0** | Tekli mavi lazer | `1` | `+0` | `1.00x / 1.00x` |
| **1** | İkiz paralel lazer (`±7.0 px`) | `2 × 1` | `+15` | `0.96x / 0.95x` |
| **2** | İkiz aşırı yüklü amber plazma (`±7.5 px`) | `2 × 2` | `+30` | `0.94x / 0.88x` |
| **3** | İkiz plazma + **Otonom Kanat Dronu** (`0.90 sn`) | `2 × 2` | `+48` | `0.90x / 0.78x` |
| **4** | İkiz magenta plazma (`±8.0 px`) + Hızlı Dron (`0.80 sn`) + **EMP Dalgası** (`3.2 sn`, `r=235`, `1` hasar) | `2 × 2` | `+65` | `0.86x / 0.70x` |
| **5** | **Apex Overdrive:** 3'lü yelpaze (`-10°/0°/+10°`) + Dron (`0.65 sn`) + Güçlü EMP (`2.8 sn`, `r=270`, `2` hasar) | `3 × 2` | `+85` | `0.82x / 0.62x` |

### Boss Sırası ve Faz 2 (`<= %50 Can`)

Her tamamlanan 5 boss döngüsünde boss canına taban canın **`+%50`**'si eklenir. İlk 4 boss yenildikçe küçük **Mini-Boss** versiyonları uzay dalgalarına katılır (**Apex Overlord** hariç).

| Boss | Yayın Eşiği | Hızlı Debug Eşiği | Taban HP | Ödül | İmza Yetenekler & Faz 2 (`<= %50 HP`) | Güverte (2304px) |
|---|---:|---:|---:|---:|---|---|
| **The Sentinel** | `85` | `20` | `70` | `25` | 3'lü yelpaze + tarayan kırmızı lazer; Faz 2'de 4/5'li öngörülü yelpaze | 5 Asker (2.5D önplan sütunu) |
| **Crimson Charger** | `145` | `35` | `140` | `40` | Kırmızı nişan çizgisi + 2'li (Faz 2'de 3'lü) atılma ve yan kıvılcım mermileri | 5 Asker + 1 Elit |
| **Hive Carrier** | `200` | `50` | `220` | `55` | Yan dron çağırma + kaydırılmış çift 10'lu halka; Faz 2'de 3'lü öngörülü atış | 4 Asker + 2 Elit + 2 Jetpack |
| **Prism Core** | `290` | `65` | `300` | `70` | Yön değiştiren çift (Faz 2'de 4 kollu) spiral + Faz-Işınlanma + 8'li patlama | 4 Asker + 2 Elit + 2 Jetpack |
| **Apex Overlord** | `380` | `80` | `440` | `85` | Faz 1 atılma + 5'li yelpaze; Faz 2'de 3 modlu döngü (Işınlanma+Çift Lazer → 3'lü Girdap+Dron → 3'lü Atılma+Nova) | 4 Asker + 3 Elit + 2 Jetpack |
| **Loop 2+** | `430` | `85` | `Taban × (1 + 0.5×Loop)` | Aynı | Aynı + artan can ve dalga yoğunluğu | `+next_boss_index × 2` HP |

*(Varsayılan `debug_fast_bosses = false`; debug derlemelerde bu ayar `true` yapılırsa hızlı eşikler kullanılır.)*

### Kalıcı Ödül Kartları ve Uzay Kutuları

| Kart | Etki |
|---|---|
| **Piercing Shots (Delici Atış)** | Normal mermiler `+1` ek düşmandan geçer. |
| **Ricochet (Seken Mermi)** | Normal mermiler yakındaki `+1` ek düşmana seker. |
| **Dash Nova** | Uzayda dash başlarken `125 px` yarıçapta `2` hasarlı şok dalgası yayar (1 kez). |
| **Rocket Core (Roket Çekirdeği)** | Salvo başına roket ihtimalini `+%20` artırır (üst sınır `%80`). |
| **Overclock (Hız Aşırtma)** | En fazla **3 kez** seçilebilir: her kademede **+%12** atış hızı ve **+%10** mermi hızı (üst sınır `1.45x`). |
| **Nano Repair (Nano Onarım)** | Hemen `+2` Can ve sonrasında her `20` düşman öldürmede `+1` Can (1 kez). |

- **Geçici Kutular (5 sn arayla doğar):** **Sağlık** (`+1` Can), **Rapid Fire** (`3 sn`, `0.68x` atış süresi, `1.35x` mermi hızı), **Rockets** (`3 sn`, tüm mermiler `3` alan hasarlı roket olur).
- **Gemi Baskını Mekaniği:** 3 vuruşluk kılıç kombosu (`2 / 2 / 4` hasar), **Dodge-Cancel**, **Arka Vuruş (Backstab)** veya dodge sonrası `0.72 sn` **Dodge Counter CRIT** (`+2` bonus hasar + hit-stop), Elit **Poise/Hyper-Armor** ve havada süzülen **Jetpack** nişancıları.

---

## Kod Haritası

| Dosyalar | Sorumluluk |
|---|---|
| [main.tscn](../scenes/main.tscn), [main.gd](../scripts/main.gd), [camera_2d.gd](../scenes/camera_2d.gd) | Ana akış, dalgalar, skor/kayıt, boss & baskın geçişleri, HUD, ses bus'ları, WebGL shader ısınması, travma kamera sarsıntısı |
| [player.tscn](../scenes/player.tscn), [player.gd](../scripts/player.gd), [bullet.gd](../scripts/bullet.gd), [rocket.gd](../scripts/rocket.gd), [pickup.gd](../scripts/pickup.gd) | Uzay gemisi, 6 evrim kademesi, kanat dronu, EMP, delme/sekme mermiler, roketler, kutular ve kartlar |
| [enemy.gd](../scripts/enemy.gd), [mini_boss_enemy.gd](../scripts/mini_boss_enemy.gd), [boss.gd](../scripts/boss.gd), [enemy_bullet.gd](../scripts/enemy_bullet.gd), [boss_defeat_effects.gd](../scripts/boss_defeat_effects.gd), [explosion.gd](../scripts/explosion.gd) | Dron/Tank/Mini-Boss düşmanları, 5 boss yapay zekâsı ve Faz 2, enkaz patlaması ve efektler |
| [boarding_arena.gd](../scripts/boarding_arena.gd) (+ 5 `boarding_*.tscn`), [boarding_player.gd](../scripts/boarding_player.gd), [boarding_enemy.gd](../scripts/boarding_enemy.gd) | 2 bölmeli (2304px) güverteler, 2.5D derinlik/ışık yönetimi, kılıç kombosu/CRIT, Asker/Elit/Jetpack yapay zekâsı |
| [pause_menu.gd](../scripts/pause_menu.gd), [upgrade_panel.gd](../scripts/upgrade_panel.gd), [boss_intro_overlay.gd](../scripts/boss_intro_overlay.gd), [locale_manager.gd](../scripts/locale_manager.gd), [touch_controls.gd](../scripts/touch_controls.gd) | Duraklatma, kart seçimi, 16:9 `.ogv` intro oynatıcı, EN/TR yerelleştirme ve mobil dokunmatik kontroller |
| [serve_web.py](../scripts/serve_web.py), [regressions.gd](../tests/regressions.gd) | Yerel COOP/COEP Web sunucusu ve başsız (headless) otomatik regresyon testi |

---

## Otomatik Regresyon Testi ve Web Önizleme

Regresyon testi ayarları geçici bir `APPDATA` dizinine (`first-shooter-test-*` ön eki zorunludur) yazar ve tamamlandığında eski `APPDATA` değerini geri yükler:

```powershell
$gameTestAppData = $env:APPDATA
$env:APPDATA = Join-Path ([System.IO.Path]::GetTempPath()) ("first-shooter-test-" + [guid]::NewGuid())
try {
    godot --headless --path . res://tests/regressions.tscn
} finally {
    $env:APPDATA = $gameTestAppData
}
```

Web derlemesini (`build/web/`) yerel olarak test etmek için:

```powershell
python scripts/serve_web.py
# Ağ üzerinden mobil HTTPS testi için:
python scripts/serve_web.py 8080 cert.pem key.pem --host 0.0.0.0
```

Tüm müzik, ses efekti, sprite, shader ve video kaynakları için: [docs/ASSET-SOURCES.md](ASSET-SOURCES.md).
