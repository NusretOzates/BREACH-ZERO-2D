# First Shooter Game

2D uzay çatışması ve yandan görünümlü gemi baskını oyunu. Belirli skor eşiklerinde boss gelir. Boss gemisinin güvertesini temizlediğinde en fazla üç kart arasından bir kalıcı yükseltme seçersin.

## Projeyi çalıştırma

1. Godot **4.7.2** ile proje kökündeki [project.godot](../project.godot) dosyasını aç. Proje GDScript ve GL Compatibility kullanıyor.
2. İlk açılışta Godot'un ses dosyalarını içe aktarmasını bekle. **F5** ile [ana sahneyi](../scenes/main.tscn) çalıştır.
3. **Press to Start** düğmesine tıkla veya düğme odaktayken **Enter**'a bas. Açılış ekranında oyun bekler. **Play Again** yeni koşuyu doğrudan başlatır.

| Kontrol | Uzay | Gemi baskını |
|---|---|---|
| Hareket | WASD veya ok tuşları | A/D veya sol/sağ ok |
| Saldırı | Fareyle nişan al, sol tuşu basılı tutarak ateş et | Sol fare tuşu veya J ile kılıç saldırısı |
| Atılma / kaçınma | Boşluk. Hareket girdisi yoksa gemi baktığı yöne atılır. | Ctrl |
| Zıplama | | Boşluk, W veya yukarı ok |
| Platformdan inme | | Aşağı yönü basılı tutarak zıpla |

**Esc** oyunu duraklatır veya sürdürür. **F11** pencere ve tam ekran arasında geçiş yapar. Dokunmatik ekranda sol joystick hareketi sağlar. Uzayda gemi varsayılan olarak en yakın düşmana nişan alıp ateş eder. Sağ joystick ile nişanı elle yönlendirebilirsin. Gemi baskınında sağdaki düğmeler kılıç, zıplama ve kaçınma içindir.

Telefonda oyunu yatay tut. Ekranı dikey çevirdiğinde yıldızlı yönlendirme ekranı açılır ve oyun durur. Yatay konuma dönünce oyun önceki duraklatma durumuna geri gelir. Gemi baskınında hareket ve saldırı düğmeleri alt şeritte yer alır. Joystick'i şeridin sol yarısında dokunduğun yerden kullanabilirsin. Platformdan inmek için joystick'i aşağı çekerken zıpla. Yüksek sıçrayışlarda kamera karakteri yukarı doğru takip eder. Masaüstünde dokunmatik düzeni **F9** ile açıp kapatabilirsin.

Oyun çalışırken Python veya ek bir eklenti gerekmiyor. Godot kaynak dosyalarından kendi `.godot/` önbelleğini oluşturur. Projeyi taşırken `.tscn`, `.gd`, varlıklar ve döngü ayarlarını tutan `.import` dosyalarını birlikte taşı.

## İlerleme ve boss'lar

Gemi ilk beş başarılı baskının ardından, ödül kartını seçtiğinde bir kademe yükselir ve altıncı kademede kalır. Kademeler tekli atış, ikiz paralel atış ve üç, dört veya beş mermilik yelpazeler kullanır. Hareket hızı, atış bekleme süresi ve atılma bekleme süresi de kademeye göre değişir. Değerler `player.gd` içindeki `SHIP_TIERS` tablosunda.

| Boss | Yayın sürümünde gereken ek puan | Hızlı hata ayıklamada gereken ek puan | İlk döngü HP | Boss ödülü | Davranış |
|---|---:|---:|---:|---:|---|
| The Sentinel | 85 | 20 | 70 | 25 | Yaklaşırken üçlü yelpaze atışı |
| Crimson Charger | 145 | 35 | 140 | 40 | Kırmızı nişan çizgisi, atılma ve ardından kısa sersemleme |
| Hive Carrier | 200 | 50 | 220 | 55 | Dron çağırma ve halka şeklinde atış |
| Prism Core | 290 | 65 | 300 | 70 | Dönen çift spiral |
| Apex Overlord | 380 | 80 | 440 | 85 | İlk fazda yelpaze ve atılma, %50 canın altında spiral ve dronlar |

İlk eşik sıfırdan hesaplanır. Sonraki eşikler, baskın tamamlanıp boss ödülü skora eklendikten sonra o anki skora tabloda belirtilen puan eklenerek belirlenir. İlk beşliden sonra boss sırası tekrar eder ve her karşılaşma için **430 ek puan** gerekir. Tamamlanan her döngü, sonraki döngüde boss canına taban değerin %50'sini ekler.

Ana sahnedeki `debug_fast_bosses` ayarı açık olduğunda editörde ve hata ayıklama derlemelerinde hızlı eşikler kullanılır. İlk beşliden sonraki karşılaşmalar bu modda **85 ek puan** ister. Yayın derlemelerinde standart eşikler geçerlidir.

