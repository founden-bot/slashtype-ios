import SwiftUI

/// Turns a real customer reply into a reusable snippet by tapping customer details ("Sarah", "#4821", "3:00 PM")
/// and replacing them with `[blanks]` that are asked fresh each time.
struct MakeReusableView: View {
    @Binding var text: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var firstId: Int?
    @State private var secondId: Int?
    @State private var detail = ""
    @State private var label = "name"
    @State private var feedback: String?

    private let presets = ["name", "order", "time", "date", "code", "address", "price"]

    var body: some View {
        let tokens = BlankFill.tokens(in: text)
        let preview = BlankFill.replaceDetail(detail, withLabel: label, in: text)

        NavigationStack {
            Form {
                Section {
                    ChipFlow(spacing: 6) {
                        ForEach(tokens) { token in
                            let selected = isSelected(token, in: tokens)
                            if token.isBlank {
                                Text(verbatim: token.text)
                                    .font(.subheadline.monospaced().weight(.semibold))
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .foregroundStyle(Color.brand)
                                    .background(Color.brand.opacity(0.12), in: .capsule)
                                    .accessibilityIdentifier("existing-blank-" + token.text)
                            } else {
                                Button {
                                    tap(token, in: tokens)
                                } label: {
                                    Text(verbatim: token.text)
                                        .font(.subheadline)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .foregroundStyle(selected ? Color.white : Color.primary)
                                        .background(selected ? Color.brand : Color(.secondarySystemGroupedBackground), in: .capsule)
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(selected ? .isSelected : [])
                                .accessibilityIdentifier("token-\(token.id)")
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Tap a customer detail")
                } footer: {
                    Text("Tap one word, or tap a second word to select a phrase. Existing blanks stay highlighted.")
                }

                Section {
                    TextField("Detail to replace, such as Sarah or #4821", text: $detail)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("make-blank-detail")
                    TextField("Blank name, such as name", text: $label)
                        .font(.body.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("make-blank-label")
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(presets, id: \.self) { preset in
                                Button {
                                    label = preset
                                    feedback = nil
                                } label: {
                                    Text(verbatim: "[\(preset)]")
                                        .font(.footnote.monospaced().weight(.medium))
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .foregroundStyle(label == preset ? Color.white : Color.primary)
                                        .background(label == preset ? Color.brand : Color(.secondarySystemGroupedBackground), in: .capsule)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("preset-" + preset)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                } header: {
                    Text("Replace with a fill-in blank")
                } footer: {
                    if let feedback {
                        Text(feedback)
                    } else if let preview {
                        Text(preview.text).font(.footnote)
                    }
                }

                Section {
                    Button {
                        apply()
                    } label: {
                        let shown = BlankFill.cleanLabel(label) ?? "blank"
                        Text("Replace with [\(shown)]")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(preview == nil)
                    .accessibilityIdentifier("make-blank-apply")
                }
            }
            .navigationTitle("Make a detail blank")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("make-blank-done")
                }
            }
            .onChange(of: phase) { _, now in
                if now != .active {
                    // Do not leave a pasted customer detail sitting in the helper box across an interruption.
                    firstId = nil
                    secondId = nil
                    detail = ""
                }
            }
        }
    }

    private func isSelected(_ token: ReplyToken, in tokens: [ReplyToken]) -> Bool {
        guard !token.isBlank, let firstId else { return false }
        let second = secondId ?? firstId
        let low = min(firstId, second), high = max(firstId, second)
        return token.id >= low && token.id <= high
    }

    private func tap(_ token: ReplyToken, in tokens: [ReplyToken]) {
        feedback = nil
        guard let currentFirst = firstId else {
            firstId = token.id
            secondId = nil
            detail = token.text
            return
        }
        if secondId == nil, token.id == currentFirst {
            firstId = nil
            detail = ""
            return
        }
        if secondId == nil,
           let firstToken = tokens.first(where: { $0.id == currentFirst }),
           let span = BlankFill.spanText(from: firstToken, to: token, in: text, tokens: tokens) {
            secondId = token.id
            detail = span
            return
        }
        firstId = token.id
        secondId = nil
        detail = token.text
    }

    private func apply() {
        guard let result = BlankFill.replaceDetail(detail, withLabel: label, in: text) else { return }
        text = result.text
        firstId = nil
        secondId = nil
        detail = ""
        feedback = String(localized: "Replaced with \(result.blank).")
    }
}

/// Native iOS 17 wrapping layout for tappable reply tokens.
private struct ChipFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
