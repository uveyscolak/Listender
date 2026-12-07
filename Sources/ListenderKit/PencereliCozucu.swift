import Foundation

/// Uzun kaydı, kayıt sürerken WhisperKit'in kendi 30 sn'lik pencere sırasıyla arka planda çözer;
/// tuş bırakılınca yalnız son, yarım pencere çözülür ve metin tek seferlik yolla aynı kurulur.
///
/// Pencereler sırayla çözülür, çünkü her pencerenin başlangıcı bir öncekinin sonucuna bağlıdır;
/// aynı anda iki çözme koşmaz. O ana kadar düzeltme tuşuna basılmışsa pencere kelime zaman
/// damgalarıyla çözülür.
public final class PencereliCozucu: @unchecked Sendable {

    /// Pencere çözme işlevleri; uygulamada `Cozumleyici`, testte sahte çözücü verilir.
    public struct Cozme: Sendable {
        /// Ham ses, pencere başlangıcı, kelime zamanları.
        public var pencere: @Sendable ([Float], Int, Bool) async throws -> Cozumleyici.PencereSonucu
        /// Kaydın tamamı, kalanın başlangıcı, kelime zamanları.
        public var kalan: @Sendable ([Float], Int, Bool) async throws -> Cozumleyici.PencereSonucu
        /// Pencerelerin sonuçlarından metin.
        public var metin: @Sendable ([Cozumleyici.PencereSonucu]) -> String

        public init(
            pencere: @escaping @Sendable ([Float], Int, Bool) async throws -> Cozumleyici.PencereSonucu,
            kalan: @escaping @Sendable ([Float], Int, Bool) async throws -> Cozumleyici.PencereSonucu,
            metin: @escaping @Sendable ([Cozumleyici.PencereSonucu]) -> String
        ) {
            self.pencere = pencere
            self.kalan = kalan
            self.metin = metin
        }

        /// Uygulamanın çözücüsüyle kurulan işlevler.
        public static func cozumleyiciyle(_ cozumleyici: Cozumleyici) -> Cozme {
            Cozme(
                pencere: { try await cozumleyici.pencereCoz($0, baslangic: $1, kelimeZamanlari: $2) },
                kalan: { try await cozumleyici.kalaniCoz($0, baslangic: $1, kelimeZamanlari: $2) },
                metin: { cozumleyici.pencereMetni($0) })
        }
    }

    /// Pencere pencere çözmenin sonucu.
    public struct Sonuc: Sendable {
        public var metin: String
        /// Kayıt sürerken çözülen pencere sayısı.
        public var pencereSayisi: Int
    }

    private let coz: Cozme
    private let gerekenOrnek: Int
    private let pencereOrnek: Int
    private let kilit = NSLock()
    private var ses: [Float] = []
    private var basislar: [Double] = []
    private var siradakiBaslangic = 0
    private var cozulenler: [Cozumleyici.PencereSonucu] = []
    private var hata: Error?
    private var surenCozme: Task<Void, Never>?

    /// `gerekenOrnek`: pencere çözmeye başlamak için gereken ses; uygulamada `Cozumleyici.pencereGerekenOrnek`.
    /// `pencereOrnek`: bir pencerenin en çok kapsadığı ses; içine basış düşen pencere damgalı çözülür.
    public init(
        gerekenOrnek: Int = Cozumleyici.pencereGerekenOrnek,
        pencereOrnek: Int = Int(Ayarlar.ornekleme * Ayarlar.pencereSaniye),
        coz: Cozme
    ) {
        self.gerekenOrnek = gerekenOrnek
        self.pencereOrnek = pencereOrnek
        self.coz = coz
    }

    /// Kayda yeni gelen 16 kHz mono örnekleri ekler; yeterli ses birikmişse sıradaki pencereyi çözmeye yollar.
    /// Kaydın ilk örneğinden başlayarak, sırayla ve tek thread'den çağrılmalıdır.
    public func ornekEkle(_ ornekler: [Float]) {
        kilit.lock()
        defer { kilit.unlock() }

        ses.append(contentsOf: ornekler)
        pencereyiYollaGerekirse()
    }

