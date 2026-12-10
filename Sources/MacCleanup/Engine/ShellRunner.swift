import Foundation

struct ShellOutput: Sendable {
    let exitCode: Int32
    let stdout: String
    let stderr: String
}

enum ShellRunner {
    static var enrichedPATH: String {
        let home = SafetyGuard.homePath
        let candidates = [
            "\(home)/.local/bin",
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "\(home)/.npm-global/bin",
            "\(home)/.cargo/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin"
        ]
        let existing = ProcessInfo.processInfo.environment["PATH"] ?? ""
        var parts = candidates
        for p in existing.split(separator: ":").map(String.init) where !parts.contains(p) {
            parts.append(p)
        }
        return parts.joined(separator: ":")
    }

    static func findBinary(_ name: String) -> String? {
        let fm = FileManager.default
        for dir in enrichedPATH.split(separator: ":").map(String.init) {
            let full = "\(dir)/\(name)"
            if fm.isExecutableFile(atPath: full) {
                return full
            }
        }
        return nil
    }

    /// Runs a program and waits for it without holding a thread. Cancelling the task stops the program.
    static func run(_ executablePath: String, args: [String] = [], stdin: String? = nil, timeoutSeconds: TimeInterval = 30) async -> ShellOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = args
        process.currentDirectoryURL = URL(fileURLWithPath: NSTemporaryDirectory())

        var env = ProcessInfo.processInfo.environment
        env["PATH"] = enrichedPATH
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        let inPipe = stdin.map { _ in Pipe() }
        if let inPipe {
            process.standardInput = inPipe
        } else {
            process.standardInput = FileHandle.nullDevice
        }

        // Read while the process runs, otherwise large output fills the pipe buffer
        let drained = DispatchGroup()
        let output = PipeBuffer(outPipe, group: drained)
        let errors = PipeBuffer(errPipe, group: drained)
        let run = ProcessRun(process)

        if Task.isCancelled {
            return ShellOutput(exitCode: -3, stdout: "", stderr: L("Отменено", "Cancelled"))
        }

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                run.setContinuation(continuation)
                process.terminationHandler = { process in
                    let status = process.terminationStatus
                    let complete: @Sendable () -> Void = {
                        if run.timedOut {
                            run.finish(ShellOutput(exitCode: -2, stdout: "", stderr: L("Таймаут выполнения (\(Int(timeoutSeconds)) сек)", "Timed out (\(Int(timeoutSeconds)) s)")))
                        } else {
                            run.finish(ShellOutput(exitCode: status, stdout: output.text, stderr: errors.text))
                        }
                    }
                    // Wait for the pipes to drain without blocking a thread. Child processes
                    // may keep a pipe open, so after 2 s finish with whatever was read.
                    // finish runs once: whichever call comes first wins
                    drained.notify(queue: .global(), execute: complete)
                    DispatchQueue.global().asyncAfter(deadline: .now() + 2, execute: complete)
                }

                do {
                    try run.launch()
                } catch {
                    output.close()
                    errors.close()
                    run.finish(ShellOutput(exitCode: -1, stdout: "", stderr: error.localizedDescription))
                    return
                }

                if let stdin, let inPipe {
                    let writer = inPipe.fileHandleForWriting
                    // The process may exit without reading everything: we want a write error, not SIGPIPE
                    _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
                    DispatchQueue.global().async {
                        try? writer.write(contentsOf: Data(stdin.utf8))
                        try? writer.close()
                    }
                }

                DispatchQueue.global().asyncAfter(deadline: .now() + timeoutSeconds) {
                    run.stop(becauseOfTimeout: true)
                }
            }
        } onCancel: {
            run.stop(becauseOfTimeout: false)
        }
    }
}

/// The process and the continuation that must be resumed exactly once. All shared state is behind a lock.
private final class ProcessRun: @unchecked Sendable {
    private let process: Process
    private let lock = NSLock()
    private var launched = false
    private var didTimeOut = false
    private var continuation: CheckedContinuation<ShellOutput, Never>?

    init(_ process: Process) {
        self.process = process
    }

    var timedOut: Bool { lock.withLock { didTimeOut } }

    func setContinuation(_ continuation: CheckedContinuation<ShellOutput, Never>) {
        lock.withLock { self.continuation = continuation }
    }

    func launch() throws {
        try lock.withLock {
            try process.run()
            launched = true
        }
    }

    /// Ask the process to exit first, SIGKILL half a second later.
    func stop(becauseOfTimeout: Bool) {
        let pid: pid_t? = lock.withLock {
            // terminate() on a process that never launched throws an exception
            guard launched, process.isRunning else { return nil }
            if becauseOfTimeout { didTimeOut = true }
            process.terminate()
            return process.processIdentifier
        }
        guard let pid else { return }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { [self] in
            if lock.withLock({ process.isRunning }) {
                kill(pid, SIGKILL)
            }
        }
    }

    func finish(_ output: ShellOutput) {
        let continuation = lock.withLock {
            defer { self.continuation = nil }
            return self.continuation
        }
        continuation?.resume(returning: output)
    }
}

private final class PipeBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    private let handle: FileHandle
    private let group: DispatchGroup
    private var isOpen = true

    init(_ pipe: Pipe, group: DispatchGroup) {
        handle = pipe.fileHandleForReading
        self.group = group
        group.enter()
        handle.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                self?.close()
            } else {
                self?.lock.withLock { self?.data.append(chunk) }
            }
        }
    }

    /// End of data or the process never launched: stop reading.
    func close() {
        let wasOpen = lock.withLock {
            defer { isOpen = false }
            return isOpen
        }
        guard wasOpen else { return }
        handle.readabilityHandler = nil
        group.leave()
    }

    var text: String {
        lock.withLock { String(data: data, encoding: .utf8) ?? "" }
    }
}
