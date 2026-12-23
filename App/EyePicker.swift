import SwiftUI

struct EyePicker: View {
    @Binding var eye: EyeStyle
    @State private var search = ""

    var body: some View {
        ScrollView { EyeGrid(eye: $eye, search: search).padding() }
            .searchable(text: $search, prompt: "Search eyes")
            .overlay { if EyeStyle.matching(search).isEmpty { ContentUnavailableView.search(text: search) } }
            .sensoryFeedback(.selection, trigger: eye)
            .background(Backdrop())
            .navigationTitle("Eye")
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct EyeGrid: View {
    @Environment(\.theme) private var theme
    @Binding var eye: EyeStyle
    var search = ""

    var body: some View {
        let found = EyeStyle.matching(search)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), alignment: .top)], spacing: 16) {
            ForEach(EyeStyle.Group.allCases.filter { group in found.contains { $0.group == group } }, id: \.self) { group in
                Section {
                    ForEach(found.filter { $0.group == group }) { choice in
                        Button { eye = choice } label: {
                            VStack(spacing: 6) {
                                LiveEye(eye: choice, framesPerSecond: 15, share: 0.38)
                                    .frame(width: 72, height: 72)
                                    .background(.black)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(eye == choice ? theme.accent : .clear, lineWidth: 3))
                                    .scaleEffect(eye == choice ? 1.08 : 1)
                                    .animation(.spring(response: 0.35, dampingFraction: 0.5), value: eye)
                                Text(choice.title)
                                    .font(.caption)
                                    .multilineTextAlignment(.center)
                                    .foregroundStyle(eye == choice ? .primary : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityAddTraits(eye == choice ? .isSelected : [])
                        .accessibilityIdentifier("eye-\(choice.id)")
                    }
                } header: {
                    Text(group.rawValue)
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                }
            }
        }
    }
}
