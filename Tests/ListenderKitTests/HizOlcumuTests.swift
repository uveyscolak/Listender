import Testing

@testable import ListenderKit

@Suite("Hız ölçümü hesapları")
struct HizOlcumuTests {

    @Test("Aynı metnin kelime hatası sıfırdır")
    func ayniMetin() {
        #expect(HizOlcumu.kelimeHataOrani(dogru: "Kargo yarın gelir.", bulunan: "Kargo yarın gelir.") == 0)
    }

    @Test("Büyük harf ve noktalama hata sayılmaz")
    func harfVeNoktalamaSayilmaz() {
        #expect(HizOlcumu.kelimeHataOrani(dogru: "Işık sertti, ama güzel.", bulunan: "ışık sertti ama Güzel") == 0)
    }

    @Test("Değişen tek kelime dört kelimede çeyrek hatadır")
    func degisenKelime() {
        #expect(HizOlcumu.kelimeHataOrani(dogru: "kargo yarın sabah gelir", bulunan: "kargo yarın akşam gelir") == 0.25)
    }

    @Test("Eksik kelime silme sayılır")
    func eksikKelime() {
        #expect(HizOlcumu.kelimeHataOrani(dogru: "kargo yarın sabah gelir", bulunan: "kargo sabah gelir") == 0.25)
    }

    @Test("Fazla kelime ekleme sayılır")
    func fazlaKelime() {
        #expect(HizOlcumu.kelimeHataOrani(dogru: "kargo gelir", bulunan: "kargo yarın gelir") == 0.5)
    }

    @Test("Boş bulunan metin bütün kelimeleri hata sayar")
    func bosBulunan() {
        #expect(HizOlcumu.kelimeHataOrani(dogru: "kargo yarın gelir", bulunan: "") == 1)
    }

    @Test("Boş doğru metinde hata sıfırdır")
    func bosDogru() {
        #expect(HizOlcumu.kelimeHataOrani(dogru: "", bulunan: "kargo") == 0)
    }

    @Test("Tek sayıda değerin ortancası ortadakidir")
    func tekSayidaOrtanca() {
        #expect(HizOlcumu.ortanca([3.0, 1.0, 2.0]) == 2.0)
    }

    @Test("Çift sayıda değerin ortancası ortadaki ikisinin ortalamasıdır")
    func ciftSayidaOrtanca() {
        #expect(HizOlcumu.ortanca([4.0, 1.0, 2.0, 3.0]) == 2.5)
    }

    @Test("Boş listenin ortancası sıfırdır")
    func bosOrtanca() {
        #expect(HizOlcumu.ortanca([]) == 0)
    }

    @Test("Aynı yazılan metnin biçim farkı sıfırdır")
    func bicimFarkiYok() {
        #expect(HizOlcumu.bicimFarki(dogru: "Kolyeyi salı günü kargoya ver.", bulunan: "Kolyeyi salı günü kargoya ver.") == 0)
    }

    @Test("Cümle ortasına giren nokta ve büyük harf iki biçim farkıdır")
    func ortadakiNoktaVeBuyukHarf() {
        #expect(HizOlcumu.bicimFarki(dogru: "Kolyeyi salı günü kargoya ver.", bulunan: "Kolyeyi salı günü. Kargoya ver.") == 2)
    }

    @Test("Eksik kelime biçim farkı sayılmaz")
    func eksikKelimeBicimDegil() {
        #expect(HizOlcumu.bicimFarki(dogru: "Kolyeyi salı günü kargoya ver.", bulunan: "Kolyeyi günü kargoya ver.") == 0)
    }

    @Test("Boş metinde biçim farkı sıfırdır")
    func bosMetinBicim() {
        #expect(HizOlcumu.bicimFarki(dogru: "", bulunan: "Kargo yarın gelir.") == 0)
    }
}