Skor eşiğine gelince normal düşman doğuşu durur ve alarm boyunca uyarı gösterilir. Her boss ilk gelişinde bir tanıtım videosu oynatır. Boss yenilince gemisinin güvertesinde ayrı bir can göstergesiyle yandan görünümlü baskın başlar. Tüm güverte düşmanlarını yenince uzaya dönersin, boss puanı eklenir, enkaz patlar ve ödül kartları açılır. Baskında ölürsen koşu biter. Her beşinci başarılı baskından sonra kart seçiminden önce döngü tamamlama ekranı açılır.

| Kart | Etki |
|---|---|
| Piercing Shots | Normal mermi bir ek düşmandan geçebilir. |
| Ricochet | Normal mermi bir ek düşmana sekebilir. |
| Dash Nova | Dash başladığında yakındaki düşmanlara hasar veren şok dalgası. |
| Rocket Core | Her seçişte salvo başına roket ihtimali 20 yüzde puan artar, üst sınır %80. |
| Overclock | Beş kez seçilebilir. Her seçişte atış hızı %20, mermi hızı %15 artar. Mermi hızı çarpanı 2 ile sınırlıdır. |
| Nano Repair | Hemen +2 HP ve yükseltme etkinken her 20 öldürmede +1 HP. |

Haritadaki sağlık, Rapid Fire ve geçici roket kutuları kartlardan ayrı çalışır. Rocket Core ya da geçici kutu bir salvoluk roketi tetiklediğinde o salvodaki tüm mermiler roket olur.

## Kod haritası

| Dosya | Sorumluluk |
|---|---|
| [main.tscn](../scenes/main.tscn) ve [main.gd](../scripts/main.gd) | Açılış, skor, doğuş zamanlayıcıları, boss sırası, HUD, ödül geçişi, müzik ve yeniden başlatma |
| [player.tscn](../scenes/player.tscn) ve [player.gd](../scripts/player.gd) | Kontroller, gemi kademeleri, atış desenleri, can, dash, kutular ve kart etkileri |
| [boss.tscn](../scenes/boss.tscn) ve [boss.gd](../scripts/boss.gd) | Beş boss görünümü, saldırılar, can sinyali, dronlar ve dash durumları |
| [boss_defeat_effects.tscn](../scenes/boss_defeat_effects.tscn) ve [boss_defeat_effects.gd](../scripts/boss_defeat_effects.gd) | Patlama zamanlaması, gövde kopyası, kamera sarsıntısı ve efekt sesleri |
| [enemy.gd](../scripts/enemy.gd), [bullet.gd](../scripts/bullet.gd), [rocket.gd](../scripts/rocket.gd), [enemy_bullet.gd](../scripts/enemy_bullet.gd) | Takip eden düşmanlar, mermi sekmesi ve delme, roket alan hasarı ve boss mermileri |
| [pickup.gd](../scripts/pickup.gd), [upgrade_panel.gd](../scripts/upgrade_panel.gd), [pause_menu.gd](../scripts/pause_menu.gd) | Geçici güçlendirme kutuları, kart arayüzü ve duraklatma |

`.tscn` dosyaları Godot'taki node ağacını, görselleri ve bağlı varlıkları saklar. `.gd` dosyaları bu node'ların davranışını yönetir. Örneğin boss hasar alınca `hp_changed` sinyali gönderir ve ana sahne HUD'daki can barını günceller.

## Oynanış kontrolleri ve regresyon testi

- Tekli atış ve yelpaze aynı çıkış noktasından ateş eder. Yelpazede yön değişir. İkiz atışta yön aynı kalır ve çıkışlar merkezin iki yanına 7'şer birim kayar.
- Yeni oynanış değişikliğinde **Press to Start → ilk dalga → boss alarmı → boss zaferi → gemi baskını → kart seçimi → Game Over → Play Again** akışını kontrol et.

Godot varlıklarını içe aktardıktan sonra proje kökünden aşağıdaki PowerShell komutlarını çalıştır. `godot` yerine gerekirse Godot konsol çalıştırıcısının yolunu kullan. Test ayarları geçici bir dizine yazar, ardından komut `APPDATA` değerini geri yükler.

Regresyon testi dikey ekrana geçerken oyun durumunun ve dokunmatik girdinin yönetimini, beş güvertedeki dokunmatik kamera konumunu ve Apex güvertesindeki düşman malzemelerini de kontrol eder.

```powershell
$gameTestAppData = $env:APPDATA
$env:APPDATA = Join-Path ([System.IO.Path]::GetTempPath()) ("first-shooter-test-" + [guid]::NewGuid())
try {
    godot --headless --path . res://tests/regressions.tscn
} finally {
    $env:APPDATA = $gameTestAppData
}
```

Parça adları, lisanslar ve ses efektlerinin yapımı [Varlık kaynakları](ASSET-SOURCES.md) dosyasında.
