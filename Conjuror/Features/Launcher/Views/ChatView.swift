import SwiftUI

struct ChatView: View {
  @ObservedObject var chat: ChatStore
  let newChat: () -> Void
  let copyReply: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      if chat.turns.isEmpty {
        VStack(spacing: 8) {
          Image(systemName: "bubble.left.and.text.bubble.right")
            .font(.title)
            .foregroundStyle(.secondary)
          Text(chat.message ?? "What can I help with?")
            .font(.headline)
          Text("Only what you type is sent to the model on this Mac.")
            .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            ForEach(chat.turns) { turn in
              Text(verbatim: turn.prompt)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                .frame(maxWidth: .infinity, alignment: .trailing)
              if let error = turn.error {
                Text(error).foregroundStyle(.secondary)
              } else if !turn.reply.isEmpty {
                Text(verbatim: turn.reply)
                  .lineSpacing(3)
              }
            }
            if let message = chat.message {
              Text(message).foregroundStyle(.secondary)
            }
          }
          .textSelection(.enabled)
          .padding(.vertical, 14)
        }
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.top, for: .alignment)
      }

      Divider()
      HStack(spacing: 14) {
        Label("On this Mac", systemImage: "desktopcomputer")
        Spacer()
        if chat.generation != nil {
          ProgressView().controlSize(.small)
          Button("Stop  ⎋", action: chat.stop)
        } else if chat.copyableReply != nil {
          Button("Copy  ⌘↩", action: copyReply)
        } else {
          Text("Send  ↩")
        }
        Button("New chat  ⌘N", action: newChat)
          .keyboardShortcut("n")
      }
      .buttonStyle(.plain)
      .font(.caption)
      .foregroundStyle(.secondary)
      .frame(height: 36)
    }
    .padding(.horizontal, LauncherLayout.contentHorizontalPadding)
  }
}
