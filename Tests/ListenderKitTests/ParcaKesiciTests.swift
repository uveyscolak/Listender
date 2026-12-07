import Foundation
import Testing

@testable import ListenderKit

/// Testin ses parçaları: konuşma yerine sabit genlikli sinüs, durak yerine sıfır.
private func konusma(_ saniye: Double, genlik: Float = 0.3) -> [Float] {
    (0..<Int(saniye * Ayarlar.ornekleme)).map {
        Float(sin(2 * Double.pi * 220 * Double($0) / Ayarlar.ornekleme)) * genlik
    }
}

private func sessizlik(_ saniye: Double) -> [Float] {
    [Float](repeating: 0, count: Int(saniye * Ayarlar.ornekleme))
}

private func ornek(_ saniye: Double) -> Int { Int((saniye * Ayarlar.ornekleme).rounded()) }

private let esikler = ParcaKesici.Esikler(durakSaniye: 0.35, enKisaParcaSaniye: 3, enUzunParcaSaniye: 25)

@Suite("Parça kesici")
struct ParcaKesiciTests {

    @Test("Durak sessizliğin ortasından keser")
    func duraktaKeser() {
        var kesici = ParcaKesici(esikler: esikler)
        let kesimler = kesici.ekle(konusma(4) + sessizlik(0.5) + konusma(4))
        // 0,35 sn = 7 pencere; kesim sessizliğin 3. penceresinin sonunda: 4 + 0,15 sn.
        #expect(kesimler == [ornek(4.15)])
    }

    @Test("Durak süresinden kısa sessizlik kesmez")
    func kisaSessizlikKesmez() {
        var kesici = ParcaKesici(esikler: esikler)
        let kesimler = kesici.ekle(konusma(4) + sessizlik(0.3) + konusma(4))
        #expect(kesimler.isEmpty)
    }

    @Test("En kısa parçadan kısa kalacak parça kesilmez, sonrakiyle birleşir")
    func kisaParcaBirlesir() {
        var kesici = ParcaKesici(esikler: esikler)
        let kesimler = kesici.ekle(konusma(2) + sessizlik(0.5) + konusma(2) + sessizlik(0.5) + konusma(2))
        // İlk durakta parça 2,15 sn kalırdı; ikinci durakta 2 + 0,5 + 2 + 0,15 = 4,65 sn.
        #expect(kesimler == [ornek(4.65)])
    }

    @Test("Tam en kısa parça uzunluğundaki parça kesilir")
    func sinirdakiParcaKesilir() {
        var kesici = ParcaKesici(esikler: esikler)
        let kesimler = kesici.ekle(konusma(2.85) + sessizlik(0.5) + konusma(2))
        #expect(kesimler == [ornek(3.0)])
    }

    @Test("Uzun sessizlik tek kesim verir")
    func uzunSessizlikTekKesim() {
        var kesici = ParcaKesici(esikler: esikler)
        let kesimler = kesici.ekle(konusma(4) + sessizlik(5) + konusma(1))
        #expect(kesimler == [ornek(4.15)])
    }

    @Test("Durak gelmeyen parça en sessiz yerinden zorla kesilir")
    func zorlaKeser() {
        var kesici = ParcaKesici(esikler: esikler)
        // 10. saniyede tek pencerelik kısık yer; 25. saniyede zorla kesimde en sessiz yer orası.
        let ses = konusma(10) + konusma(0.05, genlik: 0.1) + konusma(20)
        let kesimler = kesici.ekle(ses)
        #expect(kesimler == [ornek(10)])
    }

    @Test("Bloklara bölünmüş ses tek seferde verilenle aynı yerden kesilir")
    func blokBoyuFarketmez() {
        let ses = konusma(4) + sessizlik(0.5) + konusma(3.2) + sessizlik(0.4) + konusma(2)
        var tekSeferde = ParcaKesici(esikler: esikler)
        let beklenen = tekSeferde.ekle(ses)

        var bloklu = ParcaKesici(esikler: esikler)
        var bulunan: [Int] = []
        for bas in stride(from: 0, to: ses.count, by: 1_733) {
            bulunan += bloklu.ekle(Array(ses[bas..<min(bas + 1_733, ses.count)]))
        }

        #expect(beklenen.count == 2)
        #expect(bulunan == beklenen)
    }

    @Test("Konuşma aralığı parçadaki ilk ve son konuşma penceresini verir")
    func konusmaAraligi() throws {
        var kesici = ParcaKesici(esikler: esikler)
        _ = kesici.ekle(sessizlik(1) + konusma(2) + sessizlik(1))
        let aralik = try #require(kesici.konusmaAraligi(baslangic: 0, bitis: ornek(4)))
        #expect(abs(aralik.baslangic - 1) < 0.001)
        #expect(abs(aralik.bitis - 3) < 0.001)
    }

    @Test("Yalnız sessizlik olan aralıkta konuşma aralığı yok")
    func sessizAralik() {
        var kesici = ParcaKesici(esikler: esikler)
        _ = kesici.ekle(konusma(2) + sessizlik(2))
        #expect(kesici.konusmaAraligi(baslangic: ornek(2.5), bitis: ornek(4)) == nil)
    }
}
