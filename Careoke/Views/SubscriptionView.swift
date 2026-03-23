//
//  SubscriptionView.swift
//  Careoke
//
//  Pro subscription paywall.

import SwiftUI
import StoreKit

struct SubscriptionView: View {
    @Environment(StoreKitManager.self) private var storeKit
    @Environment(\.dismiss) private var dismiss

    @State private var selectedProduct: Product?
    @State private var isPurchasing = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 8) {
                    Image(systemName: "star.circle.fill")
                        .font(.system(size: 60))
                        .foregroundStyle(.yellow)

                    Text("Careoke Pro")
                        .font(.title.bold())

                    Text("Unlock the full karaoke experience")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 24)

                // Features list
                VStack(alignment: .leading, spacing: 12) {
                    featureRow("Unlimited synced lyrics", icon: "music.note.list")
                    featureRow("No ads", icon: "xmark.shield")
                    featureRow("Karaoke extras (coming soon)", icon: "mic.fill")
                    featureRow("Priority widget updates", icon: "bolt.fill")
                }
                .padding(.horizontal, 24)

                Spacer()

                // Product options
                if storeKit.isLoading {
                    ProgressView()
                } else if storeKit.products.isEmpty {
                    Text("Products unavailable")
                        .foregroundStyle(.secondary)

                    Text("Configure StoreKit testing in Xcode:\nProduct > Scheme > Edit Scheme > StoreKit Configuration")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                } else {
                    VStack(spacing: 12) {
                        ForEach(storeKit.products) { product in
                            productButton(product)
                        }
                    }
                    .padding(.horizontal, 24)
                }

                // Purchase button
                if let product = selectedProduct {
                    Button {
                        Task { await purchase(product) }
                    } label: {
                        Text("Subscribe for \(product.displayPrice)/\(product.subscription?.subscriptionPeriod.unit == .month ? "month" : "year")")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.yellow)
                    .disabled(isPurchasing)
                    .padding(.horizontal, 24)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                // Legal links
                HStack(spacing: 16) {
                    Button("Terms of Use") {}
                        .font(.caption2)
                    Button("Privacy Policy") {}
                        .font(.caption2)
                }
                .foregroundStyle(.secondary)
                .padding(.bottom, 16)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task {
                await storeKit.loadProducts()
                selectedProduct = storeKit.products.first
            }
        }
    }

    private func featureRow(_ text: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.yellow)
                .frame(width: 24)
            Text(text)
                .font(.subheadline)
        }
    }

    private func productButton(_ product: Product) -> some View {
        Button {
            selectedProduct = product
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(product.displayName)
                        .font(.subheadline.bold())
                    Text(product.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(product.displayPrice)
                    .font(.subheadline.bold())
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(selectedProduct?.id == product.id ? Color.yellow : Color.gray.opacity(0.3), lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    private func purchase(_ product: Product) async {
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            if try await storeKit.purchase(product) != nil {
                dismiss()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
