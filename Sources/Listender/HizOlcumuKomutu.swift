import Foundation
import ListenderKit

/// `listender-hiz-olcumu` tanı komutu: klasördeki her wav'ı aynı adlı txt'deki doğru metinle
/// karşılaştırarak hem düz hem kelime zaman damgalı çözmede süreyi ve kelime hatasını ölçer.
///
/// Model bir kez yüklenir; her ses her kipte `tekrar` kez çözülür ve ortanca süre yazılır.
/// Tablo stdout'a, tek tek koşu süreleri stderr'e gider. Hatada 1, kullanım hatasında 2 döner.
func hizOlcumunuKos(_ argumanlar: [String]) -> Int32 {
    guard let klasor = argumanlar.first else {
        FileHandle.standardError.write(Data(
            "kullanım: Listender listender-hiz-olcumu <klasör> [--tekrar <n>]\n".utf8))
        return 2
    }

    var tekrar = 3
    if let sira = argumanlar.firstIndex(of: "--tekrar") {
        guard sira + 1 < argumanlar.count, let sayi = Int(argumanlar[sira + 1]), sayi > 0 else {
            FileHandle.standardError.write(Data("--tekrar pozitif tam sayı olmalı\n".utf8))
            return 2
        }
        tekrar = sayi
    }

    let sesler: [URL]
    do {
        sesler = try FileManager.default
            .contentsOfDirectory(at: URL(fileURLWithPath: klasor), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "wav" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    } catch {
        FileHandle.standardError.write(Data("HATA: klasör okunamadı: \(error)\n".utf8))
        return 1
    }
    guard !sesler.isEmpty else {
        FileHandle.standardError.write(Data("HATA: klasörde wav yok: \(klasor)\n".utf8))
        return 1
    }

    var cikisKodu: Int32 = 0
    let bekle = DispatchSemaphore(value: 0)
    Task {
        do {
            let cozumleyici = Cozumleyici { FileHandle.standardError.write(Data("  \($0)\n".utf8)) }
            try await cozumleyici.yukle()

            print("| ses | süre (sn) | çözme ortanca (sn) | kelime hatası | zamanlı çözme ortanca (sn) | zamanlı kelime hatası |")
            print("|---|---|---|---|---|---|")
            for ses in sesler {
                let dogru = try String(
                    contentsOf: ses.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
                let ornekler = try SesDosyasi.oku16kHz(ses.path)
                let sure = Double(ornekler.count) / Ayarlar.ornekleme
                let ad = ses.deletingPathExtension().lastPathComponent

                var satir = String(format: "| %@ | %.1f |", ad, sure)
                for kelimeZamanlari in [false, true] {
                    var sureler: [Double] = []
                    var enKotuHata = 0.0
                    for _ in 0..<tekrar {
                        let baslangic = Date()
                        let sonuc = try await cozumleyici.cozumleAyrintili(ornekler, kelimeZamanlari: kelimeZamanlari)
                        sureler.append(Date().timeIntervalSince(baslangic))
                        enKotuHata = max(enKotuHata, HizOlcumu.kelimeHataOrani(dogru: dogru, bulunan: sonuc.metin))
                    }
                    FileHandle.standardError.write(Data(String(
                        format: "%@ zamanlı=%@ süreler: %@\n", ad, kelimeZamanlari ? "evet" : "hayır",
                        sureler.map { String(format: "%.3f", $0) }.joined(separator: " ")).utf8))
                    satir += String(format: " %.2f | %%%.1f |", HizOlcumu.ortanca(sureler), enKotuHata * 100)
                }
                print(satir)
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
