import SwiftUI

struct UpdatesView: View {
    @Environment(AppState.self) private var state
    @State private var upgradingID: String?

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(.updates) {
                if let report = state.updatesReport, !report.brewOutdated.isEmpty {
                    Button {
                        upgrade(nil)
                    } label: {
                        if upgradingID == "ALL" {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(L("Обновить всё в Homebrew (\(report.brewOutdated.count))", "Update all in Homebrew (\(report.brewOutdated.count))"))
                        }
                    }
                    .disabled(upgradingID != nil)
                }

                Button {
                    Task { await state.scanUpdates() }
                } label: {
                    Label(L("Проверить", "Check"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(state.isScanningUpdates)
            }
            .headerInsets()

            Divider()

            if let report = state.updatesReport {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        DashboardCard {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("macOS")
                                        .font(.headline)
                                    Spacer()
                                    if report.macOSUpdates.isEmpty {
                                        BadgePill(text: L("Актуально", "Up to date"), color: AppTheme.green)
                                    } else {
                                        BadgePill(text: L("Доступно: \(report.macOSUpdates.count)", "Available: \(report.macOSUpdates.count)"), color: AppTheme.amber)
                                    }
                                }

                                ForEach(report.macOSUpdates, id: \.self) { upd in
                                    Text(upd)
                                        .font(.subheadline)
                                }
                            }
                        }

                        DashboardCard {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Homebrew")
                                        .font(.headline)
                                    Spacer()
                                    if !report.brewAvailable {
                                        BadgePill(text: L("Не найден", "Not found"))
                                    } else if report.brewOutdated.isEmpty {
                                        BadgePill(text: L("Актуально", "Up to date"), color: AppTheme.green)
                                    } else {
                                        BadgePill(text: L("Устарело: \(report.brewOutdated.count)", "Outdated: \(report.brewOutdated.count)"), color: AppTheme.amber)
                                    }
                                }

                                if !report.brewOutdated.isEmpty {
                                    ForEach(report.brewOutdated) { item in
                                        Divider().opacity(0.3)
                                        HStack(spacing: 10) {
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 6) {
                                                    Text(item.name)
                                                        .font(.subheadline.weight(.semibold))
                                                    BadgePill(text: item.isCask ? "Cask" : "Formula")
                                                }
                                                Text("\(item.installedVersion) → \(item.currentVersion)")
                                                    .font(.caption.monospaced())
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            Button {
                                                upgrade(item)
                                            } label: {
                                                if upgradingID == item.id {
                                                    ProgressView().controlSize(.small)
                                                } else {
                                                    Text(L("Обновить", "Update"))
                                                }
                                            }
                                            .controlSize(.small)
                                            .disabled(upgradingID != nil)
                                        }
                                    }
                                }
                            }
                        }

                        DashboardCard {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Java (JDK)")
                                        .font(.headline)
                                    Spacer()
                                    if report.javaVersions.isEmpty {
                                        BadgePill(text: L("Не найдено", "Not found"))
                                    }
                                }

                                if !report.javaVersions.isEmpty {
                                    ForEach(report.javaVersions) { jdk in
                                        Divider().opacity(0.3)
                                        HStack(spacing: 10) {
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 8) {
                                                    Text("Java \(jdk.version)")
                                                        .font(.subheadline.weight(.semibold))
                                                    BadgePill(text: jdk.vendor)
                                                    BadgePill(text: jdk.arch, color: jdk.arch.contains("arm") ? .secondary : AppTheme.amber)
                                                }
                                                Text(jdk.path)
                                                    .font(.caption2.monospaced())
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                                    .truncationMode(.middle)
                                            }
                                            Spacer()
                                            RevealButton(path: jdk.path)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(24)
                }
            } else {
                EmptyScanView(
                    icon: "arrow.triangle.2.circlepath.circle",
                    title: L("Обновления ещё не проверялись", "Updates haven’t been checked yet"),
                    actionTitle: L("Проверить", "Check"),
                    isLoading: state.isScanningUpdates
                ) {
                    Task { await state.scanUpdates() }
                }
            }
        }
    }

    private func upgrade(_ item: BrewOutdatedItem?) {
        upgradingID = item?.id ?? "ALL"
        Task {
            switch await UpdatesScanner.upgradeHomebrew(item) {
            case .success(let message):
                state.showToast(message)
                await state.scanUpdates()
            case .failure(let error):
                state.showToast(error.localizedDescription, isError: true)
            }
            upgradingID = nil
        }
    }
}
