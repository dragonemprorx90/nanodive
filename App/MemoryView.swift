import AgentLoop
import SwiftUI

/// Everything OmniDive learned about the user, to read and to delete.
struct MemoryView: View {
    let memory: LongMemory
    @State private var facts: [String] = []
    @State private var confirming = false

    var body: some View {
        ThemedForm {
            if facts.isEmpty {
                Text("Nothing yet. Say “remember that I use Waze for directions”.")
                    .foregroundStyle(.secondary)
            } else {
                Section {
                    ForEach(facts.reversed(), id: \.self) { fact in
                        Text(fact)
                            .swipeActions {
                                Button("Forget", systemImage: "trash", role: .destructive) { forget(fact) }
                            }
                            .contextMenu {
                                Button("Forget", systemImage: "trash", role: .destructive) { forget(fact) }
                            }
                    }
                } footer: {
                    Text("Swipe left to forget one. OmniDive keeps the newest \(LongMemory.maxFacts).")
                }
                Button("Forget Everything", role: .destructive) { confirming = true }
                    .confirmationDialog("Forget everything OmniDive knows about you?", isPresented: $confirming, titleVisibility: .visible) {
                        Button("Forget Everything", role: .destructive) { forget("everything") }
                    }
            }
        }
        .navigationTitle("What OmniDive knows")
        .onAppear { facts = memory.facts }
    }

    private func forget(_ fact: String) {
        memory.forget(fact)
        withAnimation { facts = memory.facts }
    }
}
