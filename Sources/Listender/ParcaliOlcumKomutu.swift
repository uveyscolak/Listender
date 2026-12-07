import Foundation
import ListenderKit

/// `listender-parcali-olcum` tanı komutu: her sesi hem tek seferlik yoldan hem parçalı yoldan çözer
/// ve yan yana kelime hatasını, biçim farkını (büyük harf ve noktalama) ve tuş bırakıldıktan
/// sonraki beklemeyi yazar.
///
/// Girdi bir klasörse içindeki her wav aynı adlı txt'deki doğru metinle karşılaştırılır; tek wav
/// verilirse doğru metin aranmaz, iki yolun metni yazılır. `--gercek-zamanli` sesi kayıt hızında
/// 0,1 sn'lik bloklarla verir; verilmezse ses bir kerede verilir ve bekleme anlamlı değildir.
/// `--basislar` düzeltme tuşu basış anlarıdır. Tablo stdout'a, metinler stderr'e gider.
/// Hatada 1, kullanım hatasında 2 döner.
func parcaliOlcumuKos(_ argumanlar: [String]) -> Int32 {
    guard let girdi = argumanlar.first else {
        FileHandle.standardError.write(Data("""
            kullanım: Listender listender-parcali-olcum <klasör|wav> [--gercek-zamanli]
                      [--durak <sn>] [--en-kisa <sn>] [--en-uzun <sn>] [--basislar <sn,sn,...>]

            """.utf8))
        return 2
    }

    func sayilar(_ ad: String) -> [Double]? {
        guard let sira = argumanlar.firstIndex(of: ad) else { return [] }
        guard sira + 1 < argumanlar.count else { return nil }
        let degerler = argumanlar[sira + 1].split(separator: ",").map { Double($0) }
        return degerler.contains(nil) ? nil : degerler.compactMap { $0 }
    }

    guard let durak = sayilar("--durak"), let enKisa = sayilar("--en-kisa"),
          let enUzun = sayilar("--en-uzun"), let basislar = sayilar("--basislar") else {
        FileHandle.standardError.write(Data("seçeneklerin değeri saniye olmalı: --durak 0.35, --basislar 2.9,6.4\n".utf8))
        return 2
    }
    let esikler = ParcaKesici.Esikler(
        durakSaniye: durak.first ?? Ayarlar.parcaDurakSaniye,
        enKisaParcaSaniye: enKisa.first ?? Ayarlar.parcaEnKisaSaniye,
        enUzunParcaSaniye: enUzun.first ?? Ayarlar.parcaEnUzunSaniye)
    let gercekZamanli = argumanlar.contains("--gercek-zamanli")

    var klasorMu: ObjCBool = false
    guard FileManager.default.fileExists(atPath: girdi, isDirectory: &klasorMu) else {
        FileHandle.standardError.write(Data("HATA: bulunamadı: \(girdi)\n".utf8))
        return 1
    }
    let sesler: [URL]
    if klasorMu.boolValue {
        do {
            sesler = try FileManager.default
                .contentsOfDirectory(at: URL(fileURLWithPath: girdi), includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "wav" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
        } catch {
            FileHandle.standardError.write(Data("HATA: klasör okunamadı: \(error)\n".utf8))
            return 1
        }
    } else {
        sesler = [URL(fileURLWithPath: girdi)]
    }

    var cikisKodu: Int32 = 0
    let bekle = DispatchSemaphore(value: 0)
    Task {
        do {
            let cozumleyici = Cozumleyici { FileHandle.standardError.write(Data("  \($0)\n".utf8)) }
            try await cozumleyici.yukle()

            FileHandle.standardError.write(Data(String(
                format: "eşikler: durak %.2f sn, en kısa %.1f sn, en uzun %.1f sn, %@\n",
                esikler.durakSaniye, esikler.enKisaParcaSaniye, esikler.enUzunParcaSaniye,
                gercekZamanli ? "gerçek zamanlı" : "bir kerede").utf8))
            print("| ses | süre (sn) | tek: bekleme (sn) | tek: kelime hatası | tek: biçim farkı "
                  + "| parça | parçalı: bekleme (sn) | parçalı: kelime hatası | parçalı: biçim farkı |")
            print("|---|---|---|---|---|---|---|---|---|")

            for ses in sesler {
                let ornekler = try SesDosyasi.oku16kHz(ses.path)
                let ad = ses.deletingPathExtension().lastPathComponent
                let dogruYolu = ses.deletingPathExtension().appendingPathExtension("txt")
                let dogru = klasorMu.boolValue ? try String(contentsOf: dogruYolu, encoding: .utf8) : nil

                let tekBasi = Date()
                let tek = try await tekSeferlikCoz(cozumleyici, ornekler, basislar: basislar)
                let tekBekleme = Date().timeIntervalSince(tekBasi)

                let parcali = try await parcaliCoz(
                    cozumleyici, ornekler, basislar: basislar, esikler: esikler, gercekZamanli: gercekZamanli)

                FileHandle.standardError.write(Data(
                    "\(ad) tek:     \(tek)\n\(ad) parçalı: \(parcali.metin)\n".utf8))

                func olcu(_ metin: String) -> String {
                    guard let dogru else { return "- | -" }
                    return String(format: "%%%.1f | %d",
                                  HizOlcumu.kelimeHataOrani(dogru: dogru, bulunan: metin) * 100,
                                  HizOlcumu.bicimFarki(dogru: dogru, bulunan: metin))
                }
                print(String(format: "| %@ | %.1f | %.2f | %@ | %d | %.2f | %@ |",
                             ad, Double(ornekler.count) / Ayarlar.ornekleme, tekBekleme, olcu(tek),
                             parcali.parcaSayisi, parcali.bekleme, olcu(parcali.metin)))
            }
        } catch {
            FileHandle.standardError.write(Data("HATA: \(error)\n".utf8))
            cikisKodu = 1
        }
        bekle.signal()
    }
    bekle.wait()
    return cikisKodu
}

/// Uygulamanın bugünkü yolu: kaydın tamamı tek seferde, basış varsa zaman damgalarıyla çözülür.
private func tekSeferlikCoz(_ cozumleyici: Cozumleyici, _ ornekler: [Float], basislar: [Double]) async throws -> String {
    let sonuc = try await cozumleyici.cozumleAyrintili(ornekler, kelimeZamanlari: !basislar.isEmpty)
    if basislar.isEmpty { return sonuc.metin }
    return Duzeltici.birlestir(Duzeltici.bolumlereAyir(sonuc.kelimeler, basislar: basislar))
}

/// Sesi 0,1 sn'lik bloklarla parçalı çözücüye verir ve tuş bırakılmış gibi sonucu bekler.
/// Hiç kesim olmazsa uygulamadaki gibi tek seferlik yola düşer.
private func parcaliCoz(
    _ cozumleyici: Cozumleyici, _ ornekler: [Float], basislar: [Double],
    esikler: ParcaKesici.Esikler, gercekZamanli: Bool
) async throws -> (metin: String, parcaSayisi: Int, bekleme: Double) {
    let parcali = ParcaliCozucu(esikler: esikler) { try await cozumleyici.cozumleAyrintili($0, kelimeZamanlari: $1) }
    let blok = Int(Ayarlar.ornekleme / 10)
    var kalanBasislar = basislar.sorted()
    let baslangic = Date()

    for bas in stride(from: 0, to: ornekler.count, by: blok) {
        let son = min(bas + blok, ornekler.count)
        if gercekZamanli {
            let bekleme = Double(son) / Ayarlar.ornekleme - Date().timeIntervalSince(baslangic)
            if bekleme > 0 { try await Task.sleep(nanoseconds: UInt64(bekleme * 1_000_000_000)) }
        }
        while let ilk = kalanBasislar.first, ilk * Ayarlar.ornekleme < Double(son) {
            parcali.basisEkle(ilk)
            kalanBasislar.removeFirst()
        }
        parcali.ornekEkle(Array(ornekler[bas..<son]))
    }

    let birakildi = Date()
    if let sonuc = try await parcali.bitir() {
        return (sonuc.metin, sonuc.parcaSayisi, Date().timeIntervalSince(birakildi))
    }
    let metin = try await tekSeferlikCoz(cozumleyici, ornekler, basislar: basislar)
    return (metin, 1, Date().timeIntervalSince(birakildi))
}
