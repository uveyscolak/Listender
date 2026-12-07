import Foundation

/// Kayıt sürerken `ParcaKesici`'nin kestiği parçaları sırayla arka planda çözer; tuş bırakılınca
/// son parçayı çözüp bütün parçaların metnini kaydın zaman ekseninde birleştirir.
///
/// Parçalar tek tek ve sırayla çözülür; aynı anda iki çözme koşmaz. İçine düzeltme tuşu basışı
/// düşen parça kelime zaman damgalarıyla, öteki parçalar damgasız çözülür.
public final class ParcaliCozucu: @unchecked Sendable {

    /// Bir sesi çözen işlev; ikinci girdi kelime zaman damgası istenip istenmediğidir.
    public typealias Cozme = @Sendable ([Float], Bool) async throws -> Cozumleyici.Sonuc

    /// Çözülmüş bir parça; saatler kaydın başından saniyedir.
    public struct CozulmusParca: Sendable {
        /// Parçanın kayıttaki başlangıcı; parçanın kelime saatleri buna eklenir.
        public var baslangic: Double
        /// Parçada konuşmanın başladığı ve bittiği an; damgasız parçanın zaman eksenindeki yeri.
        public var konusmaBasi: Double
        public var konusmaSonu: Double
        public var metin: String
        /// Parçanın kendi saatleriyle kelimeleri; damgasız çözülen parçada boştur.
        public var kelimeler: [Cozumleyici.ZamanliKelime]

        public init(baslangic: Double, konusmaBasi: Double, konusmaSonu: Double,
                    metin: String, kelimeler: [Cozumleyici.ZamanliKelime]) {
            self.baslangic = baslangic
            self.konusmaBasi = konusmaBasi
            self.konusmaSonu = konusmaSonu
            self.metin = metin
            self.kelimeler = kelimeler
        }
    }

    /// Parçalı çözmenin sonucu: birleşmiş metin ve kaç parçaya kesildiği.
    public struct Sonuc: Sendable {
        public var metin: String
        public var parcaSayisi: Int
    }

    private let coz: Cozme
    private let kilit = NSLock()
    private var kesici: ParcaKesici
    private var ses: [Float] = []
    private var basislar: [Double] = []
    private var parcaBasi = 0
    private var parcaSayisi = 0
    private var cozulenler: [CozulmusParca] = []
    private var hata: Error?
    /// Sıradaki son çözme; yeni parça bunun bitmesini bekler.
    private var sonCozme: Task<Void, Never>?

    public init(esikler: ParcaKesici.Esikler = .varsayilan, coz: @escaping Cozme) {
        self.kesici = ParcaKesici(esikler: esikler)
        self.coz = coz
    }

    /// Kayda yeni gelen 16 kHz mono örnekleri ekler; durak görülürse parçayı çözmeye yollar.
    /// Kaydın ilk örneğinden başlayarak, sırayla ve tek thread'den çağrılmalıdır.
    public func ornekEkle(_ ornekler: [Float]) {
        kilit.lock()
        defer { kilit.unlock() }

        ses.append(contentsOf: ornekler)
        for kesim in kesici.ekle(ornekler) {
            parcayiYolla(bitis: kesim)
        }
    }

    /// Düzeltme tuşu basışını kaydeder; an, kaydın başından saniyedir.
    public func basisEkle(_ an: Double) {
        kilit.lock()
        defer { kilit.unlock() }
        basislar.append(an)
    }

