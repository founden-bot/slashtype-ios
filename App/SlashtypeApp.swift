import SwiftUI

@main
struct SlashtypeApp: App {
    @State private var library: Library
    @State private var shop: Shop
    @State private var cloud: Cloud
    @Environment(\.scenePhase) private var phase

    init() {
        let library = Library()
        _library = State(initialValue: library)
        _shop = State(initialValue: Shop(library: library))
        _cloud = State(initialValue: Cloud(library: library))
    }

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .tint(.brand)
                .environment(library)
                .environment(shop)
                .environment(cloud)
                .task { await shop.start() }
                .onChange(of: phase, initial: true) { _, now in if now == .active { Task { await cloud.read() } } }
        }
    }
}

extension Color {
    static let brand = Color("AccentColor")
}

enum KeyboardState {
    /// Whether the person turned Slashtype's keyboard on in Settings.
    static var isOn: Bool {
        (UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String])?.contains { $0.hasPrefix("co.slashtype.ios.keyboard") } ?? false
    }
}

enum Links {
    static let privacy = URL(string: "https://slashtype.co/legal/privacy")!
    static let terms = URL(string: "https://slashtype.co/legal/terms")!
    static let mac = URL(string: "https://slashtype.co/?utm_source=ios")!
    static let account = URL(string: "https://slashtype.co/app/settings")!
    static let help = URL(string: "mailto:hello@slashtype.co?subject=Slashtype%20for%20iPhone")!
}
