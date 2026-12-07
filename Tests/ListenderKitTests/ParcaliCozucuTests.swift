import Foundation
import Testing

@testable import ListenderKit

private func konusma(_ saniye: Double) -> [Float] {
    (0..<Int(saniye * Ayarlar.ornekleme)).map {
        Float(sin(2 * Double.pi * 220 * Double($0) / Ayarlar.ornekleme)) * 0.3
    }
}

private func sessizlik(_ saniye: Double) -> [Float] {
    [Float](repeating: 0, count: Int(saniye * Ayarlar.ornekleme))
}

private let esikler = ParcaKesici.Esikler(durakSaniye: 0.35, enKisaParcaSaniye: 3, enUzunParcaSaniye: 25)

private func kelime(_ metin: String, _ baslangic: Double, _ bitis: Double) -> Cozumleyici.ZamanliKelime {
    Cozumleyici.ZamanliKelime(metin: metin, baslangic: baslangic, bitis: bitis)
}

/// Whisper'ın yerine geçen sahte çözme: sırayla verilen cevapları döndürür, çağrıları kaydeder.
private final class SahteCozme: @unchecked Sendable {
    struct Cevap {
        var metin: String
        var kelimeler: [Cozumleyici.ZamanliKelime] = []
        var hata = false
    }
    struct Hata: Error {}

    private let kilit = NSLock()
    private var cevaplar: [Cevap]
    private(set) var cagrilar: [(ornekSayisi: Int, zamanli: Bool)] = []
    private var suren = 0
    private(set) var enCokSuren = 0

    init(_ cevaplar: [Cevap]) { self.cevaplar = cevaplar }

    func coz(_ ornekler: [Float], _ zamanli: Bool) async throws -> Cozumleyici.Sonuc {
        let cevap: Cevap = kilit.withLock {
            cagrilar.append((ornekler.count, zamanli))
            suren += 1
            enCokSuren = max(enCokSuren, suren)
            return cevaplar.removeFirst()
        }
        try await Task.sleep(nanoseconds: 20_000_000)
        kilit.withLock { suren -= 1 }
        if cevap.hata { throw Hata() }
        return Cozumleyici.Sonuc(metin: cevap.metin, dil: "tr", segmentler: [], kelimeler: cevap.kelimeler)
    }
}

private func cozucu(_ sahte: SahteCozme) -> ParcaliCozucu {
    ParcaliCozucu(esikler: esikler) { try await sahte.coz($0, $1) }
}

/// Sesi 0,1 sn'lik bloklarla verir; `basislar` blok sırası geldiğinde eklenir.
private func besle(_ parcali: ParcaliCozucu, _ ses: [Float], basislar: [Double] = []) {
    let blok = 1_600
    var kalanBasislar = basislar
    for bas in stride(from: 0, to: ses.count, by: blok) {
        let simdi = Double(bas) / Ayarlar.ornekleme
        while let ilk = kalanBasislar.first, ilk <= simdi {
            parcali.basisEkle(ilk)
            kalanBasislar.removeFirst()
        }
        parcali.ornekEkle(Array(ses[bas..<min(bas + blok, ses.count)]))
    }
    for an in kalanBasislar { parcali.basisEkle(an) }
}

@Suite("Parçalı çözme")
struct ParcaliCozucuTests {

    @Test("Hiç kesilmeyen kayıtta parçalı sonuç yok")
    func kesimYoksaNil() async throws {
        let sahte = SahteCozme([])
        let parcali = cozucu(sahte)
        besle(parcali, konusma(2) + sessizlik(0.5) + konusma(2))

        #expect(try await parcali.bitir() == nil)
        #expect(sahte.cagrilar.isEmpty)
    }

    @Test("Basışsız kayıtta parça metinleri sırayla birleşir")
    func basissizBirlesir() async throws {
        let sahte = SahteCozme([.init(metin: " Kolyeyi salı günü"), .init(metin: " kargoya ver.")])
        let parcali = cozucu(sahte)
        besle(parcali, konusma(4) + sessizlik(0.5) + konusma(3))

        let sonuc = try #require(try await parcali.bitir())
        #expect(sonuc.metin == "Kolyeyi salı günü kargoya ver.")
        #expect(sonuc.parcaSayisi == 2)
        #expect(sahte.cagrilar.map(\.zamanli) == [false, false])
    }

