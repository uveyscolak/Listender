# Listender

Wispr Flow'un tamamen yerel Türkçe dikte klonu. macOS menü çubuğunda yaşar.
Varsayılan sağ Option (⌥), menüden Kayıt tuşu bölümünden değiştirilebilir
(sol/sağ Control, Option, Command, Shift). Seçili tuşa basılı tut, konuş,
bırak — söylediğin metin aktif uygulamanın imlecine yazılır. **Ses
bilgisayardan hiç çıkmaz**, internet gerekmez.

Native Swift uygulaması. Whisper large-v3-turbo modelini WhisperKit üzerinden
Apple Silicon'ın Neural Engine'inde koşturur.

## Gereksinimler

- macOS 14 (Sonoma) veya üzeri
- Apple Silicon önerilir (Intel'de model CPU'da koşar, dikte yavaşlar)
- Xcode gerekmez; kurulum script'i Command Line Tools'u gerekirse kendi kurar

## Kurulum

Terminal'i açın, şunu yapıştırıp Enter'a basın, birkaç dakika bekleyin:

```bash
curl -fsSL https://raw.githubusercontent.com/uveyscolak/Listender/main/scripts/install.sh | bash
```

Hiçbir dosya indirmezsiniz, hiçbir uyarı çıkmaz. Kaynak kendi makinenizde
derlenir, `/Applications/Listender.app` olarak kurulur. İmzasız bir uygulama
indirmediğiniz için Gatekeeper uyarısı çıkmaz.

## İzinler (bir kez)

Sistem Ayarları, Gizlilik ve Güvenlik altında üçü de gerekli:

| İzin | Ne için |
|---|---|
| **Giriş İzleme** | Kayıt tuşunu duymak |
| **Erişilebilirlik** | Metni imlecin olduğu yere yazmak |
| **Mikrofon** | Sesi yakalamak (ilk kayıtta macOS kendisi sorar) |

Erişilebilirlik izni yoksa metin **kaybolmaz**: panoda bırakılır, Cmd-V ile
kendin yapıştırabilirsin. Menü çubuğundaki durum satırı bunu söyler.

## İlk açılış

İki tek seferlik bekleme var:

1. Whisper modeli iner (~1,5 GB)
2. macOS modeli bu uygulama için derler (~2 dakika)

Sonraki açılışlarda model yüklemesi birkaç saniye sürer. Durum menü çubuğunda görünür.

## Kullanım

Menü çubuğundaki ikon durumu gösterir:

| İkon | Anlamı |
|---|---|
| 🎙️ | Hazır — kayıt tuşu ile bas-konuş |
| 🔴 | Kayıt sürüyor |
| ✍️ | Yazıya çevriliyor |
| ⏳ | Model hazırlanıyor |
| 🚫 | Mikrofon yok |

Yarım saniyeden kısa basmalar yok sayılır (yanlışlıkla basma filtresi). Tuşa
basmadan önceki yarım saniye de kayda girer, böylece ilk hece yutulmaz.

**Düzeltme tuşu:** Konuşurken yanlış söylediğin yeri kayıt tuşunu bırakmadan
düzeltebilirsin. Kayıt sürerken **sol Shift**'e bir kez bas ve yanlış yeri biraz
geriden doğru haliyle yeniden söyle: "Kolyeyi salı günü kargoya ver" · Shift ·
"çarşamba günü kargoya ver" → "Kolyeyi çarşamba günü kargoya ver". Düzeltme,
önceki metnin son 15 kelimesinde en çok benzediği yere oturur; ondan sonra
söylediğin her şey arkaya eklenir. Yerine geçen parça eskisinden kısa ya da uzun
olabilir. Tekrar ettiğin hiçbir kelime yoksa düzeltme yalnız son söylediğin
kelimenin yerine geçer: "Kolyeyi salı" · Shift · "çarşamba günü kargoya ver" →
"Kolyeyi çarşamba günü kargoya ver". Yanlış kelime sonda değilse ondan önceki
bir kelimeden başlayarak yeniden söyle. Bir kayıtta birkaç kez basabilirsin. Shift'e
basıp hiçbir şey söylemezsen son nefes arasından beri söylenen parça silinir.
Kayıt tuşu Shift seçiliyse düzeltme tuşu kapalıdır.

## Kayıt tuşunu değiştirme

Menü çubuğu ikonuna tıklayıp "Kayıt tuşu: …" alt menüsünden sol/sağ Control,
Option, Command veya Shift'ten birini seçebilirsin. Seçim anında geçerli olur,
uygulamayı yeniden başlatman gerekmez, ve bir sonraki açılışta da korunur.
fn tuşu listede yok çünkü macOS onu kendi dikte kısayolu için kullanıyor.

## Metin temizliği

