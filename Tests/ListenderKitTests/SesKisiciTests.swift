import Foundation
import Testing

@testable import ListenderKit

/// Bir çıkış cihazının sahte hali; susturma düğmesi ve seviyesi olup olmadığı testte seçilir.
private final class SahteCihazDurumu {
    var susturmaVar = true
    var seviyeVar = true
    var sessiz = false
    var seviye: Float32 = 0.3125
}

/// Cihazları kimlikle tutan sahte çıkış; her yazma olay listesine düşer.
private final class SahteCikis: CikisCihazi, @unchecked Sendable {
    var varsayilan: UInt32 = 130
    var cihazlar: [UInt32: SahteCihazDurumu] = [130: SahteCihazDurumu()]
    var yazmaHatasi: CikisCihaziHatasi?
    var olaylar: [String] = []

    var etkin: SahteCihazDurumu { cihazlar[varsayilan] ?? SahteCihazDurumu() }

    func varsayilanCihaz() throws(CikisCihaziHatasi) -> UInt32 { varsayilan }
    func susturmaVarMi(_ cihaz: UInt32) -> Bool { cihazlar[cihaz]?.susturmaVar ?? false }
    func sessizMi(_ cihaz: UInt32) throws(CikisCihaziHatasi) -> Bool { cihazlar[cihaz]?.sessiz ?? false }
    func seviyeVarMi(_ cihaz: UInt32) -> Bool { cihazlar[cihaz]?.seviyeVar ?? false }
    func seviye(_ cihaz: UInt32) throws(CikisCihaziHatasi) -> Float32 { cihazlar[cihaz]?.seviye ?? 0 }

    func sessizeAl(_ cihaz: UInt32, _ sessiz: Bool) throws(CikisCihaziHatasi) {
        if let yazmaHatasi { throw yazmaHatasi }
        cihazlar[cihaz]?.sessiz = sessiz
        olaylar.append(sessiz ? "sustur \(cihaz)" : "aç \(cihaz)")
    }

    func seviyeAyarla(_ cihaz: UInt32, _ seviye: Float32) throws(CikisCihaziHatasi) {
        if let yazmaHatasi { throw yazmaHatasi }
        cihazlar[cihaz]?.seviye = seviye
        olaylar.append("seviye \(cihaz) \(seviye)")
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

/// Kısıcıyı sahtelerle kurar; her çağrıdan sonra kuyruğun boşalmasını bekler.
private struct Duzenek {
    let ses = SahteCikis()
    let ayar = SahteAyar()
    let gunluk = SahteGunluk()
    let kuyruk = DispatchQueue(label: "listender.seskisici.test")
    let kisici: SesKisici

    init() {
        let ayar = self.ayar
        let gunluk = self.gunluk
        kisici = SesKisici(
            cihaz: ses, etkinMi: { ayar.acik }, kuyruk: kuyruk,
            gunluk: { gunluk.satirlar.append($0) })
    }

    func bas() {
        kisici.tusBasildi()
        kuyruk.sync {}
    }

    func birak() {
        kisici.tusBirakildi()
        kuyruk.sync {}
    }

    func kapan() {
        kisici.kapanirkenSesiAc()
    }
}

@Suite("SesKisici")
struct SesKisiciTests {

    @Test("Basınca varsayılan çıkış susturulur")
    func basincaSusturur() {
        let duzenek = Duzenek()

        duzenek.bas()

        #expect(duzenek.ses.olaylar == ["sustur 130"])
    }

    @Test("Bırakınca Listender'ın susturduğu çıkış açılır")
    func birakincaAcar() {
        let duzenek = Duzenek()

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.ses.olaylar == ["sustur 130", "aç 130"])
    }

    @Test("Ayar kapalıyken cihaza dokunulmaz")
    func ayarKapaliykenDokunmaz() {
        let duzenek = Duzenek()
        duzenek.ayar.acik = false

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.ses.olaylar.isEmpty)
    }

    @Test("Basılıyken ayar kapatılsa da kapatılan ses bırakınca açılır")
    func ayarArayaKapansaDaAcar() {
        let duzenek = Duzenek()

        duzenek.bas()
        duzenek.ayar.acik = false
        duzenek.birak()

        #expect(!duzenek.ses.etkin.sessiz)
    }

    @Test("Kullanıcının sessize aldığı cihaz susturulmaz")
    func zatenSessizCihazaDokunulmaz() {
        let duzenek = Duzenek()
        duzenek.ses.etkin.sessiz = true

        duzenek.bas()

        #expect(duzenek.ses.olaylar.isEmpty)
    }

