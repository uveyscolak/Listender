import Testing

@testable import ListenderKit

@Suite("Düzeltme tuşu birleştirmesi")
struct DuzelticiTests {

    @Test("Geriden tekrar söylenen düzeltme hatalı kelimenin yerine oturur")
    func geridenTekrar() {
        #expect(Duzeltici.birlestir([["Kolyeyi salı günü kargoya ver"], ["çarşamba günü kargoya ver"]])
                == "Kolyeyi çarşamba günü kargoya ver")
    }

    @Test("Düzeltmeden sonra konuşulan devam arkaya eklenir")
    func devamEklenir() {
        #expect(Duzeltici.birlestir([["Müşteriye fiyatı yarın söyle"],
                                     ["fiyatı bugün söyle, kargoyu da hazırla"]])
                == "Müşteriye fiyatı bugün söyle, kargoyu da hazırla")
    }

    @Test("Eşleşmeyen tek kelime son kelimenin yerine geçer")
    func tekKelimeSonuDegistirir() {
        #expect(Duzeltici.birlestir([["Kolyeyi salı"], ["çarşamba"]]) == "Kolyeyi çarşamba")
    }

    @Test("Eşleşmeyen iki kelime de yalnız son kelimenin yerine geçer")
    func ikiKelimeSonuDegistirir() {
        #expect(Duzeltici.birlestir([["Paketi yarın sabah"], ["öğleden sonra"]])
                == "Paketi yarın öğleden sonra")
    }

    @Test("Yerine geçen parça eskisinden kısa olabilir")
    func kisaYerineGecer() {
        #expect(Duzeltici.birlestir([["Kolyeyi salı günü kargoya ver"], ["kolyeyi yarın kargoya ver"]])
                == "Kolyeyi yarın kargoya ver")
    }

    @Test("Yerine geçen parça eskisinden uzun olabilir")
    func uzunYerineGecer() {
        #expect(Duzeltici.birlestir([["Kolyeyi salı kargoya ver"],
                                     ["kolyeyi yarın sabah erkenden kargoya ver"]])
                == "Kolyeyi yarın sabah erkenden kargoya ver")
    }

    @Test("Devamda tesadüfen tekrar eden kısa kelime çapa sayılmaz")
    func tesadufiKisaKelime() {
        #expect(Duzeltici.birlestir([["Çok güzel bir kolye yaptık ve müşteriye gönderdik"],
                                     ["yolladık ve sonra bir fotoğraf çektik"]])
                == "Çok güzel bir kolye yaptık ve müşteriye yolladık ve sonra bir fotoğraf çektik")
    }

    @Test("Aynı kelime iki kez geçiyorsa düzeltmeye uyan yer seçilir")
    func tekrarEdenKelime() {
        #expect(Duzeltici.birlestir([["Bu kolyeyi bir müşteriye bir hafta içinde gönder"],
                                     ["bir ay içinde gönder"]])
                == "Bu kolyeyi bir müşteriye bir ay içinde gönder")
    }

    @Test("Bir kayıtta üç düzeltme sırayla uygulanır")
    func ucDuzeltme() {
        #expect(Duzeltici.birlestir([["Ayşe hanıma kolyeyi salı"],
                                     ["çarşamba günü kargoya verin, fiyatı beş yüz"],
                                     ["fiyatı altı yüz lira olacak, kutuyu da mavi"],
                                     ["kırmızı seçin"]])
                == "Ayşe hanıma kolyeyi çarşamba günü kargoya verin, fiyatı altı yüz lira olacak, "
                + "kutuyu da kırmızı seçin")
    }

    @Test("Boş düzeltme tek parçalı metnin tamamını siler")
    func bosDuzeltmeTekParca() {
        #expect(Duzeltici.birlestir([["Bu cümle tamamen yanlış"], []]) == "")
    }

    @Test("Boş düzeltme yalnız son nefes parçasını siler")
    func bosDuzeltmeSonParca() {
        #expect(Duzeltici.birlestir([["Siparişi yarın paketle.", "Bu cümle tamamen yanlış"], []])
                == "Siparişi yarın paketle.")
    }

    @Test("İki düzeltme sırayla kendi yerinde uygulanır")
    func ikiDuzeltme() {
        #expect(Duzeltici.birlestir([
            ["Müşteriye fiyatı yarın söyle"],
            ["fiyatı bugün söyle, kargoyu da salı gönder"],
            ["çarşamba gönder"],
        ]) == "Müşteriye fiyatı bugün söyle, kargoyu da çarşamba gönder")
    }

    @Test("Türkçe ek farkı aynı kök sayılır")
    func ekFarki() {
        #expect(Duzeltici.birlestir([["Kolyeyi kutuya koy"], ["kolyeyle bileziği kutuya koy"]])
                == "Kolyeyle bileziği kutuya koy")
    }

    @Test("Düzeltme cümle sınırını geçip önceki cümleye oturur")
    func cumleSiniriGecer() {
        #expect(Duzeltici.birlestir([["Paketi salı gönder. Faturayı da ekle."],
                                     ["çarşamba gönder. Faturayı da ekle."]])
                == "Paketi çarşamba gönder. Faturayı da ekle.")
    }

    @Test("Noktalama ve büyük harf karşılaştırmaya girmez")
    func noktalamaSayilmaz() {
        #expect(Duzeltici.birlestir([["Kolyeyi salı günü, kargoya ver."], ["Çarşamba günü kargoya ver."]])
                == "Kolyeyi çarşamba günü kargoya ver.")
    }

    @Test("Hata 15 kelimeden geride kalırsa aranmaz")
    func pencereDisi() {
        // "gelsin" 3. kelime; 19 kelimelik metinde aranan son 15 kelimenin dışında.
        let onceki = "Ali salı gelsin dedi ve biz de bunu kabul edip hemen hazırlığa başladık "
            + "sonra herkes evine erkenden döndü akşam"
        #expect(Duzeltici.birlestir([[onceki], ["çarşamba gelsin"]])
                == "Ali salı gelsin dedi ve biz de bunu kabul edip hemen hazırlığa başladık "
                + "sonra herkes evine erkenden döndü çarşamba gelsin")
    }

    @Test("Eşleşmeyen uzun düzeltme son kelimenin yerine geçer, devamı eklenir")
    func uzunEslesmeyenSonKelimeyiDegistirir() {
        #expect(Duzeltici.birlestir([["Evet deniyorum şimdi cümlemi"],
                                     ["kelimemi değiştirebilecek mi acaba bakıyorum"]])
                == "Evet deniyorum şimdi kelimemi değiştirebilecek mi acaba bakıyorum")
    }

    @Test("Konuşmadan önce basılan düzeltme tuşu metni değiştirmez")
    func oncesiBosDuzeltme() {
        #expect(Duzeltici.birlestir([[], ["kolyeyi yarın kargoya ver lütfen"]])
                == "Kolyeyi yarın kargoya ver lütfen")
    }

    @Test("Düzeltme metnin ilk kelimesine oturursa baş harfi büyür")
    func ilkKelimeyeOturur() {
        #expect(Duzeltici.birlestir([["kolye satıldı"], ["bileklik satıldı"]]) == "Bileklik satıldı")
    }

    @Test("Bölüm yoksa boş metin döner")
    func bolumYok() {
        #expect(Duzeltici.birlestir([]) == "")
    }

    @Test("Düzeltmesiz tek bölüm aynen döner")
    func duzeltmesiz() {
        #expect(Duzeltici.birlestir([["Kolyeyi salı günü kargoya ver."]]) == "Kolyeyi salı günü kargoya ver.")
    }
}

