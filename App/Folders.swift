import SwiftUI

/// Which folder a snippet is in: none, one there is, or a new one.
struct FolderRow: View {
    @Binding var folder: String?
    let known: [String]
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        Menu {
            Picker("Folder", selection: $folder) {
                Text("None").tag(String?.none)
                ForEach(choices, id: \.self) { Text(verbatim: $0).tag(String?.some($0)) }
            }
            Button("New folder", systemImage: "folder.badge.plus") { name = ""; naming = true }
        } label: {
            HStack {
                Text("Folder").foregroundStyle(Color.primary)
                Spacer(minLength: 8)
                Text(folder ?? String(localized: "None")).foregroundStyle(Color.secondary).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Color.secondary)
            }
            .contentShape(.rect)
        }
        .accessibilityIdentifier("folder")
        .naming("New folder", $naming, $name) { folder = Folders.name($0, among: choices) ?? folder }
    }

    /// The person's own; before there are any, the two most people start with.
    private var choices: [String] {
        let some = known.isEmpty ? [String(localized: "Personal"), String(localized: "Work")] : known
        return some + [folder].compactMap { $0 }.filter { !some.contains($0) }
    }
}

/// The folders over the list, as on the keyboard: a tap shows one, a tap on the one shown renames or removes it.
struct FolderBar: View {
    @Environment(Library.self) private var library
    @Binding var chosen: String?
    @State private var naming = false
    @State private var name = ""
    @State private var renamed = ""

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(nil)
                ForEach(library.folders, id: \.self) { f in
                    // A tap chooses a folder, a tap on the chosen one opens what can be done with it. Not a menu on a long
                    // press: the bar is one row of a list, and a row has one such menu, whichever folder is held.
                    if chosen == f {
                        Menu {
                            Button("Rename folder", systemImage: "pencil") { renamed = f; name = f; naming = true }
                            Button("Remove folder, keep snippets", systemImage: "folder.badge.minus") { library.move(folder: f, to: nil) }
                        } label: { label(f) }
                            .menuStyle(.button).buttonStyle(.plain)
                            .accessibilityAddTraits(.isSelected).accessibilityIdentifier("folder-" + f)
                    } else { chip(f) }
                }
            }
        }
        .scrollIndicators(.hidden)
        .naming("Rename folder", $naming, $name) {
            guard let new = Folders.name($0, among: library.folders.filter { $0 != renamed }) else { return }
            let open = chosen == renamed  // asked first: a folder that is gone is no longer the chosen one
            library.move(folder: renamed, to: new)
            if open { chosen = new }
        }
    }

    private func chip(_ folder: String?) -> some View {
        Button { chosen = folder } label: { label(folder) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(chosen == folder ? .isSelected : [])
            .accessibilityIdentifier("folder-" + (folder ?? "all"))
    }

    private func label(_ folder: String?) -> some View {
        let on = chosen == folder
        return HStack(spacing: 5) {
            Text(folder ?? String(localized: "All")).font(.subheadline.weight(.medium)).lineLimit(1)
            if on, folder != nil { Image(systemName: "chevron.down").font(.caption2.weight(.bold)) }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .foregroundStyle(on ? Color.white : Color.primary)
        .background(on ? Color.brand : Color(uiColor: .secondarySystemGroupedBackground), in: .capsule)
        .contentShape(.capsule)
    }
}

enum Folders {
    /// A name as it is kept: trimmed, short enough for the keyboard, and the one there is when only its capitals differ.
    static func name(_ typed: String, among known: [String]) -> String? {
        let n = String(typed.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        return n.isEmpty ? nil : known.first { $0.caseInsensitiveCompare(n) == .orderedSame } ?? n
    }
}

private extension View {
    /// Asks for a folder's name.
    func naming(_ title: LocalizedStringKey, _ shown: Binding<Bool>, _ name: Binding<String>, _ done: @escaping (String) -> Void) -> some View {
        alert(title, isPresented: shown) {
            TextField("Folder", text: name)
            Button("Cancel", role: .cancel) {}
            Button("Save") { done(name.wrappedValue) }
        }
    }
}
