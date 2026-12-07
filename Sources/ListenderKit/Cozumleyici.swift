import Foundation
import WhisperKit

/// Whisper motoru — WhisperKit (CoreML, Apple Silicon'da Neural Engine).
///
/// Model uygulama açılışında **bir kez** yüklenir ve bellekte sıcak tutulur;
/// dikte akışında her çağrıda yükleme deseni işlemez. Açılışta kısa bir ısınma
/// çıkarımı yapılır ki ilk gerçek dikte de hızlı olsun.
///
/// Ses diske hiç yazılmaz: 16 kHz float32 dizi doğrudan motora verilir.
public final class Cozumleyici: @unchecked Sendable {

    private var whisper: WhisperKit?
    private let durumBildir: @Sendable (String) -> Void

    public init(durumBildir: @escaping @Sendable (String) -> Void = { _ in }) {
        self.durumBildir = durumBildir
    }

    public var yuklendiMi: Bool { whisper != nil }

    /// Modeli indir (ilk açılışta, ~1,5 GB), belleğe al ve ısıt.
    public func yukle() async throws {
        try FileManager.default.createDirectory(
            at: Ayarlar.modelKlasoru, withIntermediateDirectories: true)

        // İlk açılışta iki ayrı bekleme var: model indirme (~1,5 GB) ve CoreML'in
        // modeli bu uygulama için derlemesi (~2 dk, ölçüldü). İkincisi kuruluma
        // özgü, sonraki açılışlar ~7 sn. Kullanıcı ne beklediğini bilsin.
        let modelVar = modelDiskteVarMi()
        durumBildir(modelVar
            ? "Model hazırlanıyor… (ilk açılışta birkaç dakika sürebilir)"
            : "Model indiriliyor (bir kez, ~1,5 GB)…")

        let yapilandirma = WhisperKitConfig(
            model: Ayarlar.modelAdi,
            downloadBase: Ayarlar.modelKlasoru,
            // macOS 27.0.1'den sonra varsayılan ayar (kodlayıcı Neural Engine'de)
            // 12 sn sesi 2,3 sn'de çözüyordu; kodlayıcı ekran kartında 1,7 sn.
            // Dört ayar aynı sesle ölçüldü, en hızlısı bu (2026-10-26).
            computeOptions: ModelComputeOptions(
                audioEncoderCompute: .cpuAndGPU,
                textDecoderCompute: .cpuAndNeuralEngine),
            prewarm: true,
            load: true,
            download: true)

        let motor = try await WhisperKit(yapilandirma)
        whisper = motor

        // Isınma: kısık gürültü çöz, CoreML hattını ısıt. Hatası kritik değil.
        durumBildir("Isınıyor…")
        let gurultu = (0..<Int(Ayarlar.ornekleme * Ayarlar.isinmaSaniye)).map { _ in
            Float.random(in: -Ayarlar.isinmaGurultuTepe...Ayarlar.isinmaGurultuTepe)
        }
        _ = try? await motor.transcribe(audioArray: gurultu, decodeOptions: cozmeSecenekleri())

        durumBildir("Hazır")
        Gunluk.yaz("model hazır: \(Ayarlar.modelAdi)")
    }

    /// 16 kHz mono float32 diziyi Türkçe metne çevirir.
    public func cozumle(_ ornekler: [Float]) async throws -> String {
        try await cozumleAyrintili(ornekler).metin
    }

    /// Çözümlemenin metni ve teşhis ayrıntısı. Boş dönüşün sebebini bir dahaki
    /// sefere tek bakışta görebilmek için segment ölçümleri de taşınır.
    public struct Sonuc: Sendable {
        public var metin: String
        public var dil: String
        public var segmentler: [SegmentOlcumu]
        /// Kelime zaman damgaları; yalnız `kelimeZamanlari: true` istenince dolar.
        public var kelimeler: [ZamanliKelime] = []
    }

