import Testing

@testable import ListenderKit

@Suite("Aşama süreleri")
struct AsamaSureleriTests {

    @Test("Aşama süreleri milisaniyeye yuvarlanarak yazılır")
    func asamaSureleriYazilir() {
        var sureler = AsamaSureleri()
        sureler.cozme = 1.2346
        sureler.duzeltme = 0
        sureler.temizlik = 0.0004
        sureler.yapistirma = 0.3215
        sureler.toplam = 1.7
        #expect(sureler.logSatiri == "aşama süreleri: pencere 0, çözme 1235 ms, düzeltme 0 ms, temizlik 0 ms, "
                + "yapıştırma 322 ms, toplam 1700 ms")
    }
}
