import Foundation
import Testing

@testable import ListenderKit

@Suite("RMS ölçümü")
struct RMSTests {

    @Test("Sessizlikte sıfır")
    func sessizlik() {
        #expect(rmsHesapla([Float](repeating: 0, count: 1000)) == 0)
    }

    @Test("Boş dizide sıfır (sıfıra bölme yok)")
    func bosDizi() {
        #expect(rmsHesapla([]) == 0)
    }

    @Test("Sabit genlikte genliğin kendisi")
    func sabitGenlik() {
        let rms = rmsHesapla([Float](repeating: 0.5, count: 100))
        #expect(abs(rms - 0.5) < 0.0001)
    }

    @Test("Sessizlik eşiği gerçek konuşmayı elemiyor")
    func esikAyarli() {
        // Canlı ölçüm: kablosuz mikrofonda konuşma RMS ~0,009 çıkıyordu.
        // Eşik bunun çok altında olmalı ki gerçek konuşma elenmesin.
        #expect(Ayarlar.sessizlikRMS < 0.009)
    }
}

@Suite("Tepe normalizasyonu")
struct NormalizasyonTests {

    private let cozumleyici = Cozumleyici()

    @Test("Cılız ses hedef tepeye çekilir")
    func cilizSesYukselir() {
        // Kablosuz mikrofon çok kısık gelebiliyor; whisper'ın rahat çözdüğü
        // seviyeye çekilmesi gerekiyor.
        let cikti = cozumleyici.tepeNormalize([0.01, -0.005, 0.002])
        let tepe = cikti.map(abs).max() ?? 0
        #expect(abs(tepe - Ayarlar.normalizeTepe) < 0.0001)
    }

    @Test("Şekil korunur — sadece ölçeklenir")
    func sekilKorunur() {
        let girdi: [Float] = [0.1, -0.05, 0.025]
        let cikti = cozumleyici.tepeNormalize(girdi)
        // Oranlar aynı kalmalı: ikinci örnek birincinin yarısı, işareti ters.
        #expect(abs(cikti[1] / cikti[0] - girdi[1] / girdi[0]) < 0.0001)
        #expect(cikti[1] < 0)
    }

    @Test("Tamamen sessiz dizi olduğu gibi döner (sıfıra bölme yok)")
    func sessizBozulmaz() {
        let sessiz = [Float](repeating: 0, count: 10)
        #expect(cozumleyici.tepeNormalize(sessiz) == sessiz)
    }

    @Test("Boş dizi çökmez")
    func bosCokmez() {
        #expect(cozumleyici.tepeNormalize([]).isEmpty)
    }
}

@Suite("Sondaki sessizlik kırpma")
struct SessizlikKirpmaTests {

    private let cozumleyici = Cozumleyici()

    /// Belirli frekans ve genlikte, `saniye` uzunluğunda sinüs. Sentetik ses
    /// rastgelelik taşımasın diye gürültü yerine sinüs kullanılıyor: 220 Hz
    /// kısık konuşma, 60 Hz oda uğultusu, 4 kHz sessiz son harf.
    private func sinus(_ frekans: Double, genlik: Float, saniye: Double) -> [Float] {
        let sayi = Int(Ayarlar.ornekleme * saniye)
        return (0..<sayi).map {
            Float(sin(2 * Double.pi * frekans * Double($0) / Ayarlar.ornekleme)) * genlik
        }
    }

    /// Kablosuz mikrofondaki kısık konuşma: tepe 0,02, RMS ~0,014.
    private func konusma(_ saniye: Double) -> [Float] { sinus(220, genlik: 0.02, saniye: saniye) }

    /// Oda uğultusu: konuşmanın en yüksek penceresinin ~%2,5'i, eşiğin altında.
    private func ugultu(_ saniye: Double) -> [Float] { sinus(60, genlik: 0.0005, saniye: saniye) }

    @Test("Sessiz kuyruk konuşmanın yarım saniye sonrasına kadar kırpılır")
    func kuyrukKirpilir() {
        // 0,5 sn ön kayıt + 1,5 sn konuşma + 2 sn uğultu = 4 sn (64.000 örnek).
        // Konuşma 2,0 sn'de biter; elle: 2,0 + 0,5 pay = 2,5 sn = 40.000 örnek.
        let girdi = ugultu(0.5) + konusma(1.5) + ugultu(2.0)
        #expect(cozumleyici.sondakiSessizligiKirp(girdi).count == 40_000)
    }

    @Test("Kırpma sesin başına dokunmaz")
    func basKorunur() {
        let girdi = ugultu(0.5) + konusma(1.5) + ugultu(2.0)
        let cikti = cozumleyici.sondakiSessizligiKirp(girdi)
        #expect(cikti == Array(girdi.prefix(cikti.count)))
    }

