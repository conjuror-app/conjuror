import SwiftUI

struct LauncherSearchField: View {
  @Binding var query: String
  let mode: LauncherMode
  let onOpenSelected: () -> Void
  let onCycleMode: () -> Void
  let focusRequest: Int

  var body: some View {
    HStack(spacing: 10) {
      TextField(mode.placeholder, text: $text, axis: .horizontal)
        .focused($isFocused)
        .font(.system(size: 15, weight: .regular))
        .lineLimit(1)
        .textFieldStyle(.plain)
        .onChange(of: text) {
          query = text
          if text != query {
            text = query
          }
        }
        .onSubmit(onOpenSelected)

      if !text.isEmpty {
        Button {
          text = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 14))
            .foregroundStyle(.tertiary)
        }
        .buttonStyle(.plain)
        .help("Clear search")
        .accessibilityLabel("Clear search")
      }

      modeToken
    }
    .frame(height: LauncherLayout.searchFieldHeight)
    .task {
      text = query
      isFocused = true
    }
    .onChange(of: query) {
      text = query
    }
    .onChange(of: focusRequest) {
      DispatchQueue.main.async {
        isFocused = true
      }
    }
  }

  private var modeToken: some View {
    Button(action: onCycleMode) {
      if mode != .applications {
        Text(mode.displayName)
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(.primary)
          .padding(.horizontal, 10)
          .frame(height: 24)
          .background(.primary.opacity(0.12), in: Capsule())
      } else {
        HStack(spacing: 5) {
          Text(mode.displayName)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)

          Text("⇥")
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(.primary.opacity(0.07), in: Capsule())
      }
    }
    .buttonStyle(.plain)
    .help("\(mode.help) (Tab to switch)")
    .accessibilityLabel("\(mode.displayName). Press Tab to switch mode")
  }

  @State private var text = ""
  @FocusState private var isFocused: Bool
}