    /// Whisper'ın bir kelimeyi sesin hangi saniyeleri arasında duyduğu.
    public struct ZamanliKelime: Sendable {
        public var metin: String
        public var baslangic: Double
        public var bitis: Double
    }

    /// Bir segmentin karar ölçümleri. Boş transkriptin sebebi bu üç sayıda saklı:
    /// `avgLogprob` düşükse model emin değil, `compressionRatio` yüksekse tekrar
    /// döngüsüne girmiş, `temperature` sıfırdan büyükse fallback devreye girmiş.
    public struct SegmentOlcumu: Sendable {
        public var noSpeechProb: Float
        public var avgLogprob: Float
        public var compressionRatio: Float
        public var temperature: Float
        public var karakterSayisi: Int
    }

    /// `kelimeZamanlari` true ise sonuç kelime zaman damgalarını da taşır
    /// (düzeltme tuşuna basılmış kayıtta gerekir; çözmeyi biraz uzatır).
    public func cozumleAyrintili(_ ornekler: [Float], kelimeZamanlari: Bool = false) async throws -> Sonuc {
        guard let whisper else { throw Hata.modelYuklenmedi }

        let kirpilmis = sondakiSessizligiKirp(ornekler)
        Gunluk.yaz(String(format: "sondaki sessizlik kırpıldı: %.2f sn",
                          Double(ornekler.count - kirpilmis.count) / Ayarlar.ornekleme))

        let hazir = tepeNormalize(kirpilmis)
        let sonuclar: [TranscriptionResult] = try await whisper.transcribe(
            audioArray: hazir, decodeOptions: cozmeSecenekleri(kelimeZamanlari: kelimeZamanlari))

        let metin = sonuclar
            .map(\.text)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let segmentler = sonuclar.flatMap(\.segments).map {
            SegmentOlcumu(
                noSpeechProb: $0.noSpeechProb,
                avgLogprob: $0.avgLogprob,
                compressionRatio: $0.compressionRatio,
                temperature: $0.temperature,
                karakterSayisi: $0.text.trimmingCharacters(in: .whitespacesAndNewlines).count)
        }

        let kelimeler = sonuclar.flatMap(\.allWords).map {
            ZamanliKelime(metin: $0.word, baslangic: Double($0.start), bitis: Double($0.end))
        }

        return Sonuc(
            metin: metin,
            dil: sonuclar.first?.language ?? Ayarlar.dil,
            segmentler: segmentler,
            kelimeler: kelimeler)
    }

