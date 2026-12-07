import Foundation
import Testing

@testable import ListenderKit

@Suite("Log satırı biçimi")
struct GunlukTests {

    @Test("Log satırının saati milisaniyeyi de yazar")
    func milisaniyeYazilir() throws {
        let an = try #require(Calendar.current.date(from: DateComponents(
            year: 2026, month: 12, day: 7, hour: 13, minute: 57, second: 7, nanosecond: 123_400_000)))
        #expect(Gunluk.satir("kayıt", an: an) == "2026-12-07 13:57:07.123 kayıt\n")
    }
}
