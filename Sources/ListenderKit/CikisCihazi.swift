import AudioToolbox
import CoreAudio

/// Çıkış cihazının ayarı okunamadı ya da yazılamadı; `durumKodu` CoreAudio'nun döndürdüğü `OSStatus`'tur.
public struct CikisCihaziHatasi: Error, Equatable {
    public let durumKodu: Int32

    public init(durumKodu: Int32) {
        self.durumKodu = durumKodu
    }
}

/// Varsayılan çıkış cihazının susturma düğmesine ve ses seviyesine erişen sınır
/// (gerçeği CoreAudio, testte sahte). Cihazlar CoreAudio nesne kimliğiyle anılır.
public protocol CikisCihazi: Sendable {
    /// Şu anki varsayılan çıkış cihazı. Okunamazsa `CikisCihaziHatasi` fırlatır.
    func varsayilanCihaz() throws(CikisCihaziHatasi) -> UInt32
    /// Cihazın ayarlanabilir susturma düğmesi var mı.
    func susturmaVarMi(_ cihaz: UInt32) -> Bool
    /// Cihaz sessize alınmış mı. Okunamazsa `CikisCihaziHatasi` fırlatır.
    func sessizMi(_ cihaz: UInt32) throws(CikisCihaziHatasi) -> Bool
    /// Susturma düğmesini açar ya da kapatır. Yazılamazsa `CikisCihaziHatasi` fırlatır.
    func sessizeAl(_ cihaz: UInt32, _ sessiz: Bool) throws(CikisCihaziHatasi)
    /// Cihazın ayarlanabilir ana ses seviyesi var mı.
    func seviyeVarMi(_ cihaz: UInt32) -> Bool
    /// Ana ses seviyesi (0...1). Okunamazsa `CikisCihaziHatasi` fırlatır.
    func seviye(_ cihaz: UInt32) throws(CikisCihaziHatasi) -> Float32
    /// Ana ses seviyesini yazar (0...1). Yazılamazsa `CikisCihaziHatasi` fırlatır.
    func seviyeAyarla(_ cihaz: UInt32, _ seviye: Float32) throws(CikisCihaziHatasi)
}

/// CoreAudio üstünden varsayılan çıkış cihazının susturma ve seviye ayarı.
///
/// Susturma `kAudioDevicePropertyMute`, seviye `kAudioHardwareServiceDeviceProperty_VirtualMainVolume`
/// ile, çıkış kapsamında ve ana öğede okunur; ikisi de izin istemez. Bluetooth hoparlörde
/// (THL-BTS-ONTS165) ve dahili hoparlörde ikisi de ayarlanabiliyor, ekran hoparlörlerinde
/// (HDMI, DisplayPort) ikisi de yok.
public struct CoreAudioCikisCihazi: CikisCihazi {

    public init() {}

    public func varsayilanCihaz() throws(CikisCihaziHatasi) -> UInt32 {
        var ozellik = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        return try oku(AudioObjectID(kAudioObjectSystemObject), &ozellik, ilkDeger: UInt32(0))
    }

    public func susturmaVarMi(_ cihaz: UInt32) -> Bool {
        ayarlanabilirMi(cihaz, kAudioDevicePropertyMute)
    }

    public func sessizMi(_ cihaz: UInt32) throws(CikisCihaziHatasi) -> Bool {
        var ozellik = cikisAdresi(kAudioDevicePropertyMute)
        return try oku(cihaz, &ozellik, ilkDeger: UInt32(0)) != 0
    }

    public func sessizeAl(_ cihaz: UInt32, _ sessiz: Bool) throws(CikisCihaziHatasi) {
        var ozellik = cikisAdresi(kAudioDevicePropertyMute)
        try yaz(cihaz, &ozellik, UInt32(sessiz ? 1 : 0))
    }

    public func seviyeVarMi(_ cihaz: UInt32) -> Bool {
        ayarlanabilirMi(cihaz, kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
    }

    public func seviye(_ cihaz: UInt32) throws(CikisCihaziHatasi) -> Float32 {
        var ozellik = cikisAdresi(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        return try oku(cihaz, &ozellik, ilkDeger: Float32(0))
    }

    public func seviyeAyarla(_ cihaz: UInt32, _ seviye: Float32) throws(CikisCihaziHatasi) {
        var ozellik = cikisAdresi(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        try yaz(cihaz, &ozellik, seviye)
    }

    private func cikisAdresi(_ secici: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: secici,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
    }

    private func ayarlanabilirMi(_ cihaz: UInt32, _ secici: AudioObjectPropertySelector) -> Bool {
        var ozellik = cikisAdresi(secici)
        guard AudioObjectHasProperty(cihaz, &ozellik) else { return false }

        var ayarlanabilir: DarwinBoolean = false
        let durum = AudioObjectIsPropertySettable(cihaz, &ozellik, &ayarlanabilir)
        return durum == noErr && ayarlanabilir.boolValue
    }

    private func oku<Deger: BitwiseCopyable>(
        _ nesne: AudioObjectID, _ ozellik: inout AudioObjectPropertyAddress, ilkDeger: Deger
    ) throws(CikisCihaziHatasi) -> Deger {
        var deger = ilkDeger
        var boyut = UInt32(MemoryLayout<Deger>.size)
        let durum = AudioObjectGetPropertyData(nesne, &ozellik, 0, nil, &boyut, &deger)
        guard durum == noErr else { throw CikisCihaziHatasi(durumKodu: durum) }
        return deger
    }

    private func yaz<Deger: BitwiseCopyable>(
        _ nesne: AudioObjectID, _ ozellik: inout AudioObjectPropertyAddress, _ deger: Deger
    ) throws(CikisCihaziHatasi) {
        var deger = deger
        let durum = AudioObjectSetPropertyData(
            nesne, &ozellik, 0, nil, UInt32(MemoryLayout<Deger>.size), &deger)
        guard durum == noErr else { throw CikisCihaziHatasi(durumKodu: durum) }
    }
}
