import Foundation

/// Metin temizliği — regex ile: dolgu token'larını sil, yumuşak dolguları cümle
/// başında ve ardışık tekrarda temizle, boşluk/noktalama düzelt, whisper'ın
/// sessizlikte ürettiği bilinen halüsinasyonları at.
public enum Temizleyici {

    // MARK: Aşama 1 — regex

    /// Türkçe'ye uygun küçültme.
    ///
    /// Swift'in (ve Python'un) `lowercased()`'i İngilizce kurallarını uygular:
    /// "İ" -> "i" + birleşen nokta (U+0307), "I" -> "i". Türkçe'de doğrusu
    /// "İ" -> "i" ve "I" -> "ı". Bu fark yüzünden halüsinasyon filtresi cümle
    /// başındaki büyük harfli kalıpları hiç yakalayamıyordu (Python sürümünde de
    /// aynı kusur vardı; testle yakalandı, 2026-09-02).
    static func turkceKucult(_ metin: String) -> String {
        var sonuc = ""
        for harf in metin {
            switch harf {
            case "İ": sonuc += "i"
            case "I": sonuc += "ı"
            case "Ğ": sonuc += "ğ"
            case "Ü": sonuc += "ü"
            case "Ş": sonuc += "ş"
            case "Ö": sonuc += "ö"
            case "Ç": sonuc += "ç"
            default: sonuc += String(harf).lowercased()
            }
        }
        return sonuc
    }

    /// Token'ı, her harfin Türkçe büyük karşılığını da kabul eden desene çevirir.
    /// `caseInsensitive` bayrağı Türkçe i/ı çiftini doğru eşleştirmiyor.
    static func turkceDesen(_ token: String) -> String {
        let buyuk: [Character: Character] = [
            "i": "İ", "ı": "I", "ş": "Ş", "ğ": "Ğ", "ü": "Ü", "ö": "Ö", "ç": "Ç",
        ]
        return token.map { harf in
            let karsilik = buyuk[harf] ?? Character(harf.uppercased())
            let a = NSRegularExpression.escapedPattern(for: String(harf))
            let b = NSRegularExpression.escapedPattern(for: String(karsilik))
            return a == b ? a : "[\(a)\(b)]"
        }.joined()
    }

    /// Kaydın sesine dair bağlam. Halüsinasyon filtresi kararını buna bakarak
    /// verir: cılız veya çok kısa kayıtta tam metin eşleşmesi silinir, konuşma
    /// seviyesinde bir kayıtta korunur.
    ///
    /// Varsayılan `nil` bağlam "bilinmiyor" demektir ve eski davranışı sürdürür
    /// (silme serbest); metin hattını sesten bağımsız sınayan testler ve
    /// temizlik smoke komutu böyle çalışmaya devam eder.
    public struct SesBaglami: Sendable {
        public var rms: Float
        public var sureSaniye: Double

        public init(rms: Float, sureSaniye: Double) {
            self.rms = rms
            self.sureSaniye = sureSaniye
        }

        /// Tam metin eşleşmesiyle silmeye izin var mı.
        ///
        /// Konuşma seviyesinde ve yeterince uzun bir kayıtta kullanıcı
        /// "teşekkür ederim"i gerçekten söylemiş olabilir; o metin silinmez.
        var silmeSerbestMi: Bool {
            rms < Ayarlar.halusinasyonUstRMS || sureSaniye < Ayarlar.halusinasyonKisaSaniye
        }
    }

    /// Tüm metin tek bir bilinen halüsinasyon kalıbından ibaretse komple at.
    ///
    /// Ses bağlamı verildiyse ve kayıt konuşma seviyesindeyse silme yapılmaz:
    /// gerçekten söylenmiş bir cümleyi halüsinasyon sanıp atmak, halüsinasyonu
    /// yazmaktan daha kötü (kullanıcı hiçbir şey olmamış sanıyor).
    static func halusinasyonAyikla(_ metin: String, ses: SesBaglami? = nil) -> String {
        if let ses, !ses.silmeSerbestMi { return metin }

        let kucuk = turkceKucult(metin.trimmingCharacters(in: .whitespacesAndNewlines))
        let noktalama = CharacterSet(charactersIn: ".!?")
        for kalip in Ayarlar.halusinasyonKaliplari {
            if kucuk == kalip { return "" }
            let a = kucuk.trimmingCharacters(in: noktalama)
            let b = kalip.trimmingCharacters(in: noktalama)
            if a == b { return "" }
        }
        return metin
    }

    public static func regexTemizle(_ girdi: String, ses: SesBaglami? = nil) -> String {
        guard !girdi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }

        var metin = halusinasyonAyikla(girdi, ses: ses)
        if metin.isEmpty { return "" }

        // Sert dolgular: nerede geçerse geçsin sil (kelime sınırıyla).
        for token in Ayarlar.dolguTokenlari {
            metin = degistir(metin, "(?<!\\w)\(turkceDesen(token))(?!\\w)", " ")
        }

        // Yumuşak dolgular: yalnız cümle başında ve ardışık tekrarda.
        for token in Ayarlar.yumusakDolgular {
            let desen = turkceDesen(token)
            metin = degistir(metin, "(^|[.!?]\\s+)\(desen)\\b[,\\s]*", "$1")
            // Ardışık tekrarda geri referans kullanılamaz (desen harf sınıfı içeriyor),
            // aynı deseni ikinci kez yazmak aynı işi görür.
            metin = degistir(metin, "\\b(\(desen))(\\s+\(desen)\\b)+", "$1")
        }

        // Boşluk ve noktalama düzeltmeleri.
        metin = degistir(metin, "\\s+", " ")
        metin = degistir(metin, "\\s+([,.!?;:])", "$1")
        metin = degistir(metin, ",\\s*,+", ",")
        metin = degistir(metin, "^[\\s,]+", "")

        return metin.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func degistir(_ metin: String, _ kalip: String, _ yerine: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: kalip, options: [.caseInsensitive]) else {
            return metin
        }
        let aralik = NSRange(metin.startIndex..., in: metin)
        return regex.stringByReplacingMatches(in: metin, range: aralik, withTemplate: yerine)
    }
}
