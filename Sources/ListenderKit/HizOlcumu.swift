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

    /// Doğru metinle bulunan metinde aynı sayılan kelimelerden yazılışı farklı olanları sayar:
    /// büyük-küçük harf farkı ya da kelimeye yapışık noktalama farkı. Kelimeler büyük-küçük harf
    /// ve noktalama gözetilmeden en uzun ortak diziyle eşlenir; eksik ve fazla kelime sayılmaz.
    public static func bicimFarki(dogru: String, bulunan: String) -> Int {
        let dogruHam = dogru.split(whereSeparator: \.isWhitespace).map(String.init)
        let bulunanHam = bulunan.split(whereSeparator: \.isWhitespace).map(String.init)
        let dogruAnahtar = dogruHam.map { kelimeler($0).joined() }
        let bulunanAnahtar = bulunanHam.map { kelimeler($0).joined() }

        func esit(_ dogruSira: Int, _ bulunanSira: Int) -> Bool {
            !dogruAnahtar[dogruSira].isEmpty && dogruAnahtar[dogruSira] == bulunanAnahtar[bulunanSira]
        }

        // En uzun ortak dizi tablosu, sondan başa: tablo[i][j] = i. ve j. kelimeden sonraki eşleşme sayısı.
        var tablo = Array(repeating: Array(repeating: 0, count: bulunanHam.count + 1), count: dogruHam.count + 1)
        for dogruSira in stride(from: dogruHam.count - 1, through: 0, by: -1) {
            for bulunanSira in stride(from: bulunanHam.count - 1, through: 0, by: -1) {
                tablo[dogruSira][bulunanSira] = esit(dogruSira, bulunanSira)
                    ? tablo[dogruSira + 1][bulunanSira + 1] + 1
                    : max(tablo[dogruSira + 1][bulunanSira], tablo[dogruSira][bulunanSira + 1])
            }
        }

        var dogruSira = 0
        var bulunanSira = 0
        var fark = 0
        while dogruSira < dogruHam.count, bulunanSira < bulunanHam.count {
            if esit(dogruSira, bulunanSira) {
                if dogruHam[dogruSira] != bulunanHam[bulunanSira] { fark += 1 }
                dogruSira += 1
                bulunanSira += 1
            } else if tablo[dogruSira + 1][bulunanSira] >= tablo[dogruSira][bulunanSira + 1] {
                dogruSira += 1
            } else {
                bulunanSira += 1
            }
        }

        return fark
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
