import Testing

@testable import Conjuror

@MainActor
@Suite("On-device chat")
struct ChatStoreTests {
  @Test("Chat treats prefixes as text, streams cumulative replies and copies the latest answer")
  func chatConversation() async {
    let model = TestModel()
    var copied = ""
    let store = LauncherStore(
      settingsStore: SettingsStore(userDefaults: makeTestUserDefaults()),
      chatModel: model,
      writeToClipboard: { copied = $0 }
    )
    store.updateQuery("?")
    store.updateQuery("/Users/example")
    #expect(store.mode == .chat)
    #expect(model.prompts.isEmpty)
    store.openSelectedResult()
    #expect(store.query.isEmpty)
    store.updateQuery("!follow up")
    store.openSelectedResult()
    #expect(store.query == "!follow up")
    await store.chat.generation?.value
    store.openSelectedResult()
    await store.chat.generation?.value
    #expect(model.prompts == ["/Users/example", "!follow up"])
    store.revealSelectedResult()
    #expect(copied == "Reply 2")
    store.didHide()
    store.prepareForActivation()
    store.updateQuery("?draft")
    #expect(store.chat.turns.count == 2)
    store.newChat()
    #expect(store.query.isEmpty)
    #expect(store.chat.turns.isEmpty)
    #expect(model.prompts.isEmpty)
  }

  @Test("Unavailable chat keeps the draft and checks readiness again on submit")
  func retry() async {
    let model = TestModel()
    model.unavailableReason = "Still downloading"
    let store = LauncherStore(
      settingsStore: SettingsStore(userDefaults: makeTestUserDefaults()),
      chatModel: model
    )
    store.updateQuery("?Hello")
    store.openSelectedResult()
    #expect(store.chat.message == "Still downloading")
    #expect(store.query == "Hello")
    #expect(store.chat.turns.isEmpty)
    model.unavailableReason = nil
    store.openSelectedResult()
    await store.chat.generation?.value
    #expect(store.chat.copyableReply == "Reply 1")
  }

  @Test("A cancelled stream cannot overwrite the next conversation")
  func cancellation() async {
    let model = TestModel()
    let chat = ChatStore(model: model)
    model.onPartialReply = {
      model.onPartialReply = nil
      chat.reset()
      #expect(chat.submit("New"))
    }
    #expect(chat.submit("Old"))
    await chat.generation?.value
    await chat.generation?.value
    #expect(chat.turns.map(\.prompt) == ["New"])
    #expect(chat.copyableReply == "Reply 1")
  }

  @Test("Stop discards only the interrupted reply and restores the last answer")
  func stopDuringReply() async {
    let model = TestModel()
    let chat = ChatStore(model: model)
    #expect(!chat.submit(" \n "))
    #expect(chat.submit("First"))
    await chat.generation?.value
    model.onPartialReply = {
      #expect(!chat.submit("Ignored"))
      #expect(chat.copyableReply == nil)
      chat.stop()
    }
    #expect(chat.submit("Second"))
    await chat.generation?.value
    #expect(model.prompts == ["First", "Second"])
    #expect(chat.turns.map(\.prompt) == ["First"])
    #expect(chat.copyableReply == "Reply 1")
  }

  @Test("Failed generation clears partial output and reports the model's reason")
  func generationError() async {
    let model = TestModel()
    let chat = ChatStore(model: model)
    model.onPartialReply = {
      model.unavailableReason = "Model offline"
      throw TestError.launchFailed
    }
    #expect(chat.submit("Hello"))
    await chat.generation?.value
    #expect(chat.turns.last?.reply == "")
    #expect(chat.turns.last?.error == "Model offline")
    #expect(chat.copyableReply == nil)
    #expect(chat.generation == nil)
  }

  private final class TestModel: ChatModel {
    var unavailableReason: String?
    var prompts: [String] = []
    var onPartialReply: (() throws -> Void)?

    func respond(to prompt: String, update: (String) -> Void) async throws {
      prompts.append(prompt)
      update("Reply")
      try onPartialReply?()
      update("Reply \(prompts.count)")
    }

    func reset() {
      prompts.removeAll()
    }
  }
}
