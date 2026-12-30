import SwiftUI

/// The phone keeps every original, even after a successful copy. Only a separate
/// library copy can be edited on the computer. Do not mask a keyword shared by a team.
struct CopyPlan {
    enum State { case available, present, conflict }
    let available: [Snippet]
    private let states: [UUID: State]

    init(local: [Snippet], remote: [Snippet]) {
        let known = Dictionary(remote.map { ($0.keyword, $0) }, uniquingKeysWith: { first, _ in first })
        var states: [UUID: State] = [:]
        for s in local {
            guard let other = known[s.keyword] else {
                states[s.id] = .available
                continue
            }
            states[s.id] = other.text == s.text && other.name == s.name ? .present : .conflict
        }
        self.states = states
        available = local.filter { states[$0.id] == .available }
    }

    func state(of s: Snippet) -> State? { states[s.id] }

    /// Check the original selection against the latest library. A text changed
    /// on the phone since selection needs a fresh choice.
    @MainActor
    func transfer(_ chosen: [Snippet], insert: (Snippet) async throws -> Void) async -> String? {
        let selection = Set(chosen)
        var problem: String?
        for s in available where selection.contains(s) {
            do { try await insert(s) }
            catch Cloud.Trouble.refused("exists") { continue }
            catch Cloud.Trouble.refused("limit") {
                return String(localized: "Your library is full. Uncopied snippets stay here.")
            } catch Cloud.Trouble.refused("invalid") {
                problem = String(localized: "Check the length of the name, keyword and text.")
            } catch { return String(localized: "Check your internet connection and try again.") }
        }
        return problem
    }
}

struct ComputerLabel: View {
    var body: some View { Label("Use on a Mac or PC", systemImage: "laptopcomputer.and.iphone") }
}

struct ComputerNotice: View {
    var body: some View { Text("Once connected, new snippets go to your library. You choose which existing ones to copy.") }
}

struct CopySnippets: View {
    @Environment(Library.self) private var library
    @Environment(Cloud.self) private var cloud
    @State private var connecting = false
    @State private var selected = Set<UUID>()
    @State private var copied: Snippet?
    @State private var problem: String?
    @State private var query = ""

    var body: some View {
        Group {
            if cloud.isConnected {
                ScrollViewReader { reader in chooser(reader) }
            } else {
                List {
                    Section {
                        Button { connecting = true } label: {
                            Label("Connect your Slashtype library", systemImage: "laptopcomputer.and.iphone")
                        }
                        .accessibilityIdentifier("connect")
                    } footer: { ComputerNotice() }
                }
            }
        }
        .navigationTitle("Use on a Mac or PC")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(cloud.isCopying)
        .interactiveDismissDisabled(cloud.isCopying)
        .sheet(isPresented: $connecting) { ConnectView() }
        .onChange(of: cloud.connection) { _, _ in
            selected.removeAll()
            copied = nil
            problem = nil
            query = ""
        }
    }

    private func chooser(_ reader: ScrollViewProxy) -> some View {
        let plan = CopyPlan(local: library.snippets, remote: library.shared.synced)
        let chosen = plan.available.filter { selected.contains($0.id) }
        return List {
            Section {
                if let copied, plan.state(of: copied) == .present {
                    VStack(alignment: .leading, spacing: 5) {
                        Label("In your library", systemImage: "checkmark.circle.fill").font(.headline)
                        Text("Open Slashtype on your computer with the same account. Type this keyword in a draft.")
                        Text(verbatim: copied.keyword).font(.body.monospaced().bold()).textSelection(.enabled)
                    }
                    .accessibilityIdentifier("computer-success")
                }
                if let error = problem ?? cloud.trouble {
                    Label { Text(error) } icon: { Image(systemName: "exclamationmark.triangle") }
                }
                Text("Copies are separate. Your originals stay here. If you share your whole library, your team sees the copies.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .id("result")
            Section {
                ForEach(library.snippets.filter { $0.matches(query) }) { item in
                    let state = plan.state(of: item)
                    let checked = selected.contains(item.id) && state == .available
                    if state == .available {
                        Button {
                            if !selected.insert(item.id).inserted { selected.remove(item.id) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                    .font(.title3).foregroundStyle(checked ? Color.brand : Color.secondary)
                                if checked {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(verbatim: item.keyword).font(.body.monospaced().bold())
                                        if !item.name.isEmpty { Text(verbatim: item.name).font(.headline) }
                                        Text(verbatim: item.text).font(.subheadline)
                                    }.foregroundStyle(Color.primary).fixedSize(horizontal: false, vertical: true)
                                } else {
                                    Row(snippet: item)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(.rect)
                        }
                        .accessibilityAddTraits(checked ? .isSelected : [])
                        .disabled(cloud.isCopying)
                    } else {
                        HStack(spacing: 12) {
                            Image(systemName: state == .present ? "checkmark.circle" : "lock")
                                .font(.title3).foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 3) {
                                Row(snippet: item)
                                if state == .present {
                                    Text("In your library").font(.footnote)
                                } else {
                                    Text("Keyword in use. Change it here first.").font(.footnote)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } header: { Text("Copy to library") }
        }
        .searchable(text: $query, prompt: "Search")
        .refreshable { await cloud.read() }
        .safeAreaInset(edge: .bottom) {
            if !chosen.isEmpty || cloud.isCopying {
                Button {
                    let session = cloud.connection
                    problem = nil
                    copied = nil
                    query = ""
                    Task { @MainActor in
                        let why = await cloud.copy(chosen, for: session)
                        guard cloud.connection == session else { return }
                        problem = why
                        let after = CopyPlan(local: library.snippets, remote: library.shared.synced)
                        selected.formIntersection(after.available.map(\.id))
                        copied = chosen.first { after.state(of: $0) == .present }
                        reader.scrollTo("result", anchor: .top)
                    }
                } label: {
                    HStack {
                        if cloud.isCopying { ProgressView() }
                        else {
                            Text("Copy to library")
                            Text(verbatim: "(\(chosen.count))").monospacedDigit()
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.borderedProminent)
                .disabled(chosen.isEmpty || cloud.isCopying)
                .accessibilityIdentifier("copy-selection")
                .padding().background(.bar)
            }
        }
    }
}
