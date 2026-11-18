import Foundation

/// Ses çıkaran bir istemci süreç.
public struct SesCikaranSurec: Equatable, Sendable {
    public let pid: pid_t
    public let paketKimligi: String

    public init(pid: pid_t, paketKimligi: String) {
        self.pid = pid
        self.paketKimligi = paketKimligi
    }
}

/// Ses çıkışı okunamadı; `durumKodu` CoreAudio'nun döndürdüğü `OSStatus`'tur.
public struct SesCikisiOkunamadi: Error, Equatable {
    public let durumKodu: Int32

    public init(durumKodu: Int32) {
        self.durumKodu = durumKodu
    }
}

/// Şu an ses çıkaran süreçleri okuyan sınır (gerçeği CoreAudio, testte sahte).
public protocol SesCikisiOkuyucu: Sendable {
    /// Çıkış akışı açık olan süreçler. Liste okunamazsa `SesCikisiOkunamadi` fırlatır.
    func sesCikaranSurecler() throws(SesCikisiOkunamadi) -> [SesCikaranSurec]
}

/// Sistemin oynat/durdur medya tuşunu gönderen sınır (gerçeği AppKit, testte sahte).
public protocol MedyaTusuGonderici: Sendable {
    /// Oynat/durdur tuşunu bir kez basıp bırakır; tuş "Şimdi Çalan" uygulamaya gider.
    func oynatDurdurGonder()
}

/// Kayıt tuşu basılıyken çalan müziği durdurur, bırakılınca yalnız kendi durdurduğunu sürdürür.
///
/// Karar: tuşa basılınca ayar açıksa ve medya listesindeki bir süreç ses çıkarıyorsa
/// medya tuşu gönderilir ve "ben durdurdum" hatırlanır; tuş bırakılınca yalnız bu
/// durumda tuş yeniden gönderilir. İş kendi seri kuyruğunda yürür, ana akışı
/// (kaydın başlaması) bekletmez.
public final class MuzikDuraklatici: @unchecked Sendable {

    /// Ses çıkarınca "müzik çalıyor" sayılan paket kimlikleri; alt kimlikler
    /// (`com.google.Chrome.helper`, `com.apple.WebKit.GPU`) da sayılır.
    public static let medyaPaketleri = [
        "com.google.Chrome",
        "com.apple.Safari",
        "com.apple.WebKit",
        "com.spotify.client",
        "com.apple.Music",
        "com.apple.podcasts",
    ]

    private let okuyucu: SesCikisiOkuyucu
    private let gonderici: MedyaTusuGonderici
    private let etkinMi: @Sendable () -> Bool
    private let kuyruk: DispatchQueue
    private let gunluk: @Sendable (String) -> Void
    /// Yalnız `kuyruk` üstünde okunur ve yazılır.
    private var durdurdum = false

    /// - Parameters:
    ///   - okuyucu: ses çıkaran süreçleri verir.
    ///   - gonderici: oynat/durdur tuşunu gönderir.
    ///   - etkinMi: menüdeki ayar; tuşa basıldığı anda okunur.
    ///   - kuyruk: işin yürüdüğü seri kuyruk.
    ///   - gunluk: olay satırını yazar (testte gerçek log dosyasına yazılmasın diye verilir).
    public init(
        okuyucu: SesCikisiOkuyucu,
        gonderici: MedyaTusuGonderici,
        etkinMi: @escaping @Sendable () -> Bool = { KullaniciAyarlari.kayittaMuzigiDurdur },
        kuyruk: DispatchQueue = DispatchQueue(label: "listender.muzik"),
        gunluk: @escaping @Sendable (String) -> Void = { Gunluk.yaz($0) }
    ) {
        self.okuyucu = okuyucu
        self.gonderici = gonderici
        self.etkinMi = etkinMi
        self.kuyruk = kuyruk
        self.gunluk = gunluk
    }

    /// Kayıt tuşu basıldı: ayar açıksa ve medya çalıyorsa durdurur. Hemen döner.
    public func tusBasildi() {
        kuyruk.async { self.durdurGerekirse() }
    }

    /// Kayıt tuşu bırakıldı: yalnız bu sınıf durdurduysa müziği sürdürür. Hemen döner.
    public func tusBirakildi() {
        kuyruk.async { self.devamEttirGerekirse() }
    }

    /// Paket kimliği medya listesindeki bir kimliğe eşit ya da onun alt kimliği mi.
    public static func medyaMi(_ paketKimligi: String) -> Bool {
        medyaPaketleri.contains { paketKimligi == $0 || paketKimligi.hasPrefix($0 + ".") }
    }

    private func durdurGerekirse() {
        // Bırakma kaçtıysa müzik zaten bizim elimizle durmuştur; Chrome akışı
        // duraklatmadan sonra ~10 sn açık kaldığı için yeniden bakmak müziği başlatırdı.
        guard !durdurdum, etkinMi() else { return }

        let cikanlar: [SesCikaranSurec]
        do {
            cikanlar = try okuyucu.sesCikaranSurecler()
        } catch {
            // Neyin çaldığı bilinmeden tuş gönderilmez: kapalı müziği başlatabilir.
            gunluk("müzik durdurulmadı: ses çıkışı okunamadı (OSStatus \(error.durumKodu))")
            return
        }

        let medyalar = cikanlar.filter { Self.medyaMi($0.paketKimligi) }
        guard !medyalar.isEmpty else { return }

        gonderici.oynatDurdurGonder()
        durdurdum = true
        let kimlikler = Set(medyalar.map(\.paketKimligi)).sorted().joined(separator: ", ")
        gunluk("müzik durduruldu: \(kimlikler)")
    }

    private func devamEttirGerekirse() {
        guard durdurdum else { return }

        gonderici.oynatDurdurGonder()
        durdurdum = false
        gunluk("müzik devam ettirildi")
    }
}
