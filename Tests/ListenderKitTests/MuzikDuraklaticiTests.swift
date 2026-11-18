import Foundation
import Testing

@testable import ListenderKit

/// Ses çıkaran süreç listesini testin verdiği gibi döndüren sahte okuyucu.
private final class SahteSesCikisi: SesCikisiOkuyucu, @unchecked Sendable {
    var surecler: [SesCikaranSurec] = []
    var hata: SesCikisiOkunamadi?

    func sesCikaranSurecler() throws(SesCikisiOkunamadi) -> [SesCikaranSurec] {
        if let hata { throw hata }
        return surecler
    }
}

/// Kaç kez oynat/durdur tuşu gönderildiğini sayan sahte gönderici.
private final class SahteMedyaTusu: MedyaTusuGonderici, @unchecked Sendable {
    var gonderimSayisi = 0

    func oynatDurdurGonder() {
        gonderimSayisi += 1
    }
}

/// Menü ayarının testteki karşılığı.
private final class SahteAyar: @unchecked Sendable {
    var acik = true
}

/// Gerçek log dosyası yerine satırları biriktiren günlük.
private final class SahteGunluk: @unchecked Sendable {
    var satirlar: [String] = []
}

private let chrome = SesCikaranSurec(pid: 1162, paketKimligi: "com.google.Chrome.helper")
private let uyariSesi = SesCikaranSurec(pid: 43773, paketKimligi: "systemsoundserverd")
private let zoom = SesCikaranSurec(pid: 900, paketKimligi: "us.zoom.xos")

/// Duraklatıcıyı sahtelerle kurar; her çağrıdan sonra `bekle()` kuyruğun boşalmasını bekler.
private struct Duzenek {
    let cikis = SahteSesCikisi()
    let tus = SahteMedyaTusu()
    let ayar = SahteAyar()
    let gunluk = SahteGunluk()
    let kuyruk = DispatchQueue(label: "listender.muzik.test")
    let duraklatici: MuzikDuraklatici

    init() {
        let ayar = self.ayar
        let gunluk = self.gunluk
        duraklatici = MuzikDuraklatici(
            okuyucu: cikis, gonderici: tus, etkinMi: { ayar.acik }, kuyruk: kuyruk,
            gunluk: { gunluk.satirlar.append($0) })
    }

    func bas() {
        duraklatici.tusBasildi()
        kuyruk.sync {}
    }

    func birak() {
        duraklatici.tusBirakildi()
        kuyruk.sync {}
    }
}

@Suite("MuzikDuraklatici")
struct MuzikDuraklaticiTests {

    @Test("Müzik çalarken basınca oynat/durdur tuşu bir kez gönderilir")
    func calarkenBasincaDurdurur() {
        let duzenek = Duzenek()
        duzenek.cikis.surecler = [chrome]

        duzenek.bas()

        #expect(duzenek.tus.gonderimSayisi == 1)
    }

