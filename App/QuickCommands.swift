import SwiftUI

/// Commands the user kept, one per line in the settings. A tap starts a session and runs one.
struct QuickCommands: RawRepresentable, Equatable {
    static let setting = "quickCommands"
    private(set) var all: [String]

    init(rawValue: String) { all = rawValue.split(separator: "\n").map(String.init) }
    var rawValue: String { all.joined(separator: "\n") }

    /// Newest first, each once.
    mutating func add(_ command: String) {
        let line = command.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !line.isEmpty else { return }
        all = [line] + all.filter { $0 != line }
    }

    mutating func remove(_ command: String) { all.removeAll { $0 == command } }
}

struct QuickCommandRow: View {
    @Binding var commands: QuickCommands
    let run: (String) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(commands.all, id: \.self) { command in
                    Button { run(command) } label: {
                        Label(command, systemImage: "bolt.fill")
                            .font(.subheadline)
                            .lineLimit(1)
                            .frame(maxWidth: 240)
                            .fixedSize()
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(theme.glow.opacity(0.3), in: Capsule())
                    }
                    .buttonStyle(PressStyle())
                    .contextMenu {
                        Button("Remove", systemImage: "trash", role: .destructive) { commands.remove(command) }
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 24)
        }
        .accessibilityIdentifier("quick-commands")
    }
}
