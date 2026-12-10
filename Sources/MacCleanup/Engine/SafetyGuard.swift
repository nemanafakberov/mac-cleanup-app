import AppKit
import Foundation

enum SafetyError: LocalizedError {
    case forbiddenPath(String)
    case symlinkNotAllowed(String)
    case missingPath(String)
    case operationFailed(String, String)

    var errorDescription: String? {
        switch self {
        case .forbiddenPath(let p):
            return L("Защищённый путь нельзя удалять: \(p)", "Protected path can’t be deleted: \(p)")
        case .symlinkNotAllowed(let p):
            return L("Символическая ссылка пропущена ради безопасности: \(p)", "Symbolic link skipped for safety: \(p)")
        case .missingPath(let p):
            return L("Файл или папка уже не существует: \(p)", "File or folder no longer exists: \(p)")
        case .operationFailed(let p, let reason):
            return L("Не удалось обработать \(p): \(reason)", "Couldn’t process \(p): \(reason)")
        }
    }
}

struct DeletionResult: Sendable {
    let freedBytes: Int64
    let succeededCount: Int
    let failures: [String]
}

enum SafetyGuard {
    static var homePath: String {
        FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
    }

    /// Эти пути и их родителей удалять нельзя.
    static var protectedExactPaths: Set<String> {
        let home = homePath
        return [
            "/",
            "/System",
            "/usr",
            "/bin",
            "/sbin",
            "/etc",
            "/var",
            "/private",
            "/private/etc",
            "/private/var",
            "/Library",
            "/Applications",
            "/Users",
            "/Volumes",
            home,
            "\(home)/Library",
            "\(home)/Desktop",
            "\(home)/Documents",
            "\(home)/Downloads",
            "\(home)/Movies",
            "\(home)/Music",
            "\(home)/Pictures",
            "\(home)/Public",
            "\(home)/Library/Application Support",
            "\(home)/Library/Containers",
            "\(home)/Library/Developer",
            "\(home)/Library/Group Containers",
            "\(home)/Library/Metadata",
            "\(home)/Library/Preferences",
            "\(home)/Library/LaunchAgents"
        ]
    }

    /// Префиксы, внутри которых удаление запрещено всегда (секреты, почта, сообщения, iCloud, системные файлы).
    static var protectedPrefixes: [String] {
        let home = homePath
        return [
            "/System/",
            "/usr/",
            "/bin/",
            "/sbin/",
            "/etc/",
            "/private/etc/",
            "/Library/Keychains",
            "\(home)/.ssh",
            "\(home)/.gnupg",
            "\(home)/.aws",
            "\(home)/.kube",
            "\(home)/.netrc",
            "\(home)/.docker",
            "\(home)/.config/gcloud",
            "\(home)/.config/gh",
            "\(home)/Library/Calendars",
            "\(home)/Library/Application Support/AddressBook",
            "\(home)/Library/Application Support/com.apple.TCC",
            "\(home)/Library/Application Support/MacCleanup",
            "\(home)/Library/Keychains",
            "\(home)/Library/Mail",
            "\(home)/Library/Messages",
            "\(home)/Library/Mobile Documents",
            "\(home)/Library/CloudStorage",
            "\(home)/Pictures/Photos Library.photoslibrary"
        ]
    }

