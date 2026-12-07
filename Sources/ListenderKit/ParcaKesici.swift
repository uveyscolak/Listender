import Foundation

/// Kayıt sürerken gelen sesi duraklardan parçalara keser; yalnız kesim yerini bulur, sesi çözmez.
///
/// Ses `Ayarlar.kirpmaPencereSaniye`'lik pencerelerle ölçülür. Pencerenin RMS'i kaydın o ana
/// kadarki en yüksek pencere RMS'inin `Ayarlar.parcaSessizlikOrani` katının altındaysa pencere
/// sessiz sayılır. `durakSaniye` boyunca süren sessizlik görülünce parça o sessizliğin ortasından
/// kesilir; kesimle parça `enKisaParcaSaniye`'den kısa kalacaksa kesilmez, sonrakiyle birleşir.
/// Parça `enUzunParcaSaniye`'ye ulaşıp durak gelmezse en sessiz penceresinden zorla kesilir.
public struct ParcaKesici: Sendable {

    /// Kesim eşikleri, saniye. Ölçüm komutu farklı eşik deneyebilsin diye ayrı tutulur.
    public struct Esikler: Sendable {
        public var durakSaniye: Double
        public var enKisaParcaSaniye: Double
        public var enUzunParcaSaniye: Double

        public init(durakSaniye: Double, enKisaParcaSaniye: Double, enUzunParcaSaniye: Double) {
            self.durakSaniye = durakSaniye
            self.enKisaParcaSaniye = enKisaParcaSaniye
            self.enUzunParcaSaniye = enUzunParcaSaniye
        }

        public static let varsayilan = Esikler(
            durakSaniye: Ayarlar.parcaDurakSaniye,
            enKisaParcaSaniye: Ayarlar.parcaEnKisaSaniye,
            enUzunParcaSaniye: Ayarlar.parcaEnUzunSaniye)
    }

    private let pencereBoyu = Int(Ayarlar.ornekleme * Ayarlar.kirpmaPencereSaniye)
    private let durakPencere: Int
    private let enKisaPencere: Int
    private let enUzunPencere: Int

    private var yarimPencere: [Float] = []
    private var pencereRMSleri: [Float] = []
    private var enYuksekRMS: Float = 0
    /// Süren sessizliğin ilk penceresi; konuşma gelince nil olur.
    private var sessizlikBasi: Int?
    /// Süren sessizlik bir kesim kararına zaten girdi mi (kesildi ya da parça kısa kaldı).
    private var sessizlikKullanildi = false
    private var parcaBasiPencere = 0

    /// Bugüne kadarki kesim noktaları, kaydın başından örnek sırası olarak.
    public private(set) var kesimler: [Int] = []

    public init(esikler: Esikler = .varsayilan) {
        let pencereSaniye = Ayarlar.kirpmaPencereSaniye
        durakPencere = max(1, Int((esikler.durakSaniye / pencereSaniye).rounded()))
        enKisaPencere = Int((esikler.enKisaParcaSaniye / pencereSaniye).rounded())
        enUzunPencere = max(enKisaPencere + 1, Int((esikler.enUzunParcaSaniye / pencereSaniye).rounded()))
    }

    /// Yeni örnekleri ekler ve bu eklemeyle oluşan kesim noktalarını (örnek sırası) döndürür.
    public mutating func ekle(_ ornekler: [Float]) -> [Int] {
        yarimPencere.append(contentsOf: ornekler)
        var yeniKesimler: [Int] = []

        while yarimPencere.count >= pencereBoyu {
            let pencere = Array(yarimPencere.prefix(pencereBoyu))
            yarimPencere.removeFirst(pencereBoyu)
            if let kesim = pencereyiIsle(rmsHesapla(pencere)) {
                kesimler.append(kesim * pencereBoyu)
                yeniKesimler.append(kesim * pencereBoyu)
            }
        }

        return yeniKesimler
    }

    /// Verilen örnek aralığında konuşma penceresi varsa ilk konuşma penceresinin başını ve
    /// son konuşma penceresinin sonunu kaydın başından saniye olarak döndürür; konuşma yoksa nil.
    /// Eşik, kaydın şu ana kadarki en yüksek penceresine göredir.
    public func konusmaAraligi(baslangic: Int, bitis: Int) -> (baslangic: Double, bitis: Double)? {
        let ilkPencere = baslangic / pencereBoyu
        let sonPencere = min(pencereRMSleri.count, (bitis + pencereBoyu - 1) / pencereBoyu)
        guard ilkPencere < sonPencere else { return nil }

        let esik = sessizlikEsigi()
        let araliktakiler = ilkPencere..<sonPencere
        guard let ilkKonusma = araliktakiler.first(where: { pencereRMSleri[$0] >= esik }),
              let sonKonusma = araliktakiler.last(where: { pencereRMSleri[$0] >= esik })
        else { return nil }

        let pencereSaniye = Ayarlar.kirpmaPencereSaniye
        return (Double(ilkKonusma) * pencereSaniye, Double(sonKonusma + 1) * pencereSaniye)
    }

    private func sessizlikEsigi() -> Float {
        max(enYuksekRMS * Ayarlar.parcaSessizlikOrani, Ayarlar.sessizlikRMS)
    }

    /// Tamamlanan bir pencereyi işler; kesim gerekiyorsa kesimin pencere sırasını döndürür.
    private mutating func pencereyiIsle(_ rms: Float) -> Int? {
        let sira = pencereRMSleri.count
        pencereRMSleri.append(rms)
        enYuksekRMS = max(enYuksekRMS, rms)

        if rms < sessizlikEsigi() {
            if sessizlikBasi == nil {
                sessizlikBasi = sira
                sessizlikKullanildi = false
            }
        } else {
            sessizlikBasi = nil
        }

        if let bas = sessizlikBasi, !sessizlikKullanildi, sira - bas + 1 >= durakPencere {
            sessizlikKullanildi = true
            let kesim = bas + durakPencere / 2
            if kesim - parcaBasiPencere >= enKisaPencere {
                parcaBasiPencere = kesim
                return kesim
            }
        }

        if sira + 1 - parcaBasiPencere >= enUzunPencere {
            return zorlaKes(sonPencere: sira)
        }

        return nil
    }

    /// Durak gelmeyen uzun parçayı, en kısa parça payından sonraki en sessiz pencerenin başından keser.
    private mutating func zorlaKes(sonPencere: Int) -> Int {
        let aday = (parcaBasiPencere + enKisaPencere)...sonPencere
        let kesim = aday.min { pencereRMSleri[$0] < pencereRMSleri[$1] } ?? sonPencere
        parcaBasiPencere = kesim
        if let bas = sessizlikBasi, bas < kesim { sessizlikKullanildi = true }
        return kesim
    }
}
