import Foundation

/// Kayıt tuşu basılıyken varsayılan çıkış cihazının sesini kapatır, bırakınca yalnız
/// kendi kapattığı sesi eski haline açar.
///
/// Ses susturma düğmesiyle, cihazda düğme yoksa seviye sıfıra çekilerek kapatılır.
/// Kullanıcının zaten kapattığı sese dokunulmaz ve sonra açılmaz. Basılıyken varsayılan
/// cihaz değişirse bırakınca kapatılan eski cihaz açılır, yenisine dokunulmaz. İş kendi
/// seri kuyruğunda yürür, ana akışı (kaydın başlaması) bekletmez.
public final class SesKisici: @unchecked Sendable {

    private let cihaz: CikisCihazi
    private let etkinMi: @Sendable () -> Bool
    private let kuyruk: DispatchQueue
    private let gunluk: @Sendable (String) -> Void
    /// Listender'ın kapattığı sesin cihazı ve nasıl kapatıldığı; açılınca `nil`. Yalnız `kuyruk` üstünde.
    private var kapatilanSes: (cihaz: UInt32, yol: KapatmaYolu)?

    private enum KapatmaYolu {
        case susturma
        case seviye(eski: Float32)
    }

    /// - Parameters:
    ///   - cihaz: varsayılan çıkış cihazının susturma ve seviye ayarı.
    ///   - etkinMi: menüdeki ayar; tuşa basıldığı anda okunur.
    ///   - kuyruk: işin yürüdüğü seri kuyruk.
    ///   - gunluk: olay satırını yazar (testte gerçek log dosyasına yazılmasın diye verilir).
    public init(
        cihaz: CikisCihazi,
        etkinMi: @escaping @Sendable () -> Bool = { KullaniciAyarlari.kayittaSesiKis },
        kuyruk: DispatchQueue = DispatchQueue(label: "listender.seskisici"),
        gunluk: @escaping @Sendable (String) -> Void = { Gunluk.yaz($0) }
    ) {
        self.cihaz = cihaz
        self.etkinMi = etkinMi
        self.kuyruk = kuyruk
        self.gunluk = gunluk
    }

    /// Kayıt tuşu basıldı: ayar açıksa varsayılan çıkışın sesini kapatır. Hemen döner.
    public func tusBasildi() {
        kuyruk.async { self.sesiKapat() }
    }

    /// Kayıt tuşu bırakıldı: Listender'ın kapattığı sesi eski haline açar. Hemen döner.
    public func tusBirakildi() {
        kuyruk.async { self.sesiAc() }
    }

    /// Uygulama kapanıyor: Listender'ın kapattığı ses hâlâ kapalıysa açar ve bitince döner.
    public func kapanirkenSesiAc() {
        kuyruk.sync { self.sesiAc() }
    }

    private func sesiKapat() {
        // Bırakma kaçtıysa ses zaten bizim elimizle kapalıdır; eski durum korunur.
        guard kapatilanSes == nil, etkinMi() else { return }

        do {
            let hedef = try cihaz.varsayilanCihaz()

            if cihaz.susturmaVarMi(hedef) {
                if try cihaz.sessizMi(hedef) { return }
                try cihaz.sessizeAl(hedef, true)
                kapatilanSes = (hedef, .susturma)
                gunluk("ses kapatıldı")
                return
            }

            if cihaz.seviyeVarMi(hedef) {
                let eskiSeviye = try cihaz.seviye(hedef)
                if eskiSeviye == 0 { return }
                try cihaz.seviyeAyarla(hedef, 0)
                kapatilanSes = (hedef, .seviye(eski: eskiSeviye))
                gunluk("ses kapatıldı")
                return
            }

            gunluk("ses kapatılamadı: çıkış cihazında susturma ve seviye ayarı yok")
        } catch {
            gunluk("ses kapatılamadı (OSStatus \(error.durumKodu))")
        }
    }

    /// Listender'ın kapattığı sesi, kapattığı cihazda eski haline getirir; başka cihaza dokunmaz.
    private func sesiAc() {
        guard let (hedef, yol) = kapatilanSes else { return }
        kapatilanSes = nil

        do {
            switch yol {
            case .susturma:
                try cihaz.sessizeAl(hedef, false)
            case .seviye(let eskiSeviye):
                try cihaz.seviyeAyarla(hedef, eskiSeviye)
            }
            gunluk("ses açıldı")
        } catch {
            gunluk("ses açılamadı (OSStatus \(error.durumKodu))")
        }
    }
}