    /// Корни, внутри которых разрешено прямое (без Корзины) удаление кэшей и логов.
    static var allowedPermanentRoots: [String] {
        let home = homePath
        return [
            "\(home)/Library/Caches/",
            "\(home)/Library/Logs/",
            "\(home)/Library/Developer/Xcode/DerivedData/",
            "\(home)/Library/Developer/Xcode/iOS DeviceSupport/",
            "\(home)/Library/Developer/CoreSimulator/Caches/",
            "\(home)/.npm/",
            "\(home)/.cache/",
            "\(home)/.gradle/caches/",
            "\(home)/.m2/repository/",
            "\(home)/.cargo/registry/cache/",
            "\(home)/.Trash/",
            "\(home)/.claude/cache/",
            "\(home)/Library/Application Support/Claude/Cache",
            "\(home)/Library/Application Support/Claude/Code Cache",
            "\(home)/Library/Application Support/Claude/GPUCache",
            "\(home)/Library/Application Support/Claude/DawnCache",
            "\(home)/Library/Application Support/Claude/DawnGraphiteCache",
            "\(home)/Library/Application Support/Claude/DawnWebGPUCache",
            "\(home)/Library/Application Support/discord/Cache",
            "\(home)/Library/Application Support/discord/Code Cache",
            "\(home)/Library/Application Support/discord/GPUCache",
            "\(home)/Library/Application Support/Figma/Cache",
            "\(home)/Library/Application Support/Figma/Code Cache",
            "\(home)/Library/Application Support/Figma/GPUCache",
            "\(home)/Library/Application Support/Postman/Cache",
            "\(home)/Library/Application Support/Postman/Code Cache",
            "\(home)/Library/Application Support/Postman/GPUCache",
            "\(home)/Library/Application Support/Spotify/PersistentCache",
            "\(home)/Library/Application Support/Slack/Cache",
            "\(home)/Library/Application Support/Slack/Code Cache",
            "\(home)/Library/Application Support/Slack/GPUCache",
            "\(home)/Library/Application Support/Notion/Cache",
            "\(home)/Library/Application Support/Notion/Code Cache",
            "\(home)/Library/Application Support/Notion/GPUCache",
            "\(home)/Library/Application Support/obsidian/Cache",
            "\(home)/Library/Application Support/obsidian/Code Cache",
            "\(home)/Library/Application Support/obsidian/GPUCache",
            "\(home)/Library/Application Support/Code/Cache",
            "\(home)/Library/Application Support/Code/CachedData",
            "\(home)/Library/Application Support/Code/Code Cache",
            "\(home)/Library/Application Support/Code/GPUCache",
            "\(home)/Library/Application Support/Cursor/Cache",
            "\(home)/Library/Application Support/Cursor/Code Cache",
            "\(home)/Library/Application Support/Cursor/GPUCache",
            "\(home)/Library/Application Support/Telegram Desktop/tdata/temp",
            "\(home)/Library/Application Support/Telegram Desktop/tdata/dumps"
        ] + externalTrashFolders().map { $0 + "/" }
    }

    /// Корзины текущего пользователя на подключённых дисках: /Volumes/<диск>/.Trashes/<uid>.
    static func externalTrashFolders() -> [String] {
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        var isDirectory: ObjCBool = false
        return trashFolders(volumes: volumes.map { $0.standardizedFileURL.path }, uid: getuid())
            .filter { FileManager.default.fileExists(atPath: $0, isDirectory: &isDirectory) && isDirectory.boolValue }
    }

    /// Только диски в /Volumes: у загрузочного корзина в домашней папке.
    static func trashFolders(volumes: [String], uid: uid_t) -> [String] {
        volumes
            .map(trimmingSlash)
            .filter { $0.hasPrefix("/Volumes/") && !$0.dropFirst("/Volumes/".count).contains("/") }
            .map { "\($0)/.Trashes/\(uid)" }
    }

    /// Проверяет, безопасно ли трогать указанный путь при заданной политике удаления.
    static func validatePath(_ rawPath: String, policy: DeletionPolicy) throws -> URL {
        let expanded = (rawPath as NSString).expandingTildeInPath
        // Относительный или пустой путь разрешился бы от текущей папки процесса
        guard expanded.hasPrefix("/") else {
            throw SafetyError.forbiddenPath(rawPath)
        }
        let url = URL(fileURLWithPath: expanded).standardizedFileURL
        let path = url.path

        if isProtected(path) {
            throw SafetyError.forbiddenPath(path)
        }

        let fm = FileManager.default
        guard fm.fileExists(atPath: path) else {
            throw SafetyError.missingPath(path)
        }

        let attrs = try? fm.attributesOfItem(atPath: path)
        if let fileType = attrs?[.type] as? FileAttributeType, fileType == .typeSymbolicLink {
            throw SafetyError.symlinkNotAllowed(path)
        }

        // Ссылка может стоять выше по пути, поэтому проверяем и настоящее расположение
        let real = (realPath(url.deletingLastPathComponent().path) as NSString)
            .appendingPathComponent(url.lastPathComponent)
        if isProtected(real) {
            throw SafetyError.forbiddenPath(real)
        }

        if policy == .permanent {
            let realHome = realPath(homePath)
            let realRoots = allowedPermanentRoots.map { $0.replacingOccurrences(of: homePath, with: realHome) }
            guard isInside(path, roots: allowedPermanentRoots), isInside(real, roots: realRoots) else {
                throw SafetyError.forbiddenPath(path)
            }
        }

        return url
    }

