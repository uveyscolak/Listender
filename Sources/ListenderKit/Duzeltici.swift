import Foundation

/// Düzeltme tuşuyla bölünmüş bir dikteyi kelime hizalamasıyla tek metne birleştirir.
///
/// Sesle ve modelle çalışmaz; yalnız metinle ve kelime zamanlarıyla çalışır. Kayıt düzeltme
/// tuşu basışlarından bölümlere ayrılır: ilk bölüm asıl metin, sonrakilerin her
/// biri bir düzeltme ve devamıdır. Her bölüm de nefes aralarından parçalara
/// bölünmüş gelir; boş düzeltme son parçayı silmek için bu sınırı kullanır.
///
/// Kural: düzeltme, önceki metnin son `aramaPenceresi` kelimesi içinde en iyi
/// hizalandığı yere oturtulur; oradan sonrası silinir, yerine düzeltme ve
/// devamı konur. Hizalama kelime atlamaya ve eklemeye izin verir, böylece
/// yerine geçen parça eskisinden kısa ya da uzun olabilir. Hiçbir yere
/// oturmayan düzeltme yalnız son söylenen kelimenin yerine geçer. Bölümler
/// sırayla işlenir: önce asıl metin + düzeltme 1, sonra o sonuç + düzeltme 2.
public enum Duzeltici {

    /// Hizalamada geriye bakılan kelime sayısı.
    static let aramaPenceresi = 15
    /// Hiçbir yere oturmayan düzeltmenin yerine geçtiği kelime sayısı: yalnız
    /// son söylenen kelime.
    static let eslesmeyenSilinen = 1
    /// Hizalamada eski kelimenin yerine yeni kelime gelmesinin bedeli.
    static let degistirmeBedeli = 0.3
    /// Eski kelimenin karşılıksız silinmesinin bedeli.
    static let silmeBedeli = 0.4
    /// Düzeltmedeki kelimenin eskide karşılığı olmadan araya girmesinin bedeli.
    static let eklemeBedeli = 0.4
    /// Hizalamanın kabul edilmesi için gereken en düşük puan; "ve", "bir" gibi
    /// kısa kelimelerin tesadüfen tutması bu eşiği geçemez.
    static let kabulEsigi = 0.25
    /// Eşleşen kelimenin tam puan alması için gereken harf sayısı; kısa kelime
    /// orantılı az puan alır, çünkü tesadüfen tekrar etmesi kolaydır.
    static let tamPuanHarf = 4
    /// Düzeltmenin, silinecek parçadan en çok kaç kelime uzun kısmına bakılır;
    /// gerisi devam sayılır ve hizalamaya girmez.
    static let devamPayi = 3
    /// İki kelimenin aynı kökten sayılması için ortak önekin en kısa boyu.
    static let enKisaKok = 3
    /// Ortak önekin kısa kelimeye oranı bu değeri geçerse kök eşleşmiş sayılır.
    static let kokOrani = 0.6
    /// Kök eşleşmesinin puanı; birebir aynı kelime 1 alır.
    static let kokPuani = 0.9
    /// Harf düzeyinde benzerliğin (düzenleme uzaklığı oranı) sayıldığı alt sınır.
    static let harfBenzerlikEsigi = 0.75

    /// İki kelime arasında bu kadar saniye boşluk varsa arası nefes arası sayılır.
    static let nefesAraligiSaniye = 0.2

    /// Zaman damgalı kelimeleri düzeltme tuşu basışlarından bölümlere, her bölümü
    /// de nefes aralarından parçalara ayırır; sonuç `birlestir`'in girdisidir.
    ///
    /// Kelime, ortası basış anından sonraysa sonraki bölüme girer. Böylece biraz
    /// geç basılmışken söylenmeye başlanan kelime düzeltmeye sayılır; bitişi
    /// basışın az ötesine taşmış görünen yanlış kelime ise önceki bölümde kalır.
    ///
    /// - Parameters:
    ///   - kelimeler: Kaydın başından saniye cinsinden zamanlanmış kelimeler, sırayla.
    ///   - basislar: Düzeltme tuşuna basılan anlar, aynı saniye ölçüsüyle, sırayla.
    /// - Returns: `basislar.count + 1` bölüm; basıştan sonra konuşulmadıysa o bölüm boştur.
    public static func bolumlereAyir(_ kelimeler: [Cozumleyici.ZamanliKelime], basislar: [Double]) -> [[String]] {
        var bolumler: [[String]] = Array(repeating: [], count: basislar.count + 1)
        var oncekiBolum = -1
        var oncekiBitis = 0.0

        for kelime in kelimeler {
            let orta = (kelime.baslangic + kelime.bitis) / 2
            let bolum = basislar.filter { $0 <= orta }.count
            let nefesArasi = kelime.baslangic - oncekiBitis >= nefesAraligiSaniye
            if bolum != oncekiBolum || nefesArasi || bolumler[bolum].isEmpty {
                bolumler[bolum].append(kelime.metin)
            } else {
                bolumler[bolum][bolumler[bolum].count - 1] += " " + kelime.metin
            }
            oncekiBolum = bolum
            oncekiBitis = kelime.bitis
        }

        return bolumler
    }

