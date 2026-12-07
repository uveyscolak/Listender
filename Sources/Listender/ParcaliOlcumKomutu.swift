import Foundation
import ListenderKit

/// `listender-parcali-olcum` tanı komutu: her sesi pencere pencere çözücüden iki kez geçirir; önce
/// ses bir kerede verilir, sonra kayıt hızında 0,1 sn'lik bloklarla beslenir. İki metnin birebir aynı
/// olup olmadığını, kelime hatasını, biçim farkını (büyük harf ve noktalama), bir kerede çözmenin
/// süresini ve gerçek hızda tuş bırakıldıktan sonraki beklemeyi yan yana yazar.
///
/// Girdi bir klasörse içindeki her wav aynı adlı txt'deki doğru metinle karşılaştırılır; tek wav
/// verilirse doğru metin aranmaz. `--basislar` düzeltme tuşu basış anlarıdır (kaydın başından saniye).
/// Tablo stdout'a, metinler stderr'e gider. Hatada 1, kullanım hatasında 2 döner.
func parcaliOlcumuKos(_ argumanlar: [String]) -> Int32 {
    guard let girdi = argumanlar.first else {
        FileHandle.standardError.write(Data("""
            kullanım: Listender listender-parcali-olcum <klasör|wav> [--basislar <sn,sn,...>]

            """.utf8))
        return 2
    }

    var basislar: [Double] = []
    if let sira = argumanlar.firstIndex(of: "--basislar") {
        let degerler = sira + 1 < argumanlar.count
            ? argumanlar[sira + 1].split(separator: ",").map { Double($0) } : [nil]
        guard !degerler.contains(nil) else {
            FileHandle.standardError.write(Data("--basislar sayı listesi olmalı: --basislar 2.9,6.4\n".utf8))
            return 2
        }
        basislar = degerler.compactMap { $0 }
    }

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

            print("| ses | süre (sn) | pencere | bir kerede: çözme (sn) | gerçek hızda: bekleme (sn) "
                  + "| kelime hatası | biçim farkı | birebir aynı |")
            print("|---|---|---|---|---|---|---|---|")

            for ses in sesler {
                let ornekler = try SesDosyasi.oku16kHz(ses.path)
                let ad = ses.deletingPathExtension().lastPathComponent
                let dogruYolu = ses.deletingPathExtension().appendingPathExtension("txt")
                let dogru = klasorMu.boolValue ? try String(contentsOf: dogruYolu, encoding: .utf8) : nil

                let kerede = try await pencereliCoz(cozumleyici, ornekler, basislar: basislar, gercekZamanli: false)
                let gercek = try await pencereliCoz(cozumleyici, ornekler, basislar: basislar, gercekZamanli: true)

                FileHandle.standardError.write(Data(
                    "\(ad) bir kerede:   \(kerede.metin)\n\(ad) gerçek hızda: \(gercek.metin)\n".utf8))

                let olcu = dogru.map {
                    String(format: "%%%.1f | %d",
                           HizOlcumu.kelimeHataOrani(dogru: $0, bulunan: gercek.metin) * 100,
                           HizOlcumu.bicimFarki(dogru: $0, bulunan: gercek.metin))
                } ?? "- | -"
                print(String(format: "| %@ | %.1f | %d | %.2f | %.2f | %@ | %@ |",
                             ad, Double(ornekler.count) / Ayarlar.ornekleme, gercek.pencereSayisi,
                             kerede.bekleme, gercek.bekleme, olcu,
                             gercek.metin == kerede.metin ? "evet" : "HAYIR"))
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

/// Sesi 0,1 sn'lik bloklarla pencere pencere çözücüye verir ve tuş bırakılmış gibi sonucu bekler.
/// `gercekZamanli` ise bloklar kayıt hızında verilir; değilse hepsi bir kerede verilir ve bekleme
/// çözmenin tamamının süresidir.
private func pencereliCoz(
    _ cozumleyici: Cozumleyici, _ ornekler: [Float], basislar: [Double], gercekZamanli: Bool
) async throws -> (metin: String, pencereSayisi: Int, bekleme: Double) {
    let pencereli = PencereliCozucu(coz: .cozumleyiciyle(cozumleyici))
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
            pencereli.basisEkle(ilk)
            kalanBasislar.removeFirst()
        }
        pencereli.ornekEkle(Array(ornekler[bas..<son]))
    }

    let birakildi = gercekZamanli ? Date() : baslangic
    let sonuc = try await pencereli.bitir(tumSes: ornekler)
    return (sonuc.metin, sonuc.pencereSayisi, Date().timeIntervalSince(birakildi))
}
