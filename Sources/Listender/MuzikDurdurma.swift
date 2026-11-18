import AppKit
import ListenderKit

/// Sistemin oynat/durdur medya tuşunu (`NX_KEYTYPE_PLAY`) gönderir.
///
/// Tuş, klavyedeki ▶︎❙❙ tuşu gibi "Şimdi Çalan" uygulamaya gider. Olay göndermek
/// Erişilebilirlik izni ister; Listender'da o izin metni yazmak için zaten var.
struct SistemMedyaTusu: MedyaTusuGonderici {

    private static let oynatDurdurTusu = 16          // NX_KEYTYPE_PLAY (IOKit ev_keymap.h)
    private static let medyaTusuAltTuru: Int16 = 8   // NX_SUBTYPE_AUX_CONTROL_BUTTONS
    private static let basildiDurumu = 0xA           // NX_KEYDOWN
    private static let birakildiDurumu = 0xB         // NX_KEYUP

    func oynatDurdurGonder() {
        for durum in [Self.basildiDurumu, Self.birakildiDurumu] {
            let olay = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(durum << 8)),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: Self.medyaTusuAltTuru,
                data1: (Self.oynatDurdurTusu << 16) | (durum << 8),
                data2: -1)
            olay?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}

/// Menüdeki "Kayıtta müziği durdur" satırı; tıklanınca ayarı açıp kapatır ve tikini günceller.
final class MuzikDurdurmaOgesi: NSMenuItem {

    init() {
        super.init(title: "Kayıtta müziği durdur", action: #selector(degistir), keyEquivalent: "")
        // Hedef zayıf tutulur; öğeyi menü tuttuğu için kendisi hedef olabilir.
        target = self
        tikiGuncelle()
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
    }

    @objc private func degistir() {
        KullaniciAyarlari.kayittaMuzigiDurdur.toggle()
        tikiGuncelle()
    }

    private func tikiGuncelle() {
        state = KullaniciAyarlari.kayittaMuzigiDurdur ? .on : .off
    }
}
