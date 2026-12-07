import Foundation

/// Hız ölçümünün hesapları: doğru metne göre kelime hatası ve tekrarlı ölçümün ortancası.
public enum HizOlcumu {

    /// Whisper'ın metnini doğru metinle karşılaştırır ve kelime hata oranını döndürür
    /// (silinen, eklenen ve değişen kelime sayısı / doğru metnin kelime sayısı).
    /// Büyük-küçük harf ve noktalama sayılmaz. Doğru metin boşsa 0 döner.
    public static func kelimeHataOrani(dogru: String, bulunan: String) -> Double {
        let dogruKelimeler = kelimeler(dogru)
        let bulunanKelimeler = kelimeler(bulunan)
        guard !dogruKelimeler.isEmpty else { return 0 }

        // Kelime düzeyinde düzenleme uzaklığı (Levenshtein), tek satırlık tabloyla.
        var onceki = Array(0...bulunanKelimeler.count)
        for (dogruSira, dogruKelime) in dogruKelimeler.enumerated() {
            var simdiki = [dogruSira + 1]
            for (bulunanSira, bulunanKelime) in bulunanKelimeler.enumerated() {
                let degistirme = onceki[bulunanSira] + (dogruKelime == bulunanKelime ? 0 : 1)
                simdiki.append(min(degistirme, onceki[bulunanSira + 1] + 1, simdiki[bulunanSira] + 1))
            }
            onceki = simdiki
        }

        return Double(onceki[bulunanKelimeler.count]) / Double(dogruKelimeler.count)
    }

    /// Sayıların ortancası; boş listede 0.
    public static func ortanca(_ degerler: [Double]) -> Double {
        guard !degerler.isEmpty else { return 0 }

        let sirali = degerler.sorted()
        let orta = sirali.count / 2
        if sirali.count % 2 == 1 {
            return sirali[orta]
        }
        return (sirali[orta - 1] + sirali[orta]) / 2
    }

    /// Metni Türkçe küçük harfe çevirip noktalamasız kelimelere ayırır.
    private static func kelimeler(_ metin: String) -> [String] {
        Temizleyici.turkceKucult(metin)
            .components(separatedBy: CharacterSet.letters.union(.decimalDigits).inverted)
            .filter { !$0.isEmpty }
    }
}
