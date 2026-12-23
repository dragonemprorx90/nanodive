import SwiftUI
import UIKit

/// The latest errors, kept between launches so the user can pass them on. Only messages the app showed, never commands.
enum Problems {
    private static let key = "problems"
    static var all: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func add(_ problem: String) {
        let stamp = Date.now.formatted(date: .abbreviated, time: .standard)
        UserDefaults.standard.set((["\(stamp)  \(problem)"] + all).prefix(30).map { $0 }, forKey: key)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

struct ProblemsView: View {
    @State private var problems: [String] = []

    var body: some View {
        ThemedForm {
            if problems.isEmpty {
                Text("No recent problems").foregroundStyle(.secondary)
            } else {
                Button("Copy All", systemImage: "doc.on.doc") { UIPasteboard.general.string = problems.joined(separator: "\n") }
                Section {
                    ForEach(problems.indices, id: \.self) { Text(problems[$0]).font(.footnote) }
                } footer: {
                    Text("Newest first. Only on this iPhone.")
                }
                Button("Clear", role: .destructive) {
                    Problems.clear()
                    problems = []
                }
            }
        }
        .navigationTitle("Recent problems")
        .onAppear { problems = Problems.all }
    }
}