    /// Bölümleri birleştirir.
    ///
    /// - Parameter bolumler: Her bölüm, nefes aralarına göre parçalanmış metin
    ///   listesidir. İlk bölüm asıl metin; boş liste olan bölüm "düzeltme tuşuna
    ///   basıldı ama sonra konuşulmadı" demektir ve önceki metnin son parçasını siler.
    /// - Returns: Birleşmiş metin; bölüm yoksa boş metin.
    public static func birlestir(_ bolumler: [[String]]) -> String {
        guard let asil = bolumler.first else { return "" }

        var sonuc = kelimeParcalari(asil)
        for duzeltme in bolumler.dropFirst() {
            sonuc = duzeltmeyiUygula(duzeltme: kelimeParcalari(duzeltme), onceki: sonuc)
        }

        return sonuc.joined().joined(separator: " ")
    }

    /// Metin parçalarını kelime listelerine çevirir, boş parçaları atar.
    static func kelimeParcalari(_ parcalar: [String]) -> [[String]] {
        parcalar
            .map { $0.split(whereSeparator: \.isWhitespace).map(String.init) }
            .filter { !$0.isEmpty }
    }

    static func duzeltmeyiUygula(duzeltme: [[String]], onceki: [[String]]) -> [[String]] {
        guard !duzeltme.isEmpty else { return Array(onceki.dropLast()) }

        let oncekiKelimeler = Array(onceki.joined())
        let duzeltmeKelimeleri = Array(duzeltme.joined())
        let kesim = kesimNoktasi(oncekiKelimeler, duzeltmeKelimeleri)

        var kalan: [[String]] = []
        var sayilan = 0
        for parca in onceki where sayilan < kesim {
            let alinacak = Array(parca.prefix(kesim - sayilan))
            kalan.append(alinacak)
            sayilan += alinacak.count
        }

        var yeniDuzeltme = duzeltme
        yeniDuzeltme[0][0] = harfBoyunuUydur(
            duzeltme[0][0],
            ornek: kesim < oncekiKelimeler.count ? oncekiKelimeler[kesim] : nil,
            cumleBasi: kesim == 0)
        return kalan + yeniDuzeltme
    }

    /// Önceki metnin hangi kelimesinden itibaren silineceği. Tuşa basıldıysa bir
    /// şey değişecektir: düzeltme hiçbir yere oturmuyorsa son kelimenin yerine geçer.
    static func kesimNoktasi(_ onceki: [String], _ duzeltme: [String]) -> Int {
        let oncekiSade = onceki.map(sadeHal)
        let duzeltmeSade = duzeltme.map(sadeHal)

        var enIyiPuan = kabulEsigi
        var enIyiYer: Int?
        for yer in max(0, onceki.count - aramaPenceresi)..<onceki.count {
            let puan = hizalamaPuani(Array(oncekiSade[yer...]), duzeltmeSade)
            // Eşit puanda sona yakın yer seçilir: daha az kelime silinir.
            if puan >= enIyiPuan {
                enIyiPuan = puan
                enIyiYer = yer
            }
        }

        return enIyiYer ?? max(0, onceki.count - eslesmeyenSilinen)
    }

