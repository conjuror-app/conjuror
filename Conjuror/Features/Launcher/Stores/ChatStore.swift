import Combine
import Foundation
import FoundationModels

@MainActor
protocol ChatModel {
  var unavailableReason: String? { get }
  func respond(to prompt: String, update: (String) -> Void) async throws
  func reset()
}

@MainActor
final class LocalChatModel: ChatModel {
  private var transcript: Transcript?

  var unavailableReason: String? {
    switch SystemLanguageModel.default.availability {
    case .available: nil
    case .unavailable(.deviceNotEligible): "This Mac doesn’t support on-device chat."
    case .unavailable(.appleIntelligenceNotEnabled):
      "Turn on Apple Intelligence in System Settings to use Chat."
    case .unavailable(.modelNotReady):
      "The on-device model is still getting ready. Try again later."
    default: "The on-device model is unavailable. Try again later."
    }
  }

  func respond(to prompt: String, update: (String) -> Void) async throws {
    // Commit only completed turns so a stopped reply never affects a follow-up.
    let session: LanguageModelSession
    if let transcript {
      session = LanguageModelSession(model: SystemLanguageModel.default, transcript: transcript)
    } else {
      session = LanguageModelSession(
        model: SystemLanguageModel.default,
        instructions: "Give concise, helpful answers in plain text."
      )
    }
    for try await snapshot in session.streamResponse(to: prompt) {
      try Task.checkCancellation()
      update(snapshot.content)
    }
    try Task.checkCancellation()
    transcript = session.transcript
  }

  func reset() {
    transcript = nil
  }
}

@MainActor
final class ChatStore: ObservableObject {
  struct Turn: Identifiable {
    let id = UUID()
    let prompt: String
    var reply = ""
    var error: String?
  }

  @Published private(set) var turns: [Turn] = []
  @Published private(set) var message: String?
  @Published private(set) var generation: Task<Void, Never>?
  private let model: ChatModel

  init(model: ChatModel) {
    self.model = model
  }

  var copyableReply: String? {
    guard generation == nil, let last = turns.last, last.error == nil, !last.reply.isEmpty else {
      return nil
    }
    return last.reply
  }

  func checkAvailability() {
    message = model.unavailableReason
  }

  func submit(_ input: String) -> Bool {
    let prompt = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !prompt.isEmpty, generation == nil else { return false }
    checkAvailability()
    guard message == nil else { return false }

    let index = turns.count
    turns.append(Turn(prompt: prompt))
    generation = Task {
      do {
        try Task.checkCancellation()
        try await model.respond(to: prompt) { snapshot in
          guard !Task.isCancelled else { return }
          turns[index].reply = snapshot
        }
      } catch {
        guard !Task.isCancelled else { return }
        turns[index].reply = ""
        turns[index].error =
          switch error {
          case LanguageModelSession.GenerationError.exceededContextWindowSize:
            "Context limit reached. Shorten your prompt or start a new chat (⌘N)."
          case LanguageModelSession.GenerationError.guardrailViolation:
            "The model couldn’t answer that request. Try rephrasing it."
          case LanguageModelSession.GenerationError.unsupportedLanguageOrLocale:
            "The model doesn’t support this language or region."
          default:
            model.unavailableReason ?? "Couldn’t generate a reply. Try again."
          }
      }
      guard !Task.isCancelled else { return }
      generation = nil
    }
    return true
  }

  func stop() {
    guard let generation else { return }
    generation.cancel()
    self.generation = nil
    turns.removeLast()
  }

  func reset() {
    stop()
    turns.removeAll()
    model.reset()
    checkAvailability()
  }
}
