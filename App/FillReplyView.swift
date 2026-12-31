import SwiftUI
import UniformTypeIdentifiers

/// Safe per-customer fill-in sections for any snippet with `[blanks]` (local or synced).
/// Never edits the saved snippet, refuses to copy while any blank is empty or has brackets,
/// clears values immediately after copying, and wipes all customer details on backgrounding/interruption.
struct FillReplySections: View {
    let snippet: Snippet
    @Environment(\.scenePhase) private var phase
    @State private var values: [String: String] = [:]
    @State private var tried = false
    @State private var notice: String?
    @FocusState private var focused: String?

    private var blanks: [BlankField] { BlankFill.uniqueBlanks(in: snippet.text) }
    private var rendered: String { BlankFill.render(snippet.text, values: values).text }
    private var issue: BlankFill.Issue? { BlankFill.firstIssue(in: blanks, values: values) }
    private var hasInput: Bool { values.values.contains { !$0.isEmpty } }

    var body: some View {
        Group {
            Section {
                ForEach(Array(blanks.enumerated()), id: \.element.id) { idx, field in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: field.title)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        TextField(field.raw, text: binding(for: field))
                            .autocorrectionDisabled()
                            .submitLabel(idx == blanks.count - 1 ? .done : .next)
                            .focused($focused, equals: field.id)
                            .onSubmit {
                                if idx + 1 < blanks.count {
                                    focused = blanks[idx + 1].id
                                } else {
                                    focused = nil
                                }
                            }
                            .accessibilityIdentifier("fill-\(field.label)")
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("Fill in for this customer")
            } footer: {
                Text("Saved blank. Copying or leaving this screen clears these details.")
            }

            Section {
                Text(rendered)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("fill-preview")
            } header: {
                Text("Message for this customer")
            } footer: {
                Group {
                    if tried, let issue {
                        switch issue {
                        case .empty(let f):
                            Text("Fill in \(f.label) before copying.").foregroundStyle(.red)
                        case .brackets(let f):
                            Text("Remove [ and ] from \(f.label) before copying.").foregroundStyle(.red)
                        }
                    } else if let notice {
                        Text(notice)
                    } else {
                        Text("Saved blank. Copying or leaving this screen clears these details.")
                    }
                }
                .accessibilityIdentifier("fill-status")
            }

            Section {
                Button {
                    copyFilled()
                } label: {
                    Label("Copy message", systemImage: "doc.on.doc")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("fill-copy")

                if hasInput || notice != nil {
                    Button {
                        clear(note: String(localized: "Ready for the next customer."))
                        focused = blanks.first?.id
                    } label: {
                        Label("Next customer", systemImage: "arrow.counterclockwise")
                    }
                    .accessibilityIdentifier("fill-clear")
                }
            }
        }
        .onChange(of: phase) { _, now in
            if now != .active {
                let hadValues = values.values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                values = [:]
                tried = false
                focused = nil
                if hadValues {
                    notice = String(localized: "Previous customer details were cleared when you left this screen.")
                }
            }
        }
    }

    private func binding(for field: BlankField) -> Binding<String> {
        Binding(
            get: { values[field.id] ?? "" },
            set: { newValue in
                if !newValue.isEmpty, newValue != (values[field.id] ?? "") { notice = nil }
                values[field.id] = newValue
            }
        )
    }

    private func copyFilled() {
        tried = true
        if let issue {
            focused = issue.field.id
            return
        }
        // Local-only clipboard copy expiring after 3 minutes so customer details do not linger or sync via Handoff.
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: rendered]],
            options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(3 * 60)]
        )
        values = [:]
        tried = false
        focused = nil
        notice = String(localized: "Copied. Fields cleared for the next customer.")
    }

    private func clear(note: String?) {
        values = [:]
        tried = false
        notice = note
    }
}

/// Dedicated sheet for reusing a local snippet with `[blanks]` for one customer without touching the saved template.
struct FillReplyView: View {
    let snippet: Snippet
    let onEdit: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                FillReplySections(snippet: snippet)
            }
            .navigationTitle(snippet.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .accessibilityIdentifier("fill-close")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") {
                        dismiss()
                        onEdit()
                    }
                    .accessibilityIdentifier("edit-template")
                }
            }
        }
    }
}