    @Test("Kendi durdurduğu müzik bırakınca yeniden tuşla sürdürülür")
    func birakincaDevamEttirir() {
        let duzenek = Duzenek()
        duzenek.cikis.surecler = [chrome]

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.tus.gonderimSayisi == 2)
    }

    @Test("Müzik çalmıyorken bas-bırak hiç tuş göndermez")
    func calmiyorkenDokunmaz() {
        let duzenek = Duzenek()

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.tus.gonderimSayisi == 0)
    }

    @Test("Ayar kapalıyken müzik çalsa da tuş gönderilmez")
    func ayarKapaliykenDokunmaz() {
        let duzenek = Duzenek()
        duzenek.cikis.surecler = [chrome]
        duzenek.ayar.acik = false

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.tus.gonderimSayisi == 0)
    }

    @Test("Basılıyken ayar kapatılsa da kendi durdurduğu müzik bırakınca sürdürülür")
    func ayarArayaKapansaDaDevamEttirir() {
        let duzenek = Duzenek()
        duzenek.cikis.surecler = [chrome]

        duzenek.bas()
        duzenek.ayar.acik = false
        duzenek.birak()

        #expect(duzenek.tus.gonderimSayisi == 2)
    }

    @Test("Medya listesinde olmayan süreçlerin sesi müzik sayılmaz")
    func medyaDisiSesDokunmaz() {
        let duzenek = Duzenek()
        duzenek.cikis.surecler = [uyariSesi, zoom]

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.tus.gonderimSayisi == 0)
    }

    @Test("Medya dışı sesin yanında medya da çalıyorsa durdurur")
    func karisikSesteDurdurur() {
        let duzenek = Duzenek()
        duzenek.cikis.surecler = [uyariSesi, chrome]

        duzenek.bas()

        #expect(duzenek.tus.gonderimSayisi == 1)
    }

    @Test("Bırakma kaçıp yeniden basılınca akış hâlâ açık olsa da tuş ikinci kez gönderilmez")
    func ikinciBasisDokunmaz() {
        let duzenek = Duzenek()
        duzenek.cikis.surecler = [chrome]

        duzenek.bas()
        duzenek.bas()

        #expect(duzenek.tus.gonderimSayisi == 1)
    }

    @Test("Bırakmadan sonraki yeni basış müziği yeniden durdurur")
    func yeniBasisYenidenDurdurur() {
        let duzenek = Duzenek()
        duzenek.cikis.surecler = [chrome]

        duzenek.bas()
        duzenek.birak()
        duzenek.bas()

        #expect(duzenek.tus.gonderimSayisi == 3)
    }

    @Test("Basmadan gelen bırakma tuş göndermez")
    func tekBasinaBirakmaDokunmaz() {
        let duzenek = Duzenek()
        duzenek.cikis.surecler = [chrome]

        duzenek.birak()

        #expect(duzenek.tus.gonderimSayisi == 0)
    }

    @Test("Ses çıkışı okunamazsa tuş gönderilmez")
    func okunamazsaDokunmaz() {
        let duzenek = Duzenek()
        duzenek.cikis.hata = SesCikisiOkunamadi(durumKodu: 2003332927)   // 'who?'

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.tus.gonderimSayisi == 0)
    }

    @Test("Log'a yalnız durdurma ve devam ettirme olayları yazılır")
    func logOlaylari() {
        let duzenek = Duzenek()
        duzenek.cikis.surecler = [uyariSesi, chrome]

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.gunluk.satirlar == [
            "müzik durduruldu: com.google.Chrome.helper",
            "müzik devam ettirildi",
        ])
    }

    @Test("Basış ses çıkışı okunurken beklemeden döner")
    func basisBeklemez() {
        let duzenek = Duzenek()
        let birak = DispatchSemaphore(value: 0)
        duzenek.kuyruk.async { _ = birak.wait(timeout: .now() + 5) }
        duzenek.cikis.surecler = [chrome]

        duzenek.duraklatici.tusBasildi()
        let hemenSonra = duzenek.tus.gonderimSayisi
        birak.signal()
        duzenek.kuyruk.sync {}

        #expect(hemenSonra == 0)
        #expect(duzenek.tus.gonderimSayisi == 1)
    }

    @Test(
        "Medya listesindeki kimlik ve alt kimlikleri medya sayılır",
        arguments: [
            "com.google.Chrome", "com.google.Chrome.helper", "com.apple.WebKit.GPU",
            "com.apple.Safari", "com.spotify.client", "com.apple.Music", "com.apple.podcasts",
        ])
    func medyaKimlikleri(paketKimligi: String) {
        #expect(MuzikDuraklatici.medyaMi(paketKimligi))
    }

    @Test(
        "Listede olmayan ya da yalnız harfleri benzeyen kimlik medya sayılmaz",
        arguments: ["", "systemsoundserverd", "us.zoom.xos", "com.apple.MusicRecognition", "com.google"])
    func medyaDisiKimlikler(paketKimligi: String) {
        #expect(!MuzikDuraklatici.medyaMi(paketKimligi))
    }
}
