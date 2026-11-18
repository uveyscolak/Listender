import CoreAudio
import Foundation

/// CoreAudio'dan ses çıkaran süreçleri okur.
///
/// Varsayılan çıkış cihazının "çalışıyor" bayrağı bu iş için kullanılmaz: bazı
/// cihazlarda (Bluetooth hoparlör) hiçbir süreç ses çıkarmazken de açık kalıyor.
/// Süreç nesneleri (`kAudioHardwarePropertyProcessObjectList`, macOS 14.2+) izin
/// istemez; daha eski sistemde özellik okunamaz ve hata döner.
public struct CoreAudioSesCikisi: SesCikisiOkuyucu {

    public init() {}

    public func sesCikaranSurecler() throws(SesCikisiOkunamadi) -> [SesCikaranSurec] {
        var cikanlar: [SesCikaranSurec] = []
        for surec in try surecNesneleri() {
            do {
                guard try tamsayi(surec, kAudioProcessPropertyIsRunningOutput) != 0 else { continue }
                let pid = pid_t(bitPattern: try tamsayi(surec, kAudioProcessPropertyPID))
                cikanlar.append(SesCikaranSurec(pid: pid, paketKimligi: try paketKimligi(surec)))
            } catch where error.durumKodu == kAudioHardwareBadObjectError {
                // Süreç liste okunduktan sonra kapandı; artık ses çıkarmıyor.
                continue
            }
        }
        return cikanlar
    }

    private func adres(_ secici: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: secici,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
    }

    private func surecNesneleri() throws(SesCikisiOkunamadi) -> [AudioObjectID] {
        let sistem = AudioObjectID(kAudioObjectSystemObject)
        var ozellik = adres(kAudioHardwarePropertyProcessObjectList)
        var boyut: UInt32 = 0
        let boyutDurumu = AudioObjectGetPropertyDataSize(sistem, &ozellik, 0, nil, &boyut)
        guard boyutDurumu == noErr else { throw SesCikisiOkunamadi(durumKodu: boyutDurumu) }

        var nesneler = [AudioObjectID](
            repeating: 0, count: Int(boyut) / MemoryLayout<AudioObjectID>.size)
        let durum = AudioObjectGetPropertyData(sistem, &ozellik, 0, nil, &boyut, &nesneler)
        guard durum == noErr else { throw SesCikisiOkunamadi(durumKodu: durum) }
        return Array(nesneler.prefix(Int(boyut) / MemoryLayout<AudioObjectID>.size))
    }

    private func tamsayi(
        _ nesne: AudioObjectID, _ secici: AudioObjectPropertySelector
    ) throws(SesCikisiOkunamadi) -> UInt32 {
        var ozellik = adres(secici)
        var deger: UInt32 = 0
        var boyut = UInt32(MemoryLayout<UInt32>.size)
        let durum = AudioObjectGetPropertyData(nesne, &ozellik, 0, nil, &boyut, &deger)
        guard durum == noErr else { throw SesCikisiOkunamadi(durumKodu: durum) }
        return deger
    }

    private func paketKimligi(_ nesne: AudioObjectID) throws(SesCikisiOkunamadi) -> String {
        var ozellik = adres(kAudioProcessPropertyBundleID)
        var deger: Unmanaged<CFString>?
        var boyut = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let durum = AudioObjectGetPropertyData(nesne, &ozellik, 0, nil, &boyut, &deger)
        guard durum == noErr else { throw SesCikisiOkunamadi(durumKodu: durum) }
        // Paket kimliği olmayan süreçte (komut satırı aracı) CoreAudio boş değer döner.
        return (deger?.takeRetainedValue() as String?) ?? ""
    }
}