    /// Секреты, почта и прочие личные данные: не удаляются и не передаются в ИИ.
    static func isPrivate(_ path: String) -> Bool {
        // Регистр не учитываем: APFS по умолчанию его не различает
        let p = path.lowercased()
        return protectedPrefixes.contains { prefix in
            let q = trimmingSlash(prefix.lowercased())
            return p == q || p.hasPrefix(q + "/")
        }
    }

    private static func isProtected(_ path: String) -> Bool {
        if isPrivate(path) { return true }
        let p = path.lowercased()
        let all = protectedExactPaths.union(protectedPrefixes).map { trimmingSlash($0.lowercased()) }
        // Сам защищённый путь или папка, внутри которой он лежит
        if p == "/" || all.contains(where: { $0 == p || $0.hasPrefix(p + "/") }) { return true }
        // Целый диск или чужая домашняя папка
        let parent = (p as NSString).deletingLastPathComponent
        if parent == "/volumes" || parent == "/users" { return true }
        let trash = homePath.lowercased() + "/.trash/"
        return !p.hasPrefix(trash) && (p + "/").contains(".photoslibrary/")
    }

    private static func isInside(_ path: String, roots: [String]) -> Bool {
        roots.contains { root in
            let r = trimmingSlash(root)
            return path == r || path.hasPrefix(r + "/")
        }
    }

