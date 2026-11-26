import StoreKit
import SwiftUI

enum SupportRegion {
    // ISO 3166-1 alpha-3 codes used by the App Store storefront.
    private static let donationCountries: Set<String> = [
        "RUS", "ARM", "AZE", "BLR", "KAZ", "KGZ", "MDA", "TJK", "TKM", "UZB"
    ]

    static func allowsDonations(countryCode: String?) -> Bool {
        guard let countryCode else { return false }
        return donationCountries.contains(countryCode.uppercased())
    }
}

struct SupportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var countryCode: String?
    @State private var isOpeningAppStore = false
    @State private var message = ""
    @State private var showsMessage = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Поддержать Flowy")
                    .font(.system(.headline, design: .rounded))
                Spacer()
                Button("Закрыть", systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }

            HStack(alignment: .top, spacing: 12) {
                Button {
                    Task { await openReviewPage() }
                } label: {
                    VStack(spacing: 10) {
                        ZStack {
                            Image(systemName: "star")
                                .opacity(isOpeningAppStore ? 0 : 1)
                            if isOpeningAppStore { ProgressView() }
                        }
                        .font(.system(size: 25, weight: .regular))
                        .frame(height: 30)

                        Text("Оценить в App Store")
                            .font(.caption.weight(.medium))
                            .multilineTextAlignment(.center)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 108)
                    .background(Color("CardBackground"), in: RoundedRectangle(cornerRadius: 18))
                    .contentShape(RoundedRectangle(cornerRadius: 18))
                }
                .disabled(isOpeningAppStore)
                .accessibilityIdentifier("support.rate")

                if SupportRegion.allowsDonations(countryCode: countryCode) {
                    Button {
                        message = "Спасибо за желание поддержать Flowy! Приём донатов пока недоступен."
                        showsMessage = true
                    } label: {
                        VStack(spacing: 10) {
                            Image(systemName: "dollarsign")
                                .font(.system(size: 25, weight: .regular))
                                .frame(height: 30)
                            Text("Поддержать деньгами")
                                .font(.caption.weight(.medium))
                                .multilineTextAlignment(.center)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 108)
                        .background(Color("CardBackground"), in: RoundedRectangle(cornerRadius: 18))
                        .contentShape(RoundedRectangle(cornerRadius: 18))
                    }
                    .accessibilityIdentifier("support.donate")
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .background(Color("PageBackground").ignoresSafeArea())
        .presentationDetents([.height(240), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .task {
            await updateStorefront()
            for await storefront in Storefront.updates {
                if Task.isCancelled { break }
                countryCode = storefront.countryCode
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await updateStorefront() } }
        }
        .alert("Поддержать Flowy", isPresented: $showsMessage) {
            Button("Понятно", role: .cancel) { }
        } message: {
            Text(message)
        }
    }

    private func updateStorefront() async {
        countryCode = await Storefront.current?.countryCode
    }

    private func openReviewPage() async {
        guard !isOpeningAppStore else { return }
        isOpeningAppStore = true
        defer { isOpeningAppStore = false }

        do {
            let result = try await AppTransaction.shared
            guard case .verified(let transaction) = result,
                  transaction.bundleID == Bundle.main.bundleIdentifier,
                  let appID = transaction.appID, appID > 0,
                  let url = URL(string: "https://apps.apple.com/app/id\(appID)?action=write-review") else {
                message = "Оценить Flowy можно будет после публикации приложения в App Store."
                showsMessage = true
                return
            }
            openURL(url) { accepted in
                if !accepted {
                    message = "Не удалось открыть App Store. Попробуй ещё раз позже."
                    showsMessage = true
                }
            }
        } catch {
            message = "Не удалось открыть App Store. Проверь подключение к интернету и попробуй ещё раз."
            showsMessage = true
        }
    }
}