    @Test("Kısık son harf kesilmez")
    func kisikSonHarfKalir() {
        // Konuşmanın sonunda 0,15 sn'lik kısık "s": tepe 0,0008, eşiğin altında.
        // Pay onu örtmeli: çıktı en az son harfin bittiği 2,15 sn'ye kadar sürer.
        let girdi = ugultu(0.5) + konusma(1.5) + sinus(4000, genlik: 0.0008, saniye: 0.15)
            + ugultu(2.0)
        let sonHarfBitisi = Int(Ayarlar.ornekleme * 2.15)
        #expect(cozumleyici.sondakiSessizligiKirp(girdi).count >= sonHarfBitisi)
    }

    @Test("Kuyruksuz ses değişmez")
    func kuyruksuzDegismez() {
        let girdi = ugultu(0.5) + konusma(2.0)
        #expect(cozumleyici.sondakiSessizligiKirp(girdi) == girdi)
    }

    @Test("Pay kadar kuyruğu olan ses değişmez")
    func payKadarKuyrukDegismez() {
        let girdi = ugultu(0.5) + konusma(1.5) + ugultu(0.5)
        #expect(cozumleyici.sondakiSessizligiKirp(girdi) == girdi)
    }

    @Test("Baştan sona kısık uğultu olduğu gibi kalır")
    func tamamenKisikDegismez() {
        let girdi = ugultu(3.0)
        #expect(cozumleyici.sondakiSessizligiKirp(girdi) == girdi)
    }

    @Test("Tamamen sıfır ses olduğu gibi kalır")
    func sifirDegismez() {
        let girdi = [Float](repeating: 0, count: 32_000)
        #expect(cozumleyici.sondakiSessizligiKirp(girdi) == girdi)
    }

    @Test("Boş dizi çökmez")
    func bosCokmez() {
        #expect(cozumleyici.sondakiSessizligiKirp([]).isEmpty)
    }

    @Test("Geriye bir saniyeden az kalacaksa kırpılmaz")
    func cokKisaKalacaksaKirpilmaz() {
        // Ses yalnız ilk 0,45 sn'de: 0,45 + 0,5 pay = 0,95 sn, sınırın altında.
        let girdi = konusma(0.45) + ugultu(3.0)
        #expect(cozumleyici.sondakiSessizligiKirp(girdi) == girdi)
    }

    @Test("Geriye tam bir saniye kalacaksa kırpılır")
    func tamBirSaniyeKalirsaKirpilir() {
        // Ses ilk 0,5 sn'de: 0,5 + 0,5 pay = 1,0 sn = 16.000 örnek, sınırın kendisi.
        let girdi = konusma(0.5) + ugultu(3.0)
        #expect(cozumleyici.sondakiSessizligiKirp(girdi).count == 16_000)
    }
}

@Suite("Ayarlar tutarlılığı")
struct AyarTests {

    @Test("Örnekleme whisper'ın beklediği 16 kHz")
    func ornekleme() {
        #expect(Ayarlar.ornekleme == 16_000)
    }

    @Test("Pre-roll en kısa kayıttan kısa — yoksa her basma pre-roll'la dolar")
    func preRollTutarli() {
        #expect(Ayarlar.preRollSaniye <= Ayarlar.enKisaKayitSaniye)
    }

    @Test("LLM varsayılan kapalı")
    func llmKapali() {
        // qwen3:4b-instruct hâlâ kişi kayması yapabiliyor ("verdim" -> "verildi"),
        // o yüzden bilinçli olarak kapalı geliyor (bkz. brain/Kararlar 2026-07-03).
        #expect(Ayarlar.llmVarsayilanAcik == false)
    }
}

@Suite("Boş kayıt teşhis dosyası")
struct BosKayitTests {