    /// Çözme seçenekleri.
    ///
    /// `promptTokens` bilerek kullanılmıyor. Python sürümü noktalama tutarlılığı
    /// için `initial_prompt` veriyordu; WhisperKit'te bu seçenek prefill
    /// önbelleğiyle birlikte bozuk — kendi kaynağında da not düşülmüş
    /// (TextDecoder.swift: "currently breaks if it starts at non-zero index").
    /// Denendi: prompt verilince transkript boş dönüyordu. large-v3-turbo zaten
    /// kendiliğinden düzgün noktalıyor, prompt'a gerek kalmadı.
    /// Bkz. brain/Kararlar 2026-09-02.
    ///
    /// **`firstTokenLogProbThreshold: nil` — dolu sese rağmen boş dönen
    /// transkriptin sebebi buydu (2026-09-13'te WhisperKit kaynağından
    /// kanıtlandı).** WhisperKit'in varsayılanı -1,5; çözme döngüsü ilk gerçek
    /// token'ın log olasılığı bu değerin altına düşerse döngüyü hiç token
    /// toplamadan kırıyor (TextDecoder.swift:852-868, `break` satırı
    /// `currentTokens.append`'den önce). Geriye yalnız prefill özel token'ları
    /// kalıyor, onlar da elendiğinde metin boş string oluyor. Devreye giren
    /// sıcaklık fallback'i de kurtarmıyor: altı denemenin hepsi aynı eşiğe
    /// çarpıyor ve TranscribeTask.swift:380 **son** denemeyi döndürüyor, en
    /// iyisini değil. Türkçe konuşmanın ilk token'ı doğal olarak belirsiz
    /// olabildiği için eşik gerçek konuşmayı eliyordu.
    ///
    /// Türkçe zorlaması korunuyor: `usePrefillPrompt: true` kalmalı, çünkü dil
    /// token'ı (`<|tr|>`) yalnız prefill yoluyla basılıyor
    /// (TextDecoder.swift:323-325) ve `usePrefillPrompt: false` verilirse
    /// `detectLanguage` kendiliğinden açılıp dili modele seçtiriyor
    /// (Configurations.swift:226). Bu yüzden çözüm prefill'i kapatmak değil,
    /// yalnız erken çıkış eşiğini kaldırmak.
    ///
    /// `compressionRatioThreshold` (2,4) ve `logProbThreshold` (-1,0)
    /// varsayılanda bırakıldı: ikisi de tekrar döngüsüne ve çöp çıktıya karşı
    /// gerçek koruma, belirtiyle ilgileri yok.
    private func cozmeSecenekleri(kelimeZamanlari: Bool = false) -> DecodingOptions {
        DecodingOptions(
            task: .transcribe,                  // dikte, çeviri değil
            language: Ayarlar.dil,              // sabit Türkçe, otomatik algılama yok
            usePrefillPrompt: true,             // <|tr|> token'ını zorlar — KAPATILMAMALI
            detectLanguage: false,              // dil zaten sabit, tespit turu gereksiz
            wordTimestamps: kelimeZamanlari,
            firstTokenLogProbThreshold: nil)    // boş transkriptin kök nedeni; bkz. üstteki not
    }

    /// Kablosuz mikrofon çok kısık gelebiliyor (canlı ölçüm: konuşma RMS ~0,009).
    /// Sesi whisper'ın rahat çözdüğü tepe seviyeye çeker.
    func tepeNormalize(_ ornekler: [Float]) -> [Float] {
        guard let tepe = ornekler.map(abs).max(), tepe > 0 else { return ornekler }
        let katsayi = Ayarlar.normalizeTepe / tepe
        return ornekler.map { $0 * katsayi }
    }

    /// Kaydın sonundaki sessiz kuyruğu atar; baştaki sese dokunmaz.
    /// Normalize edilmiş oda uğultusunda whisper metnin sonuna "Altyazı M.K."
    /// gibi kalıp uyduruyor, bu yüzden kırpma normalizasyondan önce yapılır.
    ///
    /// Ses `kirpmaPencereSaniye`'lik pencerelere bölünür; RMS'i kaydın en
    /// yüksek pencere RMS'inin `kirpmaEsikOrani` katının altında kalan son
    /// pencereler kuyruk sayılır. Son konuşma penceresinden sonra
    /// `kirpmaPaySaniye` kadar ses bırakılır. Geriye
    /// `kirpmaEnKisaKalanSaniye`'den kısa ses kalacaksa ya da kuyruk paydan
    /// kısaysa girdi olduğu gibi döner.
    func sondakiSessizligiKirp(_ ornekler: [Float]) -> [Float] {
        let pencere = Int(Ayarlar.ornekleme * Ayarlar.kirpmaPencereSaniye)
        let pencereRMSleri = stride(from: 0, to: ornekler.count, by: pencere).map {
            rmsHesapla(Array(ornekler[$0..<min($0 + pencere, ornekler.count)]))
        }

        guard let enYuksekRMS = pencereRMSleri.max(),
              let sonKonusmaPenceresi = pencereRMSleri.lastIndex(
                where: { $0 >= enYuksekRMS * Ayarlar.kirpmaEsikOrani })
        else { return ornekler }

        let bitis = (sonKonusmaPenceresi + 1) * pencere
            + Int(Ayarlar.ornekleme * Ayarlar.kirpmaPaySaniye)
        let enKisaKalan = Int(Ayarlar.ornekleme * Ayarlar.kirpmaEnKisaKalanSaniye)
        guard bitis < ornekler.count, bitis >= enKisaKalan else { return ornekler }

        return Array(ornekler[..<bitis])
    }

