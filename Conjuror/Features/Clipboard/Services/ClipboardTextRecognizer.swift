import Foundation
import Vision

final class ClipboardTextRecognizer: @unchecked Sendable {
  private let queue = DispatchQueue(
    label: "dev.tombell.conjuror.clipboard-ocr",
    qos: .utility
  )

  func recognizeText(
    in imageURL: URL,
    for itemID: ClipboardItem.ID,
    completion: @escaping @MainActor (ClipboardItem.ID, String) -> Void
  ) {
    queue.async {
      let request = VNRecognizeTextRequest()
      let handler = VNImageRequestHandler(url: imageURL, options: [:])
      guard (try? handler.perform([request])) != nil,
        let observations = request.results
      else { return }

      let lines = observations.compactMap { $0.topCandidates(1).first?.string }
      let text = lines.joined(separator: "\n")
      guard !text.isEmpty else { return }

      Task { @MainActor in
        completion(itemID, text)
      }
    }
  }
}
