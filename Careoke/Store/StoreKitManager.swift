//
//  StoreKitManager.swift
//  Careoke
//
//  StoreKit 2 subscription management for Careoke Pro.

import StoreKit

@Observable
final class StoreKitManager {
    private(set) var products: [Product] = []
    private(set) var purchasedProductIDs: Set<String> = []
    private(set) var isLoading = false

    var isPro: Bool { !purchasedProductIDs.isEmpty }

    // MARK: - Load Products

    func loadProducts() async {
        isLoading = true
        defer { isLoading = false }

        do {
            products = try await Product.products(for: StoreConstants.allProductIDs)
                .sorted { $0.price < $1.price }
        } catch {
            print("StoreKit: Failed to load products: \(error)")
        }
    }

    // MARK: - Purchase

    @discardableResult
    func purchase(_ product: Product) async throws -> Transaction? {
        let result = try await product.purchase()

        switch result {
        case .success(let verification):
            let transaction = try checkVerified(verification)
            purchasedProductIDs.insert(transaction.productID)
            await transaction.finish()
            return transaction

        case .userCancelled:
            return nil

        case .pending:
            return nil

        @unknown default:
            return nil
        }
    }

    // MARK: - Transaction Listener

    /// Call on app launch to handle pending/renewed transactions
    func listenForTransactions() async {
        // Check current entitlements first
        await checkEntitlements()

        // Listen for future updates
        for await result in Transaction.updates {
            if let transaction = try? checkVerified(result) {
                purchasedProductIDs.insert(transaction.productID)
                await transaction.finish()
            }
        }
    }

    // MARK: - Entitlements Check

    func checkEntitlements() async {
        var entitled: Set<String> = []
        for await result in Transaction.currentEntitlements {
            if let transaction = try? checkVerified(result) {
                entitled.insert(transaction.productID)
            }
        }
        purchasedProductIDs = entitled
    }

    // MARK: - Restore

    func restore() async throws {
        try await AppStore.sync()
        await checkEntitlements()
    }

    // MARK: - Helpers

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let value):
            return value
        case .unverified:
            throw StoreError.verificationFailed
        }
    }
}

enum StoreError: LocalizedError {
    case verificationFailed

    var errorDescription: String? {
        "Transaction verification failed"
    }
}