@Suite("Kelimeleri basış anlarından bölme")
struct BolumlereAyirTests {

    private func kelime(_ metin: String, _ baslangic: Double, _ bitis: Double) -> Cozumleyici.ZamanliKelime {
        Cozumleyici.ZamanliKelime(metin: metin, baslangic: baslangic, bitis: bitis)
    }

    @Test("Basıştan önce biten kelime asıl metne, sonra biten düzeltmeye girer")
    func basisSiniri() {
        let kelimeler = [kelime("Kolyeyi", 0, 0.9), kelime("salı", 0.9, 1.3),
                         kelime("Çarşamba", 1.5, 2.0)]
        #expect(Duzeltici.bolumlereAyir(kelimeler, basislar: [1.4])
                == [["Kolyeyi salı"], ["Çarşamba"]])
    }

    @Test("Basış anına denk gelen kelime düzeltmeye sayılır")
    func gecBasis() {
        let kelimeler = [kelime("salı", 0, 0.5), kelime("çarşamba", 0.5, 1.2)]
        #expect(Duzeltici.bolumlereAyir(kelimeler, basislar: [0.8]) == [["salı"], ["çarşamba"]])
    }

    @Test("Bitişi basışın ötesine taşan yanlış kelime asıl metinde kalır")
    func tasanBitis() {
        let kelimeler = [kelime("şimdi", 0.72, 1.18), kelime("cümlemi", 1.18, 1.74),
                         kelime("kelimemi", 2.24, 2.66)]
        #expect(Duzeltici.bolumlereAyir(kelimeler, basislar: [1.6]) == [["şimdi cümlemi"], ["kelimemi"]])
    }

    @Test("Nefes arası bölümü parçalara ayırır")
    func nefesArasi() {
        let kelimeler = [kelime("paketle.", 1.5, 2.16), kelime("Bu", 2.46, 3.1), kelime("cümle", 3.1, 3.5)]
        #expect(Duzeltici.bolumlereAyir(kelimeler, basislar: [5])
                == [["paketle.", "Bu cümle"], []])
    }

    @Test("Basış yoksa tek bölüm döner")
    func basisYok() {
        #expect(Duzeltici.bolumlereAyir([kelime("tamam", 0, 0.4)], basislar: []) == [["tamam"]])
    }
}