    /// Silinecek parça ile düzeltmenin başı ne kadar örtüşüyor.
    ///
    /// Silinecek parçanın her kelimesi ya düzeltmede karşılığını bulur (puan),
    /// ya yerine başka kelime gelir, ya da karşılıksız silinir (bedel).
    /// Düzeltmenin sonunda artan kelimeler devamdır ve bedelsizdir.
    static func hizalamaPuani(_ silinecek: [String], _ duzeltme: [String]) -> Double {
        let bas = Array(duzeltme.prefix(silinecek.count + devamPayi))
        var onceki = bas.indices.reduce(into: [0.0]) { satir, _ in satir.append(satir.last! - eklemeBedeli) }

        for eski in silinecek {
            var simdiki = [onceki[0] - silmeBedeli]
            for (sutun, yeni) in bas.enumerated() {
                let yakinlik = benzerlik(eski, yeni)
                let capraz = onceki[sutun] + (yakinlik > 0 ? yakinlik * agirlik(eski) : -degistirmeBedeli)
                simdiki.append(max(capraz, onceki[sutun + 1] - silmeBedeli, simdiki[sutun] - eklemeBedeli))
            }
            onceki = simdiki
        }

        return onceki.max() ?? 0
    }

    /// Eşleşen kelimenin puan ağırlığı: uzun kelime 1, kısa kelime orantılı az.
    static func agirlik(_ kelime: String) -> Double {
        min(1, Double(max(kelime.count, 2)) / Double(tamPuanHarf))
    }

    /// İki kelimenin benzerliği, 0 ile 1 arası: aynı kelime 1, aynı kök
    /// `kokPuani`, harf düzeyinde yakın kelime düzenleme uzaklığı oranı, öteki 0.
    static func benzerlik(_ birinci: String, _ ikinci: String) -> Double {
        if birinci.isEmpty || ikinci.isEmpty { return 0 }
        if birinci == ikinci { return 1 }

        let ortakOnek = zip(birinci, ikinci).prefix { $0 == $1 }.count
        let kisaBoy = min(birinci.count, ikinci.count)
        if ortakOnek >= enKisaKok, Double(ortakOnek) >= Double(kisaBoy) * kokOrani {
            return kokPuani
        }

        let oran = 1 - Double(duzenlemeUzakligi(Array(birinci), Array(ikinci)))
            / Double(max(birinci.count, ikinci.count))
        return oran >= harfBenzerlikEsigi ? oran : 0
    }

    /// Karşılaştırma için kelimenin noktalamasız, Türkçe küçük harfli hali.
    static func sadeHal(_ kelime: String) -> String {
        String(Temizleyici.turkceKucult(kelime).filter { $0.isLetter || $0.isNumber })
    }

    /// Levenshtein uzaklığı: birini ötekine çeviren en az harf ekleme, silme ve değiştirme sayısı.
    static func duzenlemeUzakligi(_ birinci: [Character], _ ikinci: [Character]) -> Int {
        var onceki = Array(0...ikinci.count)
        for (satir, harf) in birinci.enumerated() {
            var simdiki = [satir + 1]
            for (sutun, digerHarf) in ikinci.enumerated() {
                let degistirme = onceki[sutun] + (harf == digerHarf ? 0 : 1)
                simdiki.append(min(onceki[sutun + 1] + 1, simdiki[sutun] + 1, degistirme))
            }
            onceki = simdiki
        }
        return onceki[ikinci.count]
    }

    /// Düzeltmenin ilk kelimesinin baş harfini yerine geçtiği kelimeye uydurur:
    /// cümle ortasına giren "Çarşamba" "çarşamba" olur. Metnin başına oturan
    /// kelime büyür; yerine geçtiği kelimede harf yoksa kelimeye dokunulmaz.
    static func harfBoyunuUydur(_ kelime: String, ornek: String?, cumleBasi: Bool) -> String {
        guard let ilkHarf = kelime.first else { return kelime }

        let buyukOlmali: Bool
        if cumleBasi {
            buyukOlmali = true
        } else if let ornekHarf = ornek?.first(where: \.isLetter) {
            buyukOlmali = ornekHarf.isUppercase
        } else {
            return kelime
        }

        let kucuk = Temizleyici.turkceKucult(String(ilkHarf))
        let yeniHarf = buyukOlmali ? turkceBuyut(kucuk) : kucuk
        return yeniHarf + kelime.dropFirst()
    }

    static func turkceBuyut(_ harf: String) -> String {
        switch harf {
        case "i": return "İ"
        case "ı": return "I"
        default: return harf.uppercased()
        }
    }
}
