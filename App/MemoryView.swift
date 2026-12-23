import AgentLoop
import SwiftUI

/// Everything OmniDive learned about the user, to read and to delete.
struct MemoryView: View {
    let memory: LongMemory
    @State private var facts: [String] = []
    @State private var lessons: [String] = []
    @State private var confirming = false

    var body: some View {
        ThemedForm {
            Section {
                if lessons.isEmpty {
                    Text("Nothing yet.").foregroundStyle(.secondary)
                }
                ForEach(lessons.reversed(), id: \.self) { lesson in
                    let parts = lesson.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(parts.first ?? lesson).font(.headline)
                        if parts.count > 1 { Text(parts[1]).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    .swipeActions {
                        Button("Forget", systemImage: "trash", role: .destructive) { forget(lesson) }
                    }
                    .contextMenu {
                        Button("Forget", systemImage: "trash", role: .destructive) { forget(lesson) }
                    }
                }
            } header: {
                Text("What you taught it")
            } footer: {
                Text("Tell it: “When I say good night, turn on Silent Mode.” Or show it: say “Let me show you how to…”, do it on your iPhone, then say “done”. It sees the names on your screen, not hidden passwords.")
            }
            if facts.isEmpty {
                Section("About you") {
                    Text("Nothing yet. Say “remember that I use Waze for directions”.")
                        .foregroundStyle(.secondary)
                }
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
                } header: {
                    Text("About you")
                } footer: {
                    Text("Swipe left to forget one. OmniDive keeps the newest \(LongMemory.maxFacts).")
                }
            }
            if !facts.isEmpty || !lessons.isEmpty {
                Button("Forget Everything", role: .destructive) { confirming = true }
                    .confirmationDialog("Forget everything you told and taught OmniDive?", isPresented: $confirming, titleVisibility: .visible) {
                        Button("Forget Everything", role: .destructive) { forget("everything") }
                    }
            }
        }
        .navigationTitle("What OmniDive knows")
        .onAppear(perform: load)
    }

    private func forget(_ fact: String) {
        memory.forget(fact)
        withAnimation { load() }
    }

    private func load() {
        facts = memory.facts
        lessons = memory.lessons
    }
}
