import Foundation
import Testing

@testable import ListenderKit

private func kelime(_ metin: String, _ baslangic: Double, _ bitis: Double) -> Cozumleyici.ZamanliKelime {
    Cozumleyici.ZamanliKelime(metin: metin, baslangic: baslangic, bitis: bitis)
}

/// Whisper'ın yerine geçen sahte çözücü: her pencere 12 000 örnek ilerler ve sırasını token olarak
/// döndürür; çağrıları kaydeder.
private final class SahtePencere: @unchecked Sendable {
    struct Hata: Error {}

    private let kilit = NSLock()
    private(set) var pencereBaslangiclari: [Int] = []
    private(set) var zamanlilar: [Bool] = []
    private(set) var kalanBaslangici: Int?
    private(set) var kalanZamanli: Bool?
    private var suren = 0
    private(set) var enCokSuren = 0
    var pencereHatasi = false
    var pencereKelimeleri: [Cozumleyici.ZamanliKelime] = []
    var pencereSegmentleri: [Cozumleyici.ZamanliKelime] = []
    var kalanKelimeleri: [Cozumleyici.ZamanliKelime] = []

    var cozme: PencereliCozucu.Cozme {
        PencereliCozucu.Cozme(
            pencere: { ses, baslangic, zamanli in try await self.pencere(baslangic, zamanli) },
            kalan: { _, baslangic, zamanli in
                self.kilit.withLock {
                    self.kalanBaslangici = baslangic
                    self.kalanZamanli = zamanli
                }
                return Cozumleyici.PencereSonucu(
                    tokenlar: [9], segmentler: [], kelimeler: self.kalanKelimeleri, sonrakiBaslangic: nil)
            },
            metin: { $0.flatMap(\.tokenlar).map(String.init).joined(separator: " ") })
    }

    private func pencere(_ baslangic: Int, _ zamanli: Bool) async throws -> Cozumleyici.PencereSonucu {
        let sira: Int = kilit.withLock {
            pencereBaslangiclari.append(baslangic)
            zamanlilar.append(zamanli)
            suren += 1
            enCokSuren = max(enCokSuren, suren)
            return pencereBaslangiclari.count - 1
        }
        try await Task.sleep(nanoseconds: 10_000_000)
        kilit.withLock { suren -= 1 }
        if pencereHatasi { throw Hata() }
        return Cozumleyici.PencereSonucu(
            tokenlar: [sira], segmentler: pencereSegmentleri,
            kelimeler: zamanli ? pencereKelimeleri : [], sonrakiBaslangic: baslangic + 12_000)
    }
}

/// 0,1 sn'lik bloklarla `saniye` uzunluğunda ses verir; `basislar` sırası gelince eklenir.
private func besle(_ cozucu: PencereliCozucu, saniye: Double, basislar: [Double] = []) -> [Float] {
    let ses = [Float](repeating: 0.5, count: Int(saniye * Ayarlar.ornekleme))
    var kalanBasislar = basislar
    for bas in stride(from: 0, to: ses.count, by: 1_600) {
        while let ilk = kalanBasislar.first, ilk * Ayarlar.ornekleme <= Double(bas) {
            cozucu.basisEkle(ilk)
            kalanBasislar.removeFirst()
        }
        cozucu.ornekEkle(Array(ses[bas..<min(bas + 1_600, ses.count)]))
    }
    return ses
}

@Suite("Pencere pencere çözme")
struct PencereliCozucuTests {

    @Test("Pencere sesinden kısa kayıt tek pencere olarak baştan çözülür")
    func kisaKayitTekPencere() async throws {
        let sahte = SahtePencere()
        let cozucu = PencereliCozucu(gerekenOrnek: 16_000, pencereOrnek: 12_000, coz: sahte.cozme)
        let ses = besle(cozucu, saniye: 0.9)

        let sonuc = try await cozucu.bitir(tumSes: ses)
        #expect(sahte.pencereBaslangiclari.isEmpty)
        #expect(sahte.kalanBaslangici == 0)
        #expect(sonuc.metin == "9")
        #expect(sonuc.pencereSayisi == 0)
    }