    @Test("İçine basış düşen parça zaman damgalı çözülür")
    func basisliParcaDamgali() async throws {
        let sahte = SahteCozme([
            .init(metin: "Kolyeyi salı günü kargoya ver"),
            .init(metin: "çarşamba günü kargoya ver", kelimeler: [
                kelime(" çarşamba", 0.3, 0.8), kelime(" günü", 0.8, 1.1),
                kelime(" kargoya", 1.1, 1.6), kelime(" ver", 1.6, 1.9)]),
        ])
        let parcali = cozucu(sahte)
        besle(parcali, konusma(4) + sessizlik(0.5) + konusma(3), basislar: [4.3])

        let sonuc = try #require(try await parcali.bitir())
        #expect(sahte.cagrilar.map(\.zamanli) == [false, true])
        #expect(sonuc.metin == "Kolyeyi çarşamba günü kargoya ver")
    }

    @Test("Basıştan sonra konuşulmazsa parça sınırından sonraki son parça silinir")
    func bosDuzeltmeParcayiSiler() async throws {
        let sahte = SahteCozme([
            .init(metin: "Kolyeyi salı günü kargoya ver"),
            .init(metin: "paketi de hazırla", kelimeler: [
                kelime(" paketi", 0.2, 0.7), kelime(" de", 0.7, 0.9), kelime(" hazırla", 0.9, 1.5)]),
        ])
        let parcali = cozucu(sahte)
        besle(parcali, konusma(4) + sessizlik(0.5) + konusma(1.5) + sessizlik(1.5), basislar: [6.5])

        let sonuc = try #require(try await parcali.bitir())
        #expect(sonuc.metin == "Kolyeyi salı günü kargoya ver")
    }

    @Test("Parçalar aynı anda değil sırayla çözülür")
    func siraylaCozulur() async throws {
        let sahte = SahteCozme([.init(metin: "bir"), .init(metin: "iki"), .init(metin: "üç")])
        let parcali = cozucu(sahte)
        besle(parcali, konusma(4) + sessizlik(0.5) + konusma(4) + sessizlik(0.5) + konusma(2))

        let sonuc = try #require(try await parcali.bitir())
        #expect(sonuc.metin == "bir iki üç")
        #expect(sahte.enCokSuren == 1)
    }

    @Test("Parça çözmesi hata verirse bitir hatayı fırlatır")
    func hataFirlatilir() async {
        let sahte = SahteCozme([.init(metin: "", hata: true), .init(metin: "devam")])
        let parcali = cozucu(sahte)
        besle(parcali, konusma(4) + sessizlik(0.5) + konusma(3))

        await #expect(throws: SahteCozme.Hata.self) { try await parcali.bitir() }
    }

    @Test("Sessiz son parça çözmeye gönderilmez")
    func sessizSonParcaGitmez() async throws {
        let sahte = SahteCozme([.init(metin: "Kolyeyi salı günü kargoya ver.")])
        let parcali = cozucu(sahte)
        besle(parcali, konusma(4) + sessizlik(2))

        let sonuc = try #require(try await parcali.bitir())
        #expect(sonuc.metin == "Kolyeyi salı günü kargoya ver.")
        #expect(sahte.cagrilar.count == 1)
    }

    @Test("Damgalı parçanın kelimeleri parçanın başlangıcı eklenerek eksene girer")
    func zamanEkseniKaydirir() {
        let eksen = ParcaliCozucu.zamanEkseni([
            .init(baslangic: 0, konusmaBasi: 0.5, konusmaSonu: 3.9, metin: "ilk parça", kelimeler: []),
            .init(baslangic: 4.25, konusmaBasi: 4.5, konusmaSonu: 6, metin: "iki",
                  kelimeler: [kelime(" iki", 0.5, 1.0)]),
        ])
        #expect(eksen.map(\.metin) == ["ilk parça", " iki"])
        #expect(eksen.map(\.baslangic) == [0.5, 4.75])
        #expect(eksen.map(\.bitis) == [3.9, 5.25])
    }
}
