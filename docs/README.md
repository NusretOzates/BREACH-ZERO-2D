# First Shooter Game

Fareyle nişan alınan, klavyeyle hareket edilen 2D uzay shooter. Düşmanları temizledikçe gemi güçlenir. Belirli skor eşiklerinde boss gelir ve zaferde üç karttan bir kalıcı yükseltme seçersin.

## Projeyi çalıştırma

1. Godot **4.7.2** ile proje kökündeki [project.godot](../project.godot) dosyasını aç. Proje GDScript ve GL Compatibility kullanıyor.
2. İlk açılışta Godot'un ses dosyalarını içe aktarmasını bekle. **F5** ile [ana sahneyi](../scenes/main.tscn) çalıştır.
3. **Press to Start** düğmesine tıkla veya düğme odaktayken **Enter**'a bas. Açılış ekranında oyun bekler. **Play Again** yeni koşuyu doğrudan başlatır.

| Kontrol | Tuş |
|---|---|
| Hareket | WASD veya ok tuşları |
| Nişan | Fare |
| Ateş | Sol fare tuşu, basılı tutulabilir |
| Dash | Space. Hareket girdisi yoksa geminin baktığı yöne gider. |
| Duraklat / devam et | Esc |
| Pencere / tam ekran | Oyun içinde F11 |

Oyun çalışırken Python veya ek bir eklenti gerekmiyor. Godot kaynak dosyalarından kendi `.godot/` önbelleğini oluşturur. Projeyi taşırken `.tscn`, `.gd`, varlıklar ve döngü ayarlarını tutan `.import` dosyalarını birlikte taşı.

## İlerleme ve boss'lar

Gemi **25 puanda bir** kademe atlar ve altıncı kademede kalır. Kademeler tekli atış, ikiz paralel atış ve üç, dört veya beş mermilik yelpazeler kullanır. Hareket hızı, atış bekleme süresi ve dash bekleme süresi de kademeye göre değişebilir. Hepsi `player.gd` içindeki `SHIP_TIERS` tablosunda.

| İlk karşılaşma skoru | Boss | İlk döngü HP | Davranış |
|---:|---|---:|---|
| 100 | The Sentinel | 180 | Yaklaşırken üçlü yelpaze atışı |
| 250 | Crimson Charger | 280 | Kırmızı nişan çizgisi, dash ve ardından kısa sersemleme |
| 450 | Hive Carrier | 360 | Dron çağırma ve halka şeklinde atış |
| 700 | Prism Core | 420 | Dönen çift spiral |
| 1000 | Apex Overlord | 560 | İlk fazda yelpaze ve dash, %50 canın altında spiral ve dronlar |

Sonraki karşılaşma eşikleri **1350, 1700, 2050…** diye 350 puan arayla ilerler. Beşli sıra tekrar eder. Her tamamlanan beşli, sonraki döngünün boss canına taban değerin %50'sini ekler.

Skor eşiğine gelince normal düşman doğuşu durur ve beş saniyelik alarm boyunca uyarı gösterilir. Sonra boss ve üstteki can barı görünür. Boss ölünce gövdesinin kopyası üzerinde üç küçük patlama ve bir final patlaması oynar. Efekt **1,5 saniyede** biter. Can barı kapanır ve **0,5 saniye** sonra oyun durup ödül kartlarını açar. Kart seçilince oyun devam eder.

| Kart | Etki |
|---|---|
| Piercing Shots | Normal mermi bir ek düşmandan geçebilir. |
| Ricochet | Normal mermi bir ek düşmana sekebilir. |
| Dash Nova | Dash başladığında yakındaki düşmanlara hasar veren şok dalgası. |
| Rocket Core | Her seçişte salvo başına roket ihtimali 20 yüzde puan artar, üst sınır %80. |
| Overclock | Her seçişte atış hızı %20, mermi hızı %15 artar. |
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

## Tasarım kararları ve kontrol

- Boss canlarını artırdık çünkü ilk denemede dört namlulu gemi Sentinel'i ilk saldırısından önce eritebiliyordu. Boss canı `BOSS_BASE_HP`, geliş zamanları `BOSS_THRESHOLDS` üzerinden ayarlanır.
- Tekli atış ve yelpaze aynı çıkış noktasından ateş eder. Yelpazede yön değişir. İkiz atışta yön aynı kalır ve çıkışlar merkezin iki yanına 7'şer birim kayar.
- Yeni oynanış değişikliğinde önce **Press to Start → ilk dalga → boss alarmı → boss zaferi → kart seçimi → Game Over → Play Again** akışını kontrol et. Müzik değişikliği yaptıysan ikinci boss zaferini ve sonraki boss'a geçişi de dene.
- Önceki geliştirmede Godot'u headless çalıştırarak kademe ve atış desenlerini, cooldown hesaplarını, boss uyarısı ve zafer animasyonunun zamanlamasını, ödül ekranını ve müzik geçişlerini kontrol ettik. Geçici kontrol scriptleri proje dosyalarına eklenmedi.

Parça adları, lisanslar ve ses efektlerinin yapımı [Varlık kaynakları](ASSET-SOURCES.md) dosyasında.
