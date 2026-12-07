import Foundation

/// Kayıt tuşu bırakıldıktan sonra metin yazılana kadar geçen aşamaların süreleri (saniye).
public struct AsamaSureleri: Sendable {
    /// Kayıt sürerken çözülen 30 sn'lik pencere sayısı.
    public var pencereSayisi = 0
    public var cozme: TimeInterval = 0
    public var duzeltme: TimeInterval = 0
    public var temizlik: TimeInterval = 0
    public var yapistirma: TimeInterval = 0
    /// Tuşun bırakıldığı andan yapıştırma bitene kadar; aşamalar arasındaki bekleme de içindedir.
    public var toplam: TimeInterval = 0

    public init() {}

    /// Log satırı: her süre milisaniyeye yuvarlanır.
    public var logSatiri: String {
        "aşama süreleri: pencere \(pencereSayisi), çözme \(milisaniye(cozme)) ms, düzeltme \(milisaniye(duzeltme)) ms, "
            + "temizlik \(milisaniye(temizlik)) ms, yapıştırma \(milisaniye(yapistirma)) ms, "
            + "toplam \(milisaniye(toplam)) ms"
    }

    private func milisaniye(_ saniye: TimeInterval) -> Int {
        Int((saniye * 1000).rounded())
    }
}