    @Test("Her pencere bir öncekinin bıraktığı yerden başlar ve kalan oradan çözülür")
    func pencerelerSirayla() async throws {
        let sahte = SahtePencere()
        let cozucu = PencereliCozucu(gerekenOrnek: 16_000, pencereOrnek: 12_000, coz: sahte.cozme)
        let ses = besle(cozucu, saniye: 3)

        let sonuc = try await cozucu.bitir(tumSes: ses)
        // 48 000 örnek: pencereler 0, 12 000, 24 000'de; 36 000'den sonra 16 000 örnek kalmadığı için kalan.
        #expect(sahte.pencereBaslangiclari == [0, 12_000, 24_000])
        #expect(sahte.kalanBaslangici == 36_000)
        #expect(sonuc.metin == "0 1 2 9")
        #expect(sonuc.pencereSayisi == 3)
    }

    @Test("Aynı anda iki pencere çözülmez")
    func tekCozme() async throws {
        let sahte = SahtePencere()
        let cozucu = PencereliCozucu(gerekenOrnek: 16_000, pencereOrnek: 12_000, coz: sahte.cozme)
        let ses = besle(cozucu, saniye: 3)

        _ = try await cozucu.bitir(tumSes: ses)
        #expect(sahte.enCokSuren == 1)
    }

    @Test("Yalnız içine basış düşen pencere damgalı çözülür")
    func basisDusenPencereDamgali() async throws {
        let sahte = SahtePencere()
        let cozucu = PencereliCozucu(gerekenOrnek: 16_000, pencereOrnek: 12_000, coz: sahte.cozme)
        // Pencereler 0-0,75 sn ve 0,75-1,5 sn; kalan 1,5 sn'den başlar.
        let ses = besle(cozucu, saniye: 2.3, basislar: [1.05])

        _ = try await cozucu.bitir(tumSes: ses)
        #expect(sahte.zamanlilar == [false, true])
        #expect(sahte.kalanZamanli == false)
    }

    @Test("Basış ilk pencerede ve kalanda ise ikisi damgalı, aradaki damgasız çözülür")
    func basislarIlkVeKalanda() async throws {
        let sahte = SahtePencere()
        let cozucu = PencereliCozucu(gerekenOrnek: 16_000, pencereOrnek: 12_000, coz: sahte.cozme)
        let ses = besle(cozucu, saniye: 2.3, basislar: [0.3, 1.9])

        _ = try await cozucu.bitir(tumSes: ses)
        #expect(sahte.zamanlilar == [true, false])
        #expect(sahte.kalanZamanli == true)
    }

    @Test("Basış varsa metin zaman ekseninde Düzeltici'den geçer")
    func basisDuzelticidenGecer() async throws {
        let sahte = SahtePencere()
        sahte.pencereSegmentleri = [kelime(" Kolyeyi salı günü kargoya ver.", 0, 0.7)]
        sahte.kalanKelimeleri = [kelime(" çarşamba", 0.85, 0.9), kelime(" günü", 0.9, 0.95),
                                 kelime(" kargoya", 0.95, 1.0), kelime(" ver.", 1.0, 1.05)]
        let cozucu = PencereliCozucu(gerekenOrnek: 16_000, pencereOrnek: 12_000, coz: sahte.cozme)
        let ses = besle(cozucu, saniye: 1.2, basislar: [0.8])

        let sonuc = try await cozucu.bitir(tumSes: ses)
        #expect(sonuc.metin == "Kolyeyi çarşamba günü kargoya ver.")
    }

    @Test("Pencere çözmesi hata verirse bitir hatayı fırlatır")
    func hataFirlatilir() async {
        let sahte = SahtePencere()
        sahte.pencereHatasi = true
        let cozucu = PencereliCozucu(gerekenOrnek: 16_000, pencereOrnek: 12_000, coz: sahte.cozme)
        let ses = besle(cozucu, saniye: 1.2)

        await #expect(throws: SahtePencere.Hata.self) { try await cozucu.bitir(tumSes: ses) }
    }

    @Test("Zaman ekseninde damgalı pencere kelimeleriyle, damgasız pencere segmentleriyle girer")
    func zamanEkseni() {
        let eksen = PencereliCozucu.zamanEkseni([
            .init(tokenlar: [], segmentler: [kelime(" bir iki", 0, 1)], kelimeler: [], sonrakiBaslangic: 16_000),
            .init(tokenlar: [], segmentler: [kelime(" üç dört", 1, 2)],
                  kelimeler: [kelime(" üç", 1, 1.5), kelime(" dört", 1.5, 2)], sonrakiBaslangic: nil),
        ])
        #expect(eksen.map(\.metin) == [" bir iki", " üç", " dört"])
    }
}
