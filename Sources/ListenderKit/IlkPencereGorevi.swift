import Foundation
import WhisperKit

/// WhisperKit'in uzun sesi çözme döngüsünden yalnız ilk pencereyi koşan görev.
///
/// İlk pencerenin segmentlerini toplar. İkinci pencere başlarken onun başlangıcını, yani
/// WhisperKit'in ilk pencereden sonra seçtiği atlama noktasını kaydeder ve görevi iptal eder;
/// iptal, döngünün bir sonraki `Task.checkCancellation` satırında görevi durdurur.
final class IlkPencereGorevi: TranscribeTask {
    private(set) var segmentler: [TranscriptionSegment] = []
    private(set) var sonrakiBaslangic: Int?
    private var acilanPencere = 0

    override func windowPreprocess(for paddedAudio: any AudioProcessorOutputType, seek: Int, segmentSize: Int) async {
        acilanPencere += 1
        guard acilanPencere == 2 else { return }
        sonrakiBaslangic = seek
        withUnsafeCurrentTask { $0?.cancel() }
    }

    override func windowPostProcess(
        seek: Int, segmentSize: Int, originalSegments: [TranscriptionSegment]
    ) async -> [TranscriptionSegment] {
        segmentler.append(contentsOf: originalSegments)
        return originalSegments
    }
}
