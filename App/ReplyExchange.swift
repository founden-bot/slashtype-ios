import SwiftUI

/// A document is untrusted until the recipient has read and chosen its rows.
struct ReplyExchange: Identifiable {
    let id = UUID()
    enum Mode { case send, receive([Snippet]), unreadable }
    let mode: Mode
}

struct ReplyExchangeView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<UUID>()
    @State private var paywall = false
    @State private var failed = false
    let exchange: ReplyExchange
    let saved: () -> Void

    private var sending: Bool { if case .send = exchange.mode { return true }; return false }
    var body: some View {
        NavigationStack {
            Group {
                switch exchange.mode {
                case .send: picker(library.snippets, occupied: [])
                case .receive(let incoming): picker(incoming, occupied: Set(library.shared.all.map(\.keyword)))
                case .unreadable:
                    ContentUnavailableView("Choose a Slashtype file up to 1 MB.", systemImage: "doc.badge.ellipsis")
                }
            }
            .navigationTitle(sending ? Text("Share replies") : Text("Import replies"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .sheet(isPresented: $paywall) {
            NavigationStack {
                PaywallView(reachedLimit: library.left == 0)
                    .toolbar {
                        if library.left > 0 {
                            ToolbarItem(placement: .cancellationAction) { Button("Close") { paywall = false } }
                        }
                    }
            }
        }
        .onChange(of: library.shared.unlimited) { _, owned in if owned { paywall = false } }
    }

    private func picker(_ rows: [Snippet], occupied: Set<String>) -> some View {
        let chosen = rows.filter { selected.contains($0.id) && !occupied.contains($0.keyword) }
        return List {
            Section {
                if sending {
                    Text("Check for private details. Anyone with the file can read the selected names, keywords and text.")
                } else {
                    Text("Choose replies to keep on this device. Existing keywords stay as they are.")
                }
            }.font(.subheadline)
            Section {
                ForEach(rows) { s in
                    let locked = occupied.contains(s.keyword)
                    let checked = !locked && selected.contains(s.id)
                    Button {
                        failed = false
                        if !selected.insert(s.id).inserted { selected.remove(s.id) }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: locked ? "lock" : (checked ? "checkmark.circle.fill" : "circle"))
                                .font(.title3).foregroundStyle(checked ? Color.brand : Color.secondary)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: s.keyword).font(.body.monospaced().bold())
                                if !s.name.isEmpty { Text(verbatim: s.name).font(.headline) }
                                Text(verbatim: s.text).font(.subheadline)
                                if locked { Text("You already have a snippet with this keyword.").font(.footnote).foregroundStyle(.secondary) }
                            }
                            .foregroundStyle(Color.primary).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }.contentShape(.rect)
                    }
                    .disabled(locked)
                    .accessibilityAddTraits(checked ? .isSelected : [])
                    .accessibilityIdentifier("reply-row")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if sending {
                    if let file = try? ReplyFile(chosen) {
                        ShareLink(item: file, message: Text("Open this file in Slashtype on iPhone or iPad.") + Text(verbatim: "\n" + ReplyFile.storePage), preview: SharePreview("Slashtype")) {
                            action(Text("Share replies"), count: chosen.count)
                        }
                        .id(selected).accessibilityIdentifier("share-file")
                    } else if chosen.isEmpty {
                        Button {} label: { action(Text("Share replies"), count: 0) }.disabled(true)
                    } else {
                        Text("Choose fewer or shorter replies.")
                    }
                } else {
                    if failed { Text("Your last change could not be saved. Check that this iPhone has free space.") }
                    if !library.shared.unlimited {
                        Text("\(library.snippets.count) of \(SharedLibrary.freeLimit) free").font(.footnote.monospacedDigit())
                    }
                    if !library.shared.unlimited && chosen.count > library.left {
                        Text("Choose fewer replies or unlock unlimited snippets.").font(.subheadline)
                        Button { paywall = true } label: { action(Text("Unlimited snippets"), count: chosen.count) }
                            .accessibilityIdentifier("more-room")
                    } else {
                        Button {
                            do {
                                try library.importReplies(chosen)
                                saved()
                                dismiss()
                            } catch { failed = true }
                        } label: { action(Text("Save"), count: chosen.count) }
                        .disabled(chosen.isEmpty).accessibilityIdentifier("import-file")
                    }
                }
            }
            .multilineTextAlignment(.center).buttonStyle(.borderedProminent).controlSize(.large)
            .padding(.horizontal).padding(.vertical, 10).background(.bar)
        }
    }

    private func action(_ label: Text, count: Int) -> some View {
        HStack {
            label.fontWeight(.semibold)
            Text(verbatim: "(\(count))").monospacedDigit()
        }.frame(maxWidth: .infinity, minHeight: 32)
    }
}