    @Test("Kullanıcının sessize aldığı cihaz bırakınca açılmaz")
    func zatenSessizCihazAcilmaz() {
        let duzenek = Duzenek()
        duzenek.ses.etkin.sessiz = true

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.ses.etkin.sessiz)
    }

    @Test("Susturma düğmesi olmayan cihazda seviye sıfıra çekilir")
    func susturmasizCihazdaSeviyeSifirlanir() {
        let duzenek = Duzenek()
        duzenek.ses.etkin.susturmaVar = false

        duzenek.bas()

        #expect(duzenek.ses.olaylar == ["seviye 130 0.0"])
    }

    @Test("Seviyeyle kapatılan ses eski seviyesine birebir döner")
    func seviyeBirebirDoner() {
        let duzenek = Duzenek()
        duzenek.ses.etkin.susturmaVar = false
        duzenek.ses.etkin.seviye = 0.43749997

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.ses.etkin.seviye == 0.43749997)
    }

    @Test("Seviyesi zaten sıfır olan cihaza dokunulmaz")
    func sifirSeviyeliCihazaDokunulmaz() {
        let duzenek = Duzenek()
        duzenek.ses.etkin.susturmaVar = false
        duzenek.ses.etkin.seviye = 0

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.ses.olaylar.isEmpty)
    }

    @Test("Ne susturma ne seviye ayarı olan cihazda yalnız olay yazılır")
    func ayarsizCihazdaDokunulmaz() {
        let duzenek = Duzenek()
        duzenek.ses.etkin.susturmaVar = false
        duzenek.ses.etkin.seviyeVar = false

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.ses.olaylar.isEmpty)
        #expect(duzenek.gunluk.satirlar == ["ses kapatılamadı: çıkış cihazında susturma ve seviye ayarı yok"])
    }

    @Test("Susturma yazılamazsa bırakınca açma denenmez")
    func susturmaHatasindaAcmaYok() {
        let duzenek = Duzenek()
        duzenek.ses.yazmaHatasi = CikisCihaziHatasi(durumKodu: 560947818)   // '!obj'

        duzenek.bas()
        duzenek.ses.yazmaHatasi = nil
        duzenek.birak()

        #expect(duzenek.ses.olaylar.isEmpty)
    }

    @Test("Basılıyken çıkış cihazı değişirse bırakınca eski cihaz açılır")
    func cihazDegisinceEskisiAcilir() {
        let duzenek = Duzenek()
        duzenek.ses.cihazlar[106] = SahteCihazDurumu()

        duzenek.bas()
        duzenek.ses.varsayilan = 106
        duzenek.birak()

        #expect(duzenek.ses.olaylar == ["sustur 130", "aç 130"])
    }

    @Test("Bırakma kaçıp yeniden basılınca ikinci kez susturulmaz")
    func ikinciBasisSusturmaz() {
        let duzenek = Duzenek()

        duzenek.bas()
        duzenek.bas()

        #expect(duzenek.ses.olaylar == ["sustur 130"])
    }

    @Test("Basmadan gelen bırakma cihaza dokunmaz")
    func tekBasinaBirakmaDokunmaz() {
        let duzenek = Duzenek()

        duzenek.birak()

        #expect(duzenek.ses.olaylar.isEmpty)
    }

    @Test("Uygulama kapanırken basılı tuşun kapattığı ses açılır")
    func kapanirkenSesAcilir() {
        let duzenek = Duzenek()

        duzenek.bas()
        duzenek.kapan()

        #expect(!duzenek.ses.etkin.sessiz)
    }

    @Test("Kapanışta Listender'ın kapatmadığı sese dokunulmaz")
    func kapanirkenKapatilmayanaDokunulmaz() {
        let duzenek = Duzenek()
        duzenek.ses.etkin.sessiz = true

        duzenek.kapan()

        #expect(duzenek.ses.olaylar.isEmpty)
    }

    @Test("Log'a yalnız ses kapatıldı ve açıldı olayları yazılır")
    func logOlaylari() {
        let duzenek = Duzenek()

        duzenek.bas()
        duzenek.birak()

        #expect(duzenek.gunluk.satirlar == ["ses kapatıldı", "ses açıldı"])
    }

    @Test("Basış cihaz okunurken beklemeden döner")
    func basisBeklemez() {
        let duzenek = Duzenek()
        let birak = DispatchSemaphore(value: 0)
        duzenek.kuyruk.async { _ = birak.wait(timeout: .now() + 5) }

        duzenek.kisici.tusBasildi()
        let hemenSonra = duzenek.ses.olaylar
        birak.signal()
        duzenek.kuyruk.sync {}

        #expect(hemenSonra.isEmpty)
        #expect(duzenek.ses.olaylar == ["sustur 130"])
    }
}