Transkript ham haliyle yazılmaz, regex ile temizlenir: "eee/ıı" gibi dolgular silinir; "yani/hani/şey/işte"
yalnızca cümle başında ve ardışık tekrarda temizlenir — cümle ortasında gerçek
anlam taşıyabildikleri için korunurlar. Boşluk ve noktalama düzeltilir.
Whisper'ın sessizlikte uydurduğu bilinen kalıplar ("Altyazı M.K.", "abone ol")
atılır.

## Geliştirme

```bash
swift build -c release
swift test                                              # 44 test, 15 suite
.build/release/Listender listender-temizlik-smoke       # temizlik hattı
.build/release/Listender listender-ses-testi ses.wav    # model + transkript
./scripts/make-app.sh                                   # /Applications'a paketle
```

Yapı: bütün mantık `Sources/ListenderKit/` içinde (test edilebilir kütüphane),
`Sources/Listender/main.swift` yalnız giriş noktası.

Türkçe test sesi üretmek için:

```bash
say -v Yelda -o ses.wav --data-format=LEF32@16000 "Bugün müşteriyle görüştük."
```

## Nasıl çalışır

`AVAudioEngine` (donanım örneklemesinden 16 kHz mono'ya dönüştürülür, ~0,5 sn
pre-roll halka tamponu) → WhisperKit large-v3-turbo (dil `tr` sabit, model
açılışta bir kez yüklenip sıcak tutulur) → regex temizliği →
`NSPasteboard` ve Cmd-V enjeksiyonu (eski pano geri yüklenir).

Uzun kayıt, kayıt sürerken çözülmeye başlar. Whisper sesi 30 saniyelik pencerelerle
çözer; kayıtta bir pencere ve 1,5 saniye fazlası birikince o pencere arka planda
çözülür, sonraki pencere Whisper'ın seçtiği atlama noktasından başlar. Tuş
bırakılınca yalnız son, yarım pencere çözülür; bekleme kayıt uzadıkça artmaz. Kısa
kayıt tek pencere olarak aynı yoldan geçer. Her pencere kendi sesinin tepesine göre
yükseltilir; böylece bir pencerenin metni sonradan gelen sese bağlı olmaz ve kayıt
sürerken çözmek ile kayıt bitince çözmek aynı metni verir. Ekrana yine yalnız tuş
bırakılınca yazılır. Düzeltme tuşu basışı düşen pencere kelime zaman damgalarıyla
çözülür. Log her kayıtta pencere sayısını ve aşama sürelerini milisaniyeyle yazar.

Ses normalde hiçbir aşamada diske yazılmaz. Tek istisna teşhis: konuşma duyulmasına rağmen transkript boş dönerse o kayıt `~/Library/Logs/Listender/bos-kayitlar/` altına wav olarak saklanır (en fazla 20 dosya, eskisi silinir) — sebebi sonradan incelenebilsin diye; klasörü silmek serbesttir.

## Sorun giderme

**Sistem Ayarları'nda izinler açık ama kayıt tuşu çalışmıyor.** Uygulamanın imzası
değişmiş, macOS'un izin kaydı eskide kalmış demektir. Kurulum script'i bunu
kendisi yakalar; elle kurduysanız:

```bash
tccutil reset Accessibility com.uveyscolak.listender
tccutil reset ListenEvent com.uveyscolak.listender
```

Sonra Sistem Ayarları'nda iki listeye de "+" ile `/Applications/Listender.app`
ekleyin. Menü çubuğu durum satırı "Giriş İzleme izni yok" diyorsa sorun budur.

**Log:** `~/Library/Logs/Listender/listender.log` — dikte metni yazılmaz, yalnız
süre ve karakter sayısı.

**Boş transkript.** Menü çubuğu ikonu üç saniye ⚠️ gösterip normale dönüyorsa kayıt başarısız bitmiştir; sebebi menüdeki durum satırında ve logda yazar. Ses duyulduğu halde transkript boş döndüyse kayıt `bos-kayitlar/` altına saklanır ve aynı ses yeniden denenebilir:

```bash
/Applications/Listender.app/Contents/MacOS/Listender \
  listender-ses-testi ~/Library/Logs/Listender/bos-kayitlar/<dosya>.wav
```

Komut segment ölçümlerini (`noSpeechProb`, `avgLogprob`, `compressionRatio`, `temperature`) yazar; `--normalizesiz` ekleyerek tepe normalizasyonu olmadan da denenebilir.

## Bilinen sınırlar

- İlk açılıştaki CoreML derlemesi her yeniden kurulumda tekrarlanır.
- İmza sertifikası üretilemezse uygulama ad-hoc imzayla kurulur; o durumda
  yeniden derlemede macOS izinleri sıfırlayabilir. Kurulum bunu ekranda söyler,
  sertifikayı sonradan `./scripts/sertifika-uret.sh` ile üretebilirsiniz.
- Ölçüm (M2 Pro): 6 saniyelik ses 0,8 saniyede çözülüyor; model yüklemesi
  ilk açılışta ~135 sn, sonrasında ~7 sn.