    // MARK: Pencere pencere çözme

    /// Kayıt sürerken çözülen bir pencerenin ya da kaydın kalanının sonucu. Saatler kaydın
    /// başından saniyedir.
    public struct PencereSonucu: Sendable {
        /// Pencerenin token'ları; metin bütün pencerelerin token'ları birlikte çözülerek kurulur.
        public var tokenlar: [Int]
        /// Segment başına bir öğe: segmentin metni, başı ve sonu.
        public var segmentler: [ZamanliKelime]
        /// Kelime zaman damgaları; yalnız damgalı çözülen pencerede dolar.
        public var kelimeler: [ZamanliKelime]
        /// Sonraki pencerenin kayıttaki başlangıcı (örnek sırası); kalanın sonucunda nil.
        public var sonrakiBaslangic: Int?
    }

    /// Uzun kaydın `baslangic`'taki penceresini, WhisperKit kaydın tamamını çözerken o pencereyi
    /// nasıl çözecekse öyle çözer: aynı 30 sn'lik dilim, aynı seçenekler, önceki metne koşullama yok.
    ///
    /// - Parameters:
    ///   - ses: Kaydın şu ana kadarki ham sesi; `baslangic`'tan sonra en az `pencereGerekenOrnek` örnek olmalı.
    ///   - baslangic: Pencerenin kayıttaki başlangıcı, örnek sırası.
    ///   - kelimeZamanlari: Kelime zaman damgaları istensin mi.
    /// - Throws: `Hata.modelYuklenmedi`, `Hata.pencereSesiKisa` ya da WhisperKit'in hatası.
    ///
    /// Dilim kendi tepesine göre yükseltilir, kaydın tamamına göre değil. Böylece pencerenin sonucu
    /// sonradan gelecek sese bağlı olmaz; kayıt sürerken çözmek ile kayıt bitince çözmek aynı metni verir.
    public func pencereCoz(_ ses: [Float], baslangic: Int, kelimeZamanlari: Bool) async throws -> PencereSonucu {
        guard let whisper, let tokenizer = whisper.tokenizer else { throw Hata.modelYuklenmedi }
        guard ses.count - baslangic >= Self.pencereGerekenOrnek else { throw Hata.pencereSesiKisa }

        // İkinci pencerenin açılması için WhisperKit'in pencere sonu payından (1 sn) fazla ses verilir;
        // görev ikinci pencere açılırken durur.
        let dilim = tepeNormalize(Array(ses[baslangic..<(baslangic + Self.pencereGerekenOrnek)]))
        let gorev = IlkPencereGorevi(
            currentTimings: whisper.currentTimings, progress: nil,
            audioProcessor: whisper.audioProcessor, audioEncoder: whisper.audioEncoder,
            featureExtractor: whisper.featureExtractor, segmentSeeker: whisper.segmentSeeker,
            textDecoder: whisper.textDecoder, tokenizer: tokenizer)
        let secenekler = cozmeSecenekleri(kelimeZamanlari: kelimeZamanlari)
        let calisma = Task { try await gorev.run(audioArray: dilim, decodeOptions: secenekler) }

        do {
            _ = try await calisma.value
        } catch is CancellationError {
            // Görevi ikinci pencere açılınca IlkPencereGorevi durdurdu; beklenen bitiş budur.
        }
        guard let sonraki = gorev.sonrakiBaslangic else { throw Hata.pencereSesiKisa }

        return pencereSonucu(gorev.segmentler, kaydirma: baslangic, sonrakiBaslangic: baslangic + sonraki)
    }

