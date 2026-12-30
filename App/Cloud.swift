import Foundation
import Observation
import Security

/// A person's Slashtype library, the one their computers type from, read into this phone. Connecting is optional: the app
/// shows a code, slashtype.co asks the person to sign in and confirm it, and the phone gets a key that can read snippets
/// and add new ones, never change or delete one. The key stays in this phone's keychain; the keyboard never has it.
@MainActor
@Observable
final class Cloud {
    static let site = URL(string: "https://slashtype.co")!

    struct Pairing: Identifiable { let code: String; let secret: String; let url: URL; var id: String { code } }
    private struct Refusal: Decodable { let reason: String? }
    enum Trouble: Error { case offline, refused(String) }

    private(set) var isConnected = Keychain.read() != nil || UserDefaults.standard.bool(forKey: "sample-library")
    private(set) var isReading = false
    private(set) var isCopying = false
    // A reply from a previous connection must not fill a disconnected or different library.
    private(set) var connection = UUID()
    @ObservationIgnored private var currentRead: UUID?
    private(set) var trouble: String?
    @ObservationIgnored private let library: Library

    init(library: Library) { self.library = library }

    func startPairing() async throws -> Pairing {
        struct Answer: Decodable { let code: String; let secret: String; let url: URL }
        let a: Answer = try await send("api/apps/pair", form: ["app": "iphone", "from": "ios"])
        return Pairing(code: a.code, secret: a.secret, url: a.url)
    }

    /// Asks until the person confirmed the code on slashtype.co. True once connected; false when the code ran out.
    func finish(_ pairing: Pairing) async -> Bool {
        struct Answer: Decodable { let state: String; let key: String? }
        let session = connection
        while !Task.isCancelled && session == connection {
            if let a: Answer = try? await send("api/apps/pair/poll", form: ["secret": pairing.secret]) {
                guard !Task.isCancelled, session == connection else { return false }
                if a.state == "ready", let key = a.key {
                    guard Keychain.write(key) else { return false }
                    connection = UUID()
                    isConnected = true
                    await read()
                    return true
                }
                if a.state != "waiting" { return false }
            }
            try? await Task.sleep(for: .seconds(2))
        }
        return false
    }

    func read() async {
        guard isConnected, let key = Keychain.read(), !isReading, !isCopying else { return }
        _ = await refresh(key)
    }

    /// A read that began before a successful addition cannot discard that addition.
    @discardableResult
    private func refresh(_ key: String) async -> Bool {
        let request = UUID()
        currentRead = request
        isReading = true
        defer { if currentRead == request { currentRead = nil; isReading = false } }
        struct Item: Decodable { let keyword: String; let name: String?; let text: String }
        struct Answer: Decodable { let snippets: [Item] }
        do {
            let a: Answer = try await send("api/v1/snippets", key: key)
            guard request == currentRead, key == Keychain.read() else { return false }
            // Whether Return follows a snippet, and its folder, are this phone's own.
            let known = Dictionary(library.shared.synced.map { ($0.keyword, $0) }, uniquingKeysWith: { a, _ in a })
            library.set(synced: a.snippets.map { Snippet(id: known[$0.keyword]?.id ?? UUID(), keyword: $0.keyword, name: $0.name ?? "", text: $0.text, enter: known[$0.keyword]?.enter, folder: known[$0.keyword]?.folder) })
            trouble = nil
            return true
        } catch {
            if currentRead == request, key == Keychain.read() {
                trouble = String(localized: "Your library could not be read. Your snippets here are as they were last time.")
            }
            return false
        }
    }

    /// Only the three library fields travel. Copying neither moves nor edits the phone's original.
    private func insert(_ s: Snippet, key: String, copying: Bool) async throws {
        struct Answer: Decodable { let added: Added }
        struct Added: Decodable { let keyword: String }
        var fields = ["keyword": s.keyword, "name": s.name, "text": s.text]
        if copying { fields["from"] = "iphone_copy" }
        let answer: Answer = try await send("api/v1/snippets", key: key, json: fields)
        guard key == Keychain.read(), answer.added.keyword == s.keyword else { throw Trouble.offline }
        currentRead = nil
        isReading = false
        var item = s
        if copying { item = Snippet(keyword: s.keyword, name: s.name, text: s.text) }
        library.set(synced: [item] + library.shared.synced.filter { $0.keyword != s.keyword })
    }

    func add(_ s: Snippet) async -> String? {
        guard isConnected, let key = Keychain.read() else { return String(localized: "It is saved on your iPhone only.") }
        do {
            try await insert(s, key: key, copying: false)
            await read()
            return nil
        } catch Trouble.refused(let reason) {
            return reason == "exists" ? String(localized: "Your library already has this keyword, so this one is on your iPhone only.")
                : reason == "limit" ? String(localized: "Your free library is full, so this one is on your iPhone only.")
                : String(localized: "It is saved on your iPhone only.")
        } catch {
            return String(localized: "There is no connection, so it is saved on your iPhone only.")
        }
    }

    /// Recheck before writing. A shared team keyword is occupied too. POST never overwrites
    /// and will refuse a keyword taken in the meantime, even if a different device added it.
    func copy(_ chosen: [Snippet], for session: UUID) async -> String? {
        let offline = String(localized: "Check your internet connection and try again.")
        guard isConnected, !chosen.isEmpty, !isCopying, connection == session, let key = Keychain.read() else { return offline }
        isCopying = true
        defer { isCopying = false }
        guard await refresh(key) else { return offline }
        let plan = CopyPlan(local: library.snippets, remote: library.shared.synced)
        let problem = await plan.transfer(chosen) { s in
            guard !Task.isCancelled, connection == session, Keychain.read() == key else { throw Trouble.offline }
            try await insert(s, key: key, copying: true)
        }
        guard connection == session, !Task.isCancelled, key == Keychain.read() else { return offline }
        let checked = await refresh(key)
        return problem ?? (checked ? nil : offline)
    }

    func disconnect() {
        connection = UUID()
        currentRead = nil
        isReading = false
        Keychain.delete()
        isConnected = false
        trouble = nil
        library.set(synced: [])
    }

    private func send<T: Decodable>(_ path: String, key: String? = nil, form: [String: String]? = nil, json: [String: String]? = nil) async throws -> T {
        var request = URLRequest(url: Self.site.appendingPathComponent(path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        if let key { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        if let form {
            var c = URLComponents(); c.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            request.httpMethod = "POST"
            request.httpBody = c.percentEncodedQuery?.data(using: .utf8)
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        } else if let json {
            request.httpMethod = "POST"
            request.httpBody = try JSONEncoder().encode(json)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request), let status = (response as? HTTPURLResponse)?.statusCode else { throw Trouble.offline }
        guard (200 ..< 300).contains(status) else {
            // The key was turned off on slashtype.co: this phone is no longer connected.
            if status == 401, let key, key == Keychain.read() { disconnect() }
            throw Trouble.refused((try? JSONDecoder().decode(Refusal.self, from: data))?.reason ?? "")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

/// The library key, in this phone's keychain (never in a backup that could be read on another phone).
enum Keychain {
    private static let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "co.slashtype.library", kSecAttrAccount: "key"]

    static func read() -> String? {
        var out: CFTypeRef?
        let ask = item.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(ask as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ key: String) -> Bool {
        delete()
        return SecItemAdd(item.merging([kSecValueData: Data(key.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    static func delete() { SecItemDelete(item as CFDictionary) }
}
