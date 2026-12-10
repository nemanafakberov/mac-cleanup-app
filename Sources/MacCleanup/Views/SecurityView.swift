import SwiftUI

struct SecurityView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(.security) {
                Button {
                    Task { await state.scanSecurity() }
                } label: {
                    Label(L("Проверить", "Check"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(state.isScanningSecurity)
            }
            .headerInsets()

            Divider()

            if state.securityChecks.isEmpty {
                EmptyScanView(
                    icon: "checkmark.shield",
                    title: L("Защита ещё не проверялась", "Protection hasn’t been checked yet"),
                    actionTitle: L("Проверить", "Check"),
                    isLoading: state.isScanningSecurity
                ) {
                    Task { await state.scanSecurity() }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let diff = state.securityDiff {
                            DashboardCard {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(L("С прошлой проверки", "Since the last check"))
                                            .font(.headline)
                                        Spacer()
                                        if let prevDate = diff.previousDate {
                                            Text(L("Прошлая: \(prevDate.formatted(date: .abbreviated, time: .shortened))", "Previous: \(prevDate.formatted(date: .abbreviated, time: .shortened))"))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }

                                    if diff.previousDate == nil {
                                        Text(L("Это первая проверка, сравнивать пока не с чем.", "This is the first check, nothing to compare with yet."))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    } else if diff.changes.isEmpty {
                                        Text(L("Изменений нет.", "No changes."))
                                            .font(.subheadline)
                                    } else {
                                        ForEach(diff.changes, id: \.self) { change in
                                            HStack(spacing: 6) {
                                                Image(systemName: "exclamationmark.circle.fill")
                                                    .foregroundStyle(AppTheme.amber)
                                                Text(change)
                                                    .font(.subheadline)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Text(L("Системная защита", "System protection"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            ForEach(state.securityChecks) { check in
                                DashboardCard(padding: 14) {
                                    HStack(alignment: .top, spacing: 14) {
                                        Image(systemName: check.status.icon)
                                            .font(.title3)
                                            .foregroundStyle(check.status.color)
                                            .frame(width: 24)

                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 8) {
                                                Text(check.title)
                                                    .font(.subheadline.weight(.semibold))
                                                BadgePill(text: check.status.title, color: check.status.color)
                                            }
                                            Text(check.detail)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                            if let rec = check.recommendation {
                                                Text(rec)
                                                    .font(.caption)
                                                    .foregroundStyle(AppTheme.amber)
                                                    .padding(.top, 2)
                                            }
                                        }

                                        Spacer()

                                        if check.id == "fda" && check.status != .ok {
                                            Button(L("Открыть настройки", "Open Settings")) {
                                                SafetyGuard.openFullDiskAccessSettings()
                                            }
                                            .controlSize(.small)
                                        }
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(L("Расширения Google Chrome (\(state.chromeExtensions.count))", "Google Chrome extensions (\(state.chromeExtensions.count))"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                let untrusted = state.chromeExtensions.filter { !$0.isTrusted }.count
                                if untrusted > 0 {
                                    BadgePill(text: L("Не проверено: \(untrusted)", "Not reviewed: \(untrusted)"), color: AppTheme.amber)
                                } else if !state.chromeExtensions.isEmpty {
                                    BadgePill(text: L("Все доверенные", "All trusted"), color: AppTheme.green)
                                }
                            }

                            if state.chromeExtensions.isEmpty {
                                DashboardCard(padding: 14) {
                                    Text(L("Расширений не найдено.", "No extensions found."))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                ForEach(state.chromeExtensions) { ext in
                                    DashboardCard(padding: 14) {
                                        HStack(alignment: .top, spacing: 12) {
                                            VStack(alignment: .leading, spacing: 3) {
                                                HStack(spacing: 8) {
                                                    Text(ext.name)
                                                        .font(.subheadline.weight(.semibold))
                                                    Text("v\(ext.version)")
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                    BadgePill(text: ext.profile)
                                                    if ext.isTrusted {
                                                        BadgePill(text: L("Доверенное", "Trusted"), color: AppTheme.green)
                                                    } else if !ext.sensitivePermissions.isEmpty {
                                                        BadgePill(text: L("Широкие права", "Broad permissions"), color: AppTheme.amber)
                                                    }
                                                }
                                                Text("ID: \(ext.extensionID)")
                                                    .font(.caption2.monospaced())
                                                    .foregroundStyle(.secondary)
                                                if !ext.sensitivePermissions.isEmpty {
                                                    Text(L("Права: \(ext.sensitivePermissions.joined(separator: ", "))", "Permissions: \(ext.sensitivePermissions.joined(separator: ", "))"))
                                                        .font(.caption2)
                                                        .foregroundStyle(ext.isTrusted ? .secondary : AppTheme.amber)
                                                }
                                            }

                                            Spacer()

                                            Button(ext.isTrusted ? L("Убрать доверие", "Remove trust") : L("Доверять", "Trust")) {
                                                Task { await state.toggleTrustedChromeExtension(ext) }
                                            }
                                            .controlSize(.small)

                                            RevealButton(path: ext.path)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(24)
                }
            }
        }
    }
}