    private static func trimmingSlash(_ path: String) -> String {
        path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    private static func realPath(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Удаляет элементы с соблюдением политики (в Корзину или напрямую для кэшей).
    /// Асинхронная, чтобы удаление больших папок и ожидание Finder не держали главный поток.
    static func delete(paths: [(path: String, size: Int64)], policy: DeletionPolicy) async -> DeletionResult {
        let fm = FileManager.default
        let selfAppPath = Bundle.main.bundleURL.standardizedFileURL.path
        var freed: Int64 = 0
        var count = 0
        var failures: [String] = []

        for item in paths {
            do {
                let url = try validatePath(item.path, policy: policy)
                let path = url.path

                // Не удаляем папку, внутри которой запущен сам MacCleanup (например, из Xcode DerivedData)
                if selfAppPath.hasPrefix(path + "/") || selfAppPath == path {
                    if policy == .permanent {
                        let subRes = deleteChildren(of: url, skippingAncestorOf: selfAppPath)
                        freed += subRes.freedBytes
                        count += subRes.succeededCount
                        failures.append(contentsOf: subRes.failures)
                        continue
                    } else {
                        failures.append(L("Пропущено: внутри находится запущенный MacCleanup", "Skipped: the running MacCleanup is inside"))
                        continue
                    }
                }

                switch policy {
                case .trash:
                    var resultingURL: NSURL?
                    do {
                        try fm.trashItem(at: url, resultingItemURL: &resultingURL)
                    } catch {
                        // Приложения из App Store принадлежат root: переносит Finder, он спросит пароль
                        // Время с запасом: пользователь может вводить пароль
                        let res = await ShellRunner.run("/usr/bin/osascript", args: finderTrashArguments(for: path), timeoutSeconds: 180)
                        if res.exitCode != 0 {
                            throw SafetyError.operationFailed(url.lastPathComponent, finderFailureReason(res, fallback: error))
                        }
                        if fm.fileExists(atPath: path) {
                            throw SafetyError.operationFailed(url.lastPathComponent, error.localizedDescription)
                        }
                    }
                    freed += item.size
                    count += 1
                case .permanent:
                    let isRootCache = allowedPermanentRoots.contains { root in
                        let cleanRoot = root.hasSuffix("/") ? String(root.dropLast()) : root
                        return path == cleanRoot
                    }
                    if isRootCache {
                        let subRes = deleteChildren(of: url, skippingAncestorOf: selfAppPath)
                        freed += subRes.freedBytes
                        count += subRes.succeededCount
                        failures.append(contentsOf: subRes.failures)
                    } else {
                        try fm.removeItem(at: url)
                        freed += item.size
                        count += 1
                    }
                }
            } catch {
                failures.append(error.localizedDescription)
            }
        }

        return DeletionResult(freedBytes: freed, succeededCount: count, failures: failures)
    }

    static func finderFailureReason(_ result: ShellOutput, fallback: Error) -> String {
        if result.stderr.contains("-1743") {
            return L("нет разрешения управлять Finder. Включите его в «Системные настройки» → «Конфиденциальность и безопасность» → «Автоматизация» → MacCleanup", "no permission to control Finder. Enable it in System Settings → Privacy & Security → Automation → MacCleanup")
        }
        if result.stderr.contains("-128") {
            return L("удаление отменено", "deletion cancelled")
        }
        if result.exitCode == -2 {
            return L("Finder не ответил вовремя", "Finder didn’t respond in time")
        }
        let details = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        return details.isEmpty ? fallback.localizedDescription : details
    }

    /// Путь передаётся аргументом и не становится частью текста скрипта.
    static func finderTrashArguments(for path: String) -> [String] {
        [
            "-e", "on run argv",
            // Имя переменной не должно совпадать со словами Finder (например, target)
            "-e", "set itemToTrash to (POSIX file (item 1 of argv)) as alias",
            "-e", "tell application \"Finder\" to delete itemToTrash",
            "-e", "end run",
            path
        ]
    }

    private static func deleteChildren(of dirURL: URL, skippingAncestorOf selfAppPath: String) -> DeletionResult {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: nil, options: []) else {
            return DeletionResult(freedBytes: 0, succeededCount: 0, failures: [L("Нет доступа к \(dirURL.path)", "No access to \(dirURL.path)")])
        }

        var freed: Int64 = 0
        var count = 0
        var failures: [String] = []

        for child in children {
            let childPath = child.standardizedFileURL.path
            if selfAppPath == childPath || selfAppPath.hasPrefix(childPath + "/") {
                continue
            }
            let sz = DiskScanner.itemSize(at: child)
            do {
                try fm.removeItem(at: child)
                freed += sz
                count += 1
            } catch {
                failures.append("\(child.lastPathComponent): \(error.localizedDescription)")
            }
        }

        return DeletionResult(freedBytes: freed, succeededCount: count, failures: failures)
    }

    /// Есть ли полный доступ к диску: пробуем прочитать то, что без него закрыто.
    static func hasFullDiskAccess() -> Bool {
        let fm = FileManager.default

        // 1. Системная база TCC
        let tccDB = "/Library/Application Support/com.apple.TCC/TCC.db"
        let fd = open(tccDB, O_RDONLY)
        if fd >= 0 {
            close(fd)
            return true
        }

        // 2. Пользовательские TCC-защищённые папки
        let protectedDirs = [
            "\(homePath)/Library/Safari",
            "\(homePath)/Library/Mail",
            "\(homePath)/Library/Messages",
            "\(homePath)/Library/Application Support/com.apple.TCC"
        ]
        for dir in protectedDirs {
            if let _ = try? fm.contentsOfDirectory(atPath: dir) {
                return true
            }
        }

        // 3. Закладки и история Safari
        let safariPlist = "\(homePath)/Library/Safari/Bookmarks.plist"
        let sfd = open(safariPlist, O_RDONLY)
        if sfd >= 0 {
            close(sfd)
            return true
        }

        return false
    }

    /// Показывает этот .app в Finder, чтобы перетащить его в список «Полный доступ к диску».
    @MainActor
    static func revealCurrentAppInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    /// Открывает раздел «Полный доступ к диску» в Системных настройках.
    @MainActor
    static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Показывает файл или папку в Finder.
    @MainActor
    static func revealInFinder(_ path: String) {
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

// MARK: - Persistent Keep List (исключения пользователя)

actor KeepListStore {
    static let shared = KeepListStore()

    private let fileURL: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MacCleanup", isDirectory: true)
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        self.fileURL = appSupport.appendingPathComponent("keep.json")
    }

    func load() -> Set<String> {
        guard let data = try? Data(contentsOf: fileURL),
              let list = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return Set(list)
    }

    func add(_ path: String) {
        var current = load()
        current.insert(path)
        save(current)
    }

    private func save(_ set: Set<String>) {
        let sorted = Array(set).sorted()
        if let data = try? JSONEncoder().encode(sorted) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