    /// Kaydın `baslangic`'tan sonraki kalanını çözer: sondaki sessizlik kaydın tamamında kırpılır,
    /// kalan dilim kendi tepesine yükseltilip çözülür. Kısa kayıtta (hiç pencere çözülmediyse)
    /// `baslangic` sıfırdır ve bu, kaydın tamamını tek seferde çözmekle aynıdır.
    public func kalaniCoz(_ ses: [Float], baslangic: Int, kelimeZamanlari: Bool) async throws -> PencereSonucu {
        guard let whisper else { throw Hata.modelYuklenmedi }

        let kirpilmis = sondakiSessizligiKirp(ses)
        guard kirpilmis.count > baslangic else {
            return PencereSonucu(tokenlar: [], segmentler: [], kelimeler: [], sonrakiBaslangic: nil)
        }
        let sonuclar = try await whisper.transcribe(
            audioArray: tepeNormalize(Array(kirpilmis[baslangic...])),
            decodeOptions: cozmeSecenekleri(kelimeZamanlari: kelimeZamanlari))

        return pencereSonucu(sonuclar.flatMap(\.segments), kaydirma: baslangic, sonrakiBaslangic: nil)
    }

    /// Pencerelerin token'larından metni WhisperKit'in kaydın tamamında yaptığı gibi kurar.
    public func pencereMetni(_ pencereler: [PencereSonucu]) -> String {
        guard let tokenizer = whisper?.tokenizer else { return "" }
        let kelimeTokenlari = pencereler.flatMap(\.tokenlar).filter { $0 < tokenizer.specialTokens.specialTokenBegin }
        return tokenizer.decode(tokens: kelimeTokenlari)
            .trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Pencere sesinin en az uzunluğu: 30 sn'lik pencere ve WhisperKit'in pencere sonu payını aşan ek.
    public static let pencereGerekenOrnek = Int(Ayarlar.ornekleme * Ayarlar.pencereGerekenSaniye)

    private func pencereSonucu(
        _ segmentler: [TranscriptionSegment], kaydirma: Int, sonrakiBaslangic: Int?
    ) -> PencereSonucu {
        let kaydirmaSaniye = Double(kaydirma) / Ayarlar.ornekleme
        let ozelTokenBasi = whisper?.tokenizer?.specialTokens.specialTokenBegin ?? Int.max
        return PencereSonucu(
            tokenlar: segmentler.flatMap(\.tokens),
            segmentler: segmentler.map {
                ZamanliKelime(metin: whisper?.tokenizer?.decode(tokens: $0.tokens.filter { $0 < ozelTokenBasi }) ?? $0.text,
                              baslangic: Double($0.start) + kaydirmaSaniye,
                              bitis: Double($0.end) + kaydirmaSaniye)
            },
            kelimeler: segmentler.compactMap(\.words).flatMap { $0 }.map {
                ZamanliKelime(metin: $0.word, baslangic: Double($0.start) + kaydirmaSaniye,
                              bitis: Double($0.end) + kaydirmaSaniye)
            },
            sonrakiBaslangic: sonrakiBaslangic)
    }

    private func modelDiskteVarMi() -> Bool {
        guard let icerik = try? FileManager.default.contentsOfDirectory(
            at: Ayarlar.modelKlasoru, includingPropertiesForKeys: nil) else { return false }
        return !icerik.isEmpty
    }

    public enum Hata: LocalizedError {
        case modelYuklenmedi
        case pencereSesiKisa
        public var errorDescription: String? {
            switch self {
            case .modelYuklenmedi: return "Model henüz yüklenmedi."
            case .pencereSesiKisa: return "Pencereyi çözmeye yetecek ses yok."
            }
        }
    }
}

/// Sesin ortalama gücü (RMS). Sessizlik kapısı bununla ölçülür.
public func rmsHesapla(_ ornekler: [Float]) -> Float {
    guard !ornekler.isEmpty else { return 0 }
    let kareToplam = ornekler.reduce(Float(0)) { $0 + $1 * $1 }
    return (kareToplam / Float(ornekler.count)).squareRoot()
}
