import AppKit
import ListenderKit

/// Menüdeki "Kayıtta sesi kıs" satırı; tıklanınca ayarı açıp kapatır ve tikini günceller.
final class SesKismaOgesi: NSMenuItem {

    init() {
        super.init(title: "Kayıtta sesi kıs", action: #selector(degistir), keyEquivalent: "")
        // Hedef zayıf tutulur; öğeyi menü tuttuğu için kendisi hedef olabilir.
        target = self
        tikiGuncelle()
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
    }

    @objc private func degistir() {
        KullaniciAyarlari.kayittaSesiKis.toggle()
        tikiGuncelle()
    }

    private func tikiGuncelle() {
        state = KullaniciAyarlari.kayittaSesiKis ? .on : .off
    }
}