    /// Tuş bırakılınca çağrılır: süren çözmeyi bekler, son parçayı çözer ve metni birleştirir.
    ///
    /// - Returns: Kayıt hiç kesilmediyse nil; kayıt o zaman bugünkü tek seferlik yoldan çözülür.
    /// - Throws: Parçalardan birinin çözmesi hata verdiyse o hata.
    public func bitir() async throws -> Sonuc? {
        kilit.lock()
        guard !kesici.kesimler.isEmpty else {
            kilit.unlock()
            return nil
        }
        if ses.count > parcaBasi {
            parcayiYolla(bitis: ses.count)
        }
        let bekle = sonCozme
        kilit.unlock()

        await bekle?.value

        kilit.lock()
        defer { kilit.unlock() }
        if let hata { throw hata }
        return Sonuc(
            metin: Self.metniBirlestir(cozulenler, basislar: basislar),
            parcaSayisi: parcaSayisi)
    }

    /// Kilit altında çağrılır. `parcaBasi`'ndan `bitis`'e kadarki sesi sıraya koyar; konuşma
    /// penceresi olmayan parça çözülmez, çünkü whisper sessizlikte metin uydurur.
    private func parcayiYolla(bitis: Int) {
        let baslangic = parcaBasi
        parcaBasi = bitis
        parcaSayisi += 1

        guard let konusma = kesici.konusmaAraligi(baslangic: baslangic, bitis: bitis) else { return }

        let baslangicSaniye = Double(baslangic) / Ayarlar.ornekleme
        let bitisSaniye = Double(bitis) / Ayarlar.ornekleme
        let zamanli = basislar.contains { $0 >= baslangicSaniye && $0 < bitisSaniye }
        let parca = Array(ses[baslangic..<bitis])
        let onceki = sonCozme
        let coz = self.coz

        sonCozme = Task { [weak self] in
            await onceki?.value
            do {
                let sonuc = try await coz(parca, zamanli)
                self?.cozulenEkle(CozulmusParca(
                    baslangic: baslangicSaniye, konusmaBasi: konusma.baslangic, konusmaSonu: konusma.bitis,
                    metin: sonuc.metin, kelimeler: zamanli ? sonuc.kelimeler : []))
            } catch {
                self?.hataKaydet(error)
            }
        }
    }

    private func cozulenEkle(_ parca: CozulmusParca) {
        kilit.lock()
        defer { kilit.unlock() }
        cozulenler.append(parca)
    }

    private func hataKaydet(_ yeniHata: Error) {
        kilit.lock()
        defer { kilit.unlock() }
        if hata == nil { hata = yeniHata }
    }

    // MARK: Zaman ekseninde birleştirme

    /// Parçaları kaydın zaman ekseninde tek kelime listesine dizer. Damgalı parçanın kelimeleri
    /// kendi saatlerine parçanın başlangıcı eklenerek, damgasız parça konuşma başı ve sonuyla
    /// tek öğe olarak girer. Metni boş parça atlanır.
    public static func zamanEkseni(_ parcalar: [CozulmusParca]) -> [Cozumleyici.ZamanliKelime] {
        parcalar.flatMap { parca -> [Cozumleyici.ZamanliKelime] in
            if !parca.kelimeler.isEmpty {
                return parca.kelimeler.map {
                    Cozumleyici.ZamanliKelime(
                        metin: $0.metin,
                        baslangic: $0.baslangic + parca.baslangic,
                        bitis: $0.bitis + parca.baslangic)
                }
            }

            let metin = parca.metin.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !metin.isEmpty else { return [] }
            return [Cozumleyici.ZamanliKelime(metin: metin, baslangic: parca.konusmaBasi, bitis: parca.konusmaSonu)]
        }
    }

    /// Parçaların metnini birleştirir. Basış yoksa metinler sırayla boşlukla eklenir; basış varsa
    /// zaman ekseni `Duzeltici.bolumlereAyir` ve `Duzeltici.birlestir`'den geçer.
    public static func metniBirlestir(_ parcalar: [CozulmusParca], basislar: [Double]) -> String {
        let eksen = zamanEkseni(parcalar)
        if basislar.isEmpty {
            return eksen
                .map { $0.metin.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        }
        return Duzeltici.birlestir(Duzeltici.bolumlereAyir(eksen, basislar: basislar.sorted()))
    }
}