    /// Gerçek wav yazıp geri okuyan tam tur. Teşhis yolu ancak bu tur
    /// çalışıyorsa işe yarar: boş dönen kayıt yeniden denenebilmeli.
    @Test("Yazılan wav geri okununca aynı ses çıkar")
    func yazOkuTuru() throws {
        let klasor = FileManager.default.temporaryDirectory
            .appendingPathComponent("listender-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: klasor) }

        // 0,25 sn 440 Hz sinüs — sessizlikten ayırt edilebilir gerçek sinyal.
        let sayi = Int(Ayarlar.ornekleme * 0.25)
        let girdi = (0..<sayi).map {
            Float(sin(2 * Double.pi * 440 * Double($0) / Ayarlar.ornekleme)) * 0.5
        }

        let hedef = klasor.appendingPathComponent("deneme.wav")
        try SesDosyasi.wavYaz(girdi, hedef)
        #expect(FileManager.default.fileExists(atPath: hedef.path))

        let cikti = try SesDosyasi.oku16kHz(hedef.path)
        #expect(cikti.count == girdi.count)
        // 16 bit tamsayıya yuvarlanıyor; RMS korunmalı.
        #expect(abs(rmsHesapla(cikti) - rmsHesapla(girdi)) < 0.01)
    }

    @Test("Boş dizi yazılmaz")
    func bosDiziYazilmaz() {
        #expect(SesDosyasi.bosKaydiSakla([]) == nil)
    }

    @Test("Klasör sınırı aşılınca en eskisi silinir")
    func eskilerSilinir() throws {
        let klasor = SesDosyasi.bosKayitKlasoru
        let yonetici = FileManager.default

        // Testin kendi dosyaları dışındakilere dokunmamak için önce mevcut
        // durumu say; test sonunda yalnız kendi yazdıklarını siler.
        let oncekiDosyalar: [URL] = (try? yonetici.contentsOfDirectory(
            at: klasor, includingPropertiesForKeys: [])) ?? []
        let oncekiler = Set(oncekiDosyalar.map { $0.lastPathComponent })

        let ses = [Float](repeating: 0.1, count: 1600)
        var yazilanlar: [URL] = []
        defer { for yol in yazilanlar { try? yonetici.removeItem(at: yol) } }

        // Sınırı 3'e çekip 5 dosya yaz: en eski 2'si silinmeli.
        for i in 0..<5 {
            let zaman = Date().addingTimeInterval(Double(i))
            if let yol = SesDosyasi.bosKaydiSakla(ses, zaman: zaman, enFazla: 3) {
                yazilanlar.append(yol)
            }
        }

        let sonrakiDosyalar: [URL] = (try? yonetici.contentsOfDirectory(
            at: klasor, includingPropertiesForKeys: [])) ?? []
        let sonrakiler: [String] = sonrakiDosyalar
            .filter { $0.pathExtension.lowercased() == "wav" }
            .map { $0.lastPathComponent }
        let yeniler = sonrakiler.filter { !oncekiler.contains($0) }

        #expect(yeniler.count <= 3)
        // En son yazılan mutlaka duruyor olmalı.
        if let sonuncu = yazilanlar.last {
            #expect(yonetici.fileExists(atPath: sonuncu.path))
        }
    }
}

@Suite("Uyarı ikonu ayarı")
struct UyariTests {

    @Test("Göze çarpacak kadar uzun, yolu tıkamayacak kadar kısa")
    func makulSure() {
        #expect(Ayarlar.uyariIkonuSaniye >= 2)
        #expect(Ayarlar.uyariIkonuSaniye <= 5)
    }
}

@Suite("Enjeksiyon boşluğu")
struct EnjeksiyonBoslukTests {

    @Test("Metnin sonuna bir boşluk eklenir")
    func sonaBosluk() {
        #expect(Enjektor.sonaBoslukEkle("bugün toplantı var.") == "bugün toplantı var. ")
        #expect(Enjektor.sonaBoslukEkle("merhaba") == "merhaba ")
    }

    @Test("Zaten boşlukla bitiyorsa ikinci boşluk konmaz")
    func ciftBoslukOlmaz() {
        #expect(Enjektor.sonaBoslukEkle("merhaba ") == "merhaba ")
    }
}

@Suite("Pre-roll kesimi")
struct PreRollTests {

    @Test("Büyük bloklarda bile en son N örnek alınır")
    func sonOrneklerBuyukBlok() {
        let bloklar: [[Float]] = [[1, 1, 1], [2, 2, 2], [3, 3, 3]]
        #expect(Kaydedici.sonOrnekler(bloklar, enFazla: 4) == [2, 3, 3, 3])
    }

    @Test("Toplam sınırdan azsa hepsi alınır")
    func sonOrneklerAz() {
        #expect(Kaydedici.sonOrnekler([[1, 2]], enFazla: 10) == [1, 2])
    }

    @Test("Kayıt başlarken en çok 0,5 sn pre-roll girer, büyük bloklarda bile")
    func kaydaGirenPreRoll() {
        let kaydedici = Kaydedici()
        for _ in 0..<5 { kaydedici.ornekEkle([Float](repeating: 0.1, count: 1_600)) }  // 5 × 100 ms
        kaydedici.kaydiBaslat()
        #expect(kaydedici.kaydiBitir().count == Int(Ayarlar.preRollSaniye * Ayarlar.ornekleme))
    }

    @Test("onKayitAl false ise pre-roll kayda girmez")
    func preRollsuzKayit() {
        let kaydedici = Kaydedici()
        for _ in 0..<5 { kaydedici.ornekEkle([Float](repeating: 0.1, count: 1_600)) }
        kaydedici.kaydiBaslat(onKayitAl: false)
        kaydedici.ornekEkle([Float](repeating: 0.2, count: 800))
        #expect(kaydedici.kaydiBitir() == [Float](repeating: 0.2, count: 800))
    }

    @Test("Sınır sıfırsa hiç örnek alınmaz")
    func sonOrneklerSifir() {
        #expect(Kaydedici.sonOrnekler([[1, 2]], enFazla: 0).isEmpty)
    }
}