    /// Düzeltme tuşu basışını kaydeder; an, kaydın başından saniyedir.
    public func basisEkle(_ an: Double) {
        kilit.lock()
        defer { kilit.unlock() }
        basislar.append(an)
    }

    /// Tuş bırakılınca çağrılır: süren pencereyi bekler, kalanı çözer ve metni kurar.
    ///
    /// Kısa kayıtta hiç pencere çözülmemiştir; o zaman kaydın tamamı tek pencere gibi kalan olarak çözülür.
    ///
    /// - Parameter tumSes: Kaydın tamamı; `ornekEkle` ile verilenlerle aynı olmalı.
    /// - Throws: Bir pencerenin ya da kalanın çözmesi hata verdiyse o hata.
    public func bitir(tumSes: [Float]) async throws -> Sonuc {
        // Biten pencere, birikmiş ses yetiyorsa sıradakini yollar; zincir bitene kadar beklenir.
        while let suren = surenCozmeyiOku() {
            await suren.value
        }

        let (oncekiHata, baslangic, basisListesi) = kilit.withLock { (hata, siradakiBaslangic, basislar.sorted()) }
        if let oncekiHata { throw oncekiHata }
        let zamanli = basisListesi.contains { $0 * Ayarlar.ornekleme >= Double(baslangic) }

        let kalan = try await coz.kalan(tumSes, baslangic, zamanli)

        let pencereler = kilit.withLock { cozulenler }
        let hepsi = pencereler + [kalan]

        let metin: String
        if basisListesi.isEmpty {
            metin = coz.metin(hepsi)
        } else {
            metin = Duzeltici.birlestir(Duzeltici.bolumlereAyir(Self.zamanEkseni(hepsi), basislar: basisListesi))
        }
        return Sonuc(metin: metin, pencereSayisi: pencereler.count)
    }

    /// Pencereleri kaydın zaman ekseninde tek listeye dizer: damgalı pencere kelimeleriyle,
    /// damgasız pencere segment başına bir öğeyle girer.
    public static func zamanEkseni(_ pencereler: [Cozumleyici.PencereSonucu]) -> [Cozumleyici.ZamanliKelime] {
        pencereler.flatMap { $0.kelimeler.isEmpty ? $0.segmentler : $0.kelimeler }
    }

    /// Kilit altında çağrılır. Çözme sürmüyorsa ve sıradaki pencere için yeterli ses varsa onu yollar.
    private func pencereyiYollaGerekirse() {
        guard surenCozme == nil, hata == nil, ses.count - siradakiBaslangic >= gerekenOrnek else { return }

        let baslangic = siradakiBaslangic
        let anlik = ses
        let coz = self.coz
        // İçine basış düşen pencere damgalı çözülür. Pencere en çok 30 sn kapsar ve ses 31,5 sn
        // birikince yollanır; aralığındaki basış o ana kadar bilinir.
        let pencereSonu = Double(baslangic + pencereOrnek)
        let zamanli = basislar.contains { $0 * Ayarlar.ornekleme >= Double(baslangic) && $0 * Ayarlar.ornekleme < pencereSonu }

        surenCozme = Task { [weak self] in
            do {
                let sonuc = try await coz.pencere(anlik, baslangic, zamanli)
                self?.pencereBitti(sonuc)
            } catch {
                self?.hataKaydet(error)
            }
        }
    }

    private func surenCozmeyiOku() -> Task<Void, Never>? {
        kilit.withLock { surenCozme }
    }

    private func pencereBitti(_ sonuc: Cozumleyici.PencereSonucu) {
        kilit.lock()
        defer { kilit.unlock() }
        cozulenler.append(sonuc)
        siradakiBaslangic = sonuc.sonrakiBaslangic ?? ses.count
        surenCozme = nil
        pencereyiYollaGerekirse()
    }

    private func hataKaydet(_ yeniHata: Error) {
        kilit.lock()
        defer { kilit.unlock() }
        hata = yeniHata
        surenCozme = nil
    }
}
