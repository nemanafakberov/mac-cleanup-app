import SwiftUI

struct MaintenanceView: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme
    @State private var selectedCategory: MaintenanceCategory = .all
    @State private var runningTaskID: String?
    @State private var completedTaskIDs: Set<String> = []

    private var filteredTasks: [MaintenanceTask] {
        guard selectedCategory != .all else { return MaintenanceRunner.tasks }
        return MaintenanceRunner.tasks.filter { $0.category == selectedCategory }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(.maintenance)

                HStack(spacing: 6) {
                    ForEach(MaintenanceCategory.allCases) { cat in
                        let count = cat == .all
                            ? MaintenanceRunner.tasks.count
                            : MaintenanceRunner.tasks.filter { $0.category == cat }.count
                        FilterChip(title: "\(cat.title) \(count)", isActive: selectedCategory == cat) {
                            selectedCategory = cat
                        }
                    }
                    Spacer()
                }
            }
            .headerInsets()

            Divider()

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(filteredTasks) { task in
                        DashboardCard(padding: 14) {
                            HStack(spacing: 14) {
                                Image(systemName: task.icon)
                                    .font(.title3)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 8) {
                                        Text(task.title)
                                            .font(.subheadline.weight(.semibold))
                                        if completedTaskIDs.contains(task.id) {
                                            BadgePill(text: L("Выполнено", "Done"), color: AppTheme.green)
                                        }
                                    }
                                    Text(task.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Button {
                                    runTask(task)
                                } label: {
                                    if runningTaskID == task.id {
                                        ProgressView().controlSize(.small)
                                            .frame(width: 82)
                                    } else {
                                        Text(L("Выполнить", "Run"))
                                            .frame(width: 82)
                                    }
                                }
                                .disabled(runningTaskID != nil)
                            }
                        }
                    }
                }
                .padding(24)
            }
        }
    }

    private func runTask(_ task: MaintenanceTask) {
        runningTaskID = task.id
        Task {
            let res = await MaintenanceRunner.run(task)
            switch res {
            case .success(let msg):
                completedTaskIDs.insert(task.id)
                state.showToast(msg)
            case .failure(let err):
                state.showToast(err.localizedDescription, isError: true)
            }
            runningTaskID = nil
        }
    }
}
