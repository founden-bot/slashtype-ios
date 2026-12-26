import Observation
import StoreKit
import SwiftUI

/// The one thing the app sells: no limit on snippets, bought once and shared with the family. Apple keeps the record, so
/// it comes back on a new phone by itself or with Restore.
@MainActor
@Observable
final class Shop {
    static let product = "co.slashtype.ios.unlimited"
    private(set) var unlimited: Product?
    private(set) var loadFailed = false
    /// A purchase the person began on the App Store page, which the app has to finish.
    var asked = false
    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private var intents: Task<Void, Never>?
    @ObservationIgnored private let library: Library

    init(library: Library) { self.library = library }

    func start() async {
        if updates == nil {
            updates = Task { [weak self] in
                for await result in StoreKit.Transaction.updates {
                    guard case .verified(let t) = result else { continue }
                    await t.finish()
                    // A purchase that arrives here (one a parent approved, or made on another device) says so itself: Apple's
                    // list of what is owned can be a moment behind it. A refund is read from that list.
                    if t.productID == Self.product, t.revocationDate == nil { self?.library.set(unlimited: true) } else { await self?.readOwned() }
                }
            }
        }
        if intents == nil {
            intents = Task { [weak self] in
                for await intent in PurchaseIntent.intents where intent.product.id == Self.product { self?.asked = true }
            }
        }
        if UserDefaults.standard.bool(forKey: "asked-in-store") { asked = true }
        await readOwned()
        await load()
    }

    func load() async {
        if unlimited == nil { unlimited = try? await Product.products(for: [Self.product]).first }
        loadFailed = unlimited == nil
    }

    /// Whether this Apple account, or its family, holds the purchase now.
    @discardableResult
    func readOwned() async -> Bool {
        if UserDefaults.standard.bool(forKey: "samples") { return library.shared.unlimited }
        var owned = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.product, t.revocationDate == nil { owned = true }
        }
        library.set(unlimited: owned)
        return owned
    }

    enum Outcome { case bought, waiting, cancelled, failed }

    func buy(with purchase: PurchaseAction) async -> Outcome {
        await load()
        guard let unlimited else { return .failed }
        do {
            switch try await purchase(unlimited) {
            case .success(let result):
                guard case .verified(let t) = result else { return .failed }
                await t.finish()
                library.set(unlimited: true)
                return .bought
            case .pending: return .waiting
            case .userCancelled: return .cancelled
            @unknown default: return .failed
            }
        } catch { return .failed }
    }

    func restore() async -> Bool {
        if await readOwned() { return true }
        try? await AppStore.sync()
        return await readOwned()
    }
}
