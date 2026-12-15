import Darwin
import Foundation
import IOKit
import Metal

struct HardwareInfo: Sendable {
    let hostName: String
    let modelDisplayName: String
    let cpuBrand: String
    let physicalCores: Int
    let logicalCores: Int
    let memoryBytes: UInt64
    let gpuName: String
    let osVersion: String
    let architecture: String

    var summaryForClipboard: String {
        L("""
        Устройство: \(hostName) (\(modelDisplayName))
        CPU: \(cpuBrand) · \(physicalCores) ядер · \(logicalCores) потоков
        Память: \(String(format: "%.1f GB", Double(memoryBytes) / 1_073_741_824.0))
        GPU: \(gpuName)
        Система: \(osVersion) · \(architecture)
        """, """
        Device: \(hostName) (\(modelDisplayName))
        CPU: \(cpuBrand) · \(physicalCores) cores · \(logicalCores) threads
        Memory: \(String(format: "%.1f GB", Double(memoryBytes) / 1_073_741_824.0))
        GPU: \(gpuName)
        System: \(osVersion) · \(architecture)
        """)
    }

    static func current() -> HardwareInfo {
        let hostName = Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        let modelID = sysctlString("hw.model") ?? "Mac"
        let cpuBrand = sysctlString("machdep.cpu.brand_string") ?? "Apple Silicon"
        let phys = sysctlInt("hw.physicalcpu") ?? ProcessInfo.processInfo.processorCount
        let log = sysctlInt("hw.ncpu") ?? ProcessInfo.processInfo.processorCount
        let mem = ProcessInfo.processInfo.physicalMemory
        let gpu = MTLCreateSystemDefaultDevice()?.name ?? cpuBrand
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osStr = "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        #if arch(arm64)
        let arch = "ARM64"
        #else
        let arch = "x86_64"
        #endif

        return HardwareInfo(
            hostName: hostName,
            modelDisplayName: mapModelName(modelID),
            cpuBrand: cpuBrand,
            physicalCores: phys,
            logicalCores: log,
            memoryBytes: mem,
            gpuName: gpu,
            osVersion: osStr,
            architecture: arch
        )
    }

    private static func sysctlString(_ name: String) -> String? {
        var size: size_t = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return cString(buffer)
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    private static func mapModelName(_ id: String) -> String {
        let table: [String: String] = [
            "Mac15,12": "MacBook Air · 13″ · M3",
            "Mac15,13": "MacBook Air · 15″ · M3",
            "Mac14,2": "MacBook Air · 13″ · M2",
            "Mac14,15": "MacBook Air · 15″ · M2",
            "Mac16,12": "MacBook Air · 13″ · M4",
            "Mac16,13": "MacBook Air · 15″ · M4",
            "Mac15,3": "MacBook Pro · 14″ · M3",
            "Mac15,6": "MacBook Pro · 14″ · M3 Pro",
            "Mac15,7": "MacBook Pro · 16″ · M3 Pro",
            "Mac16,1": "MacBook Pro · 14″ · M4",
            "Mac16,6": "MacBook Pro · 14″ · M4 Pro",
            "Mac16,7": "MacBook Pro · 16″ · M4 Pro"
        ]
        return table[id] ?? id
    }
}

struct ProcessStat: Identifiable, Sendable {
    let id: String
    let name: String
    let appBundlePath: String?
    let processCount: Int
    let cpuPercent: Double
    let memoryBytes: Int64
}

struct BatteryTelemetry: Sendable {
    var percent: Int = 0
    var isCharging: Bool = false
    var externalConnected: Bool = false
    var cycleCount: Int = 0
    var voltageV: Double = 0
    var amperageMA: Int = 0
    var temperatureC: Double? = nil
    var fullChargeCapacity: Int = 0
    var designCapacity: Int = 0
    var officialMaxCapacityPercent: Int? = nil
    var officialCondition: String? = nil
    var adapterWatts: Int = 0
    var adapterVoltageV: Int = 0
    var systemPowerW: Double = 0

    var healthPercent: Int? {
        if let official = officialMaxCapacityPercent {
            return official
        }
        guard designCapacity > 0, fullChargeCapacity > 0 else { return nil }
        return min(100, Int((Double(fullChargeCapacity) / Double(designCapacity) * 100.0).rounded()))
    }
}

struct NVMeSMARTTelemetry: Sendable {
    var available: Bool = false
    var healthPercent: Int = 100
    var temperatureC: Int? = nil
    var totalWrittenTB: Double = 0
    var totalReadTB: Double = 0
    var powerCycles: UInt64 = 0
    var powerOnHours: UInt64 = 0
    var mediaErrors: UInt64 = 0
    var hasCriticalWarning: Bool = false
}

struct LiveSystemMetrics: Sendable {
    var cpuPercent: Double = 0
    var memoryPercent: Double = 0
    var memoryUsedGB: Double = 0
    var gpuPercent: Double = 0
    var gpuRendererPercent: Double = 0
    var gpuTilerPercent: Double = 0
    var cpuTemperatureC: Double? = nil
    var thermalLabel: String = L("Норма", "Normal")
    var thermalIsElevated: Bool = false
    var netUpBytesPerSec: Double = 0
    var netDownBytesPerSec: Double = 0
    var sessionNetUpBytes: UInt64 = 0
    var sessionNetDownBytes: UInt64 = 0
    var localIPv4: String = "—"
    var diskReadBytesPerSec: Double = 0
    var diskWriteBytesPerSec: Double = 0
    var battery: BatteryTelemetry = BatteryTelemetry()
    var smart: NVMeSMARTTelemetry = NVMeSMARTTelemetry()
    var cpuHistory: [Double] = []
    var gpuHistory: [Double] = []
    var netDownHistory: [Double] = []
    var topCPUProcesses: [ProcessStat] = []
    var topMemProcesses: [ProcessStat] = []
}

/// Apple Silicon temperature sensors through the private IOHIDEventSystemClient; no root needed.
private final class AppleSiliconTempReader {
    private typealias CreateClientFn = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    private typealias SetMatchingFn = @convention(c) (CFTypeRef, CFDictionary) -> Void
    private typealias CopyServicesFn = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    private typealias CopyPropertyFn = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    private typealias CopyEventFn = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias GetFloatValueFn = @convention(c) (CFTypeRef, Int32) -> Double

    private let handle: UnsafeMutableRawPointer?
    private let client: CFTypeRef?
    private let copyServices: CopyServicesFn?
    private let copyProperty: CopyPropertyFn?
    private let copyEvent: CopyEventFn?
    private let getFloat: GetFloatValueFn?

    init() {
        let h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
        self.handle = h
        guard let h,
              let createSym = dlsym(h, "IOHIDEventSystemClientCreate"),
              let matchSym = dlsym(h, "IOHIDEventSystemClientSetMatching"),
              let servicesSym = dlsym(h, "IOHIDEventSystemClientCopyServices"),
              let propSym = dlsym(h, "IOHIDServiceClientCopyProperty"),
              let eventSym = dlsym(h, "IOHIDServiceClientCopyEvent"),
              let floatSym = dlsym(h, "IOHIDEventGetFloatValue") else {
            self.client = nil
            self.copyServices = nil
            self.copyProperty = nil
            self.copyEvent = nil
            self.getFloat = nil
            return
        }

        let createClient = unsafeBitCast(createSym, to: CreateClientFn.self)
        let setMatching = unsafeBitCast(matchSym, to: SetMatchingFn.self)
        self.copyServices = unsafeBitCast(servicesSym, to: CopyServicesFn.self)
        self.copyProperty = unsafeBitCast(propSym, to: CopyPropertyFn.self)
        self.copyEvent = unsafeBitCast(eventSym, to: CopyEventFn.self)
        self.getFloat = unsafeBitCast(floatSym, to: GetFloatValueFn.self)

        if let c = createClient(kCFAllocatorDefault)?.takeRetainedValue() {
            setMatching(c, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
            self.client = c
        } else {
            self.client = nil
        }
    }

    deinit {
        if let handle { dlclose(handle) }
    }

    func readCPUTemperatureC() -> Double? {
        guard let client,
              let copyServices,
              let copyProperty,
              let copyEvent,
              let getFloat,
              let cfArray = copyServices(client)?.takeRetainedValue() else {
            return nil
        }

        let count = CFArrayGetCount(cfArray)
        var dieTemps: [Double] = []
        var fallbackTemps: [Double] = []

        for i in 0..<count {
            guard let rawPtr = CFArrayGetValueAtIndex(cfArray, i) else { continue }
            let service = Unmanaged<CFTypeRef>.fromOpaque(rawPtr).takeUnretainedValue()

            guard let event = copyEvent(service, 15, 0, 0)?.takeRetainedValue() else { continue }
            let temp = getFloat(event, 15 << 16)
            guard temp > 15.0 && temp < 120.0 else { continue }

            let name = (copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String) ?? ""
            if name.contains("tdie") || name.contains("pACC") || name.contains("eACC") || name.contains("CPU") {
                dieTemps.append(temp)
            } else {
                fallbackTemps.append(temp)
            }
        }

        let chosen = !dieTemps.isEmpty ? dieTemps : fallbackTemps
        guard !chosen.isEmpty else { return nil }
        return chosen.reduce(0, +) / Double(chosen.count)
    }
}

@MainActor
@Observable
final class SystemMonitor {
    var hardware: HardwareInfo = .current()
    var metrics: LiveSystemMetrics = LiveSystemMetrics()

    private var timer: Timer?
    private let tempReader = AppleSiliconTempReader()
    private var prevCPUInfo: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    private var prevNetBytes: (up: UInt64, down: UInt64, time: Date)?
    private var initialNetBytes: (up: UInt64, down: UInt64)?
    private var prevDiskBytes: (read: UInt64, write: UInt64, time: Date)?
    private var sampleTick: Int = 0
    private var cachedOfficialBattery: (maxCapacity: Int?, condition: String?)?

    func start() {
        guard timer == nil else { return }
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.sample()
            }
        }
    }

    private func sample() {
        let now = Date()
        var next = metrics

        if let cpu = readCPUTicks() {
            if let prev = prevCPUInfo {
                let dUser = cpu.user >= prev.user ? cpu.user - prev.user : 0
                let dSys = cpu.system >= prev.system ? cpu.system - prev.system : 0
                let dIdle = cpu.idle >= prev.idle ? cpu.idle - prev.idle : 0
                let dNice = cpu.nice >= prev.nice ? cpu.nice - prev.nice : 0
                let total = dUser + dSys + dIdle + dNice
                if total > 0 {
                    next.cpuPercent = min(100, max(0, Double(dUser + dSys + dNice) / Double(total) * 100.0))
                }
            }
            prevCPUInfo = cpu
        }

        let mem = readMemoryUsage()
        next.memoryPercent = mem.percent
        next.memoryUsedGB = mem.usedGB

        if let gpu = readGPUUtilization() {
            next.gpuPercent = gpu.device
            next.gpuRendererPercent = gpu.renderer
            next.gpuTilerPercent = gpu.tiler
        }

        next.cpuTemperatureC = tempReader.readCPUTemperatureC()
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:
            next.thermalLabel = L("Норма", "Normal")
            next.thermalIsElevated = false
        case .fair:
            next.thermalLabel = L("Тёплый", "Warm")
            next.thermalIsElevated = false
        case .serious:
            next.thermalLabel = L("Горячий", "Hot")
            next.thermalIsElevated = true
        case .critical:
            next.thermalLabel = L("Перегрев", "Overheating")
            next.thermalIsElevated = true
        @unknown default:
            next.thermalLabel = L("Норма", "Normal")
            next.thermalIsElevated = false
        }

        let net = readNetworkTotals()
        if initialNetBytes == nil {
            initialNetBytes = (net.up, net.down)
        }
        if let initNet = initialNetBytes {
            next.sessionNetUpBytes = net.up >= initNet.up ? net.up - initNet.up : 0
            next.sessionNetDownBytes = net.down >= initNet.down ? net.down - initNet.down : 0
        }
        if let prev = prevNetBytes {
            let dt = max(0.2, now.timeIntervalSince(prev.time))
            let dUp = net.up >= prev.up ? Double(net.up - prev.up) : 0
            let dDown = net.down >= prev.down ? Double(net.down - prev.down) : 0
            next.netUpBytesPerSec = dUp / dt
            next.netDownBytesPerSec = dDown / dt
        }
        prevNetBytes = (net.up, net.down, now)

        let disk = readDiskTotals()
        if let prev = prevDiskBytes {
            let dt = max(0.2, now.timeIntervalSince(prev.time))
            let dR = disk.read >= prev.read ? Double(disk.read - prev.read) : 0
            let dW = disk.write >= prev.write ? Double(disk.write - prev.write) : 0
            next.diskReadBytesPerSec = dR / dt
            next.diskWriteBytesPerSec = dW / dt
        }
        prevDiskBytes = (disk.read, disk.write, now)

        // Chart history: 40 points, about a minute
        next.cpuHistory.append(next.cpuPercent)
        if next.cpuHistory.count > 40 { next.cpuHistory.removeFirst() }
        next.gpuHistory.append(next.gpuPercent)
        if next.gpuHistory.count > 40 { next.gpuHistory.removeFirst() }
        next.netDownHistory.append(next.netDownBytesPerSec)
        if next.netDownHistory.count > 40 { next.netDownHistory.removeFirst() }

        // Slow metrics: every 3 ticks (6 s)
        if sampleTick % 3 == 0 {
            var batt = readBatteryTelemetry()
            if let official = cachedOfficialBattery {
                batt.officialMaxCapacityPercent = official.maxCapacity
                batt.officialCondition = official.condition
            } else {
                Task.detached(priority: .utility) {
                    let official = await Self.readOfficialBatteryHealth()
                    await MainActor.run { [weak self] in
                        self?.cachedOfficialBattery = official
                        self?.metrics.battery.officialMaxCapacityPercent = official.maxCapacity
                        self?.metrics.battery.officialCondition = official.condition
                    }
                }
            }
            next.battery = batt
            next.localIPv4 = readLocalIPv4() ?? "—"
            if sampleTick % 15 == 0 {
                next.smart = readNVMeSMART()
            }
            Task.detached(priority: .utility) {
                let procs = await Self.readTopProcesses()
                await MainActor.run { [weak self] in
                    self?.metrics.topCPUProcesses = procs.topCPU
                    self?.metrics.topMemProcesses = procs.topMem
                }
            }
        }
        sampleTick += 1

        metrics = next
    }

    // MARK: - Readers

    private func readCPUTicks() -> (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)? {
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        var info = host_cpu_load_info_data_t()
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return (
            user: UInt64(info.cpu_ticks.0),
            system: UInt64(info.cpu_ticks.1),
            idle: UInt64(info.cpu_ticks.2),
            nice: UInt64(info.cpu_ticks.3)
        )
    }

    private func readMemoryUsage() -> (percent: Double, usedGB: Double) {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return (0, 0) }
        // Kernel page size; the global vm_kernel_page_size is considered unsafe in Swift 6
        var kernelPageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &kernelPageSize) == KERN_SUCCESS else { return (0, 0) }
        let pageSize = UInt64(kernelPageSize)
        // Same formula as Activity Monitor's "Memory Used": app memory + wired + compressed
        let appPages = UInt64(stats.internal_page_count) - min(UInt64(stats.internal_page_count), UInt64(stats.purgeable_count))
        let app = appPages * pageSize
        let wired = UInt64(stats.wire_count) * pageSize
        let compressed = UInt64(stats.compressor_page_count) * pageSize
        let used = app + wired + compressed
        let total = ProcessInfo.processInfo.physicalMemory
        guard total > 0 else { return (0, 0) }
        return (
            percent: min(100, Double(used) / Double(total) * 100.0),
            usedGB: Double(used) / 1_073_741_824.0
        )
    }

    private func readGPUUtilization() -> (device: Double, renderer: Double, tiler: Double)? {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOAccelerator") else { return nil }
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            if let props = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any] {
                let dev = (props["Device Utilization %"] as? NSNumber)?.doubleValue
                let ren = (props["Renderer Utilization %"] as? NSNumber)?.doubleValue ?? dev ?? 0
                let til = (props["Tiler Utilization %"] as? NSNumber)?.doubleValue ?? dev ?? 0
                if let dev {
                    return (dev, ren, til)
                }
                if ren > 0 {
                    return (ren, ren, til)
                }
            }
        }
        return nil
    }

    private func readBatteryTelemetry() -> BatteryTelemetry {
        var info = BatteryTelemetry()
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return info }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
            return info
        }

        info.percent = (dict["CurrentCapacity"] as? Int) ?? 0
        info.isCharging = (dict["IsCharging"] as? Bool) ?? false
        info.externalConnected = (dict["ExternalConnected"] as? Bool) ?? false
        info.cycleCount = (dict["CycleCount"] as? Int) ?? 0
        if let mv = dict["Voltage"] as? Int { info.voltageV = Double(mv) / 1000.0 }
        info.amperageMA = (dict["Amperage"] as? Int) ?? 0
        if let rawTemp = dict["Temperature"] as? Int, rawTemp > 0 {
            info.temperatureC = Double(rawTemp) / 100.0
        }
        if let bdata = dict["BatteryData"] as? [String: Any] {
            info.fullChargeCapacity = (bdata["FullChargeCapacity"] as? Int) ?? 0
            info.designCapacity = (bdata["DesignCapacity"] as? Int) ?? 0
        }
        if let adapter = dict["AdapterDetails"] as? [String: Any] {
            info.adapterWatts = (adapter["Watts"] as? Int) ?? 0
            if let av = adapter["AdapterVoltage"] as? Int { info.adapterVoltageV = av / 1000 }
        }
        if let ptd = dict["PowerTelemetryData"] as? [String: Any],
           let mw = ptd["SystemPowerIn"] as? Int {
            info.systemPowerW = Double(mw) / 1000.0
        }
        return info
    }

    private func readLocalIPv4() -> String? {
        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0, let first = ifaddrPtr else { return nil }
        defer { freeifaddrs(first) }

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            if let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: current.pointee.ifa_name)
                if name.hasPrefix("en") {
                    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                        return cString(host)
                    }
                }
            }
            cursor = current.pointee.ifa_next
        }
        return nil
    }

    nonisolated private static func readTopProcesses() async -> (topCPU: [ProcessStat], topMem: [ProcessStat]) {
        let out = await ShellRunner.run("/bin/ps", args: ["-axo", "pid,pcpu,rss,comm"], timeoutSeconds: 4)
        var byGroup: [String: (name: String, appPath: String?, count: Int, cpu: Double, memBytes: Int64)] = [:]
        var systemFootprints: [Int32: Int64]?

        for line in out.stdout.split(separator: "\n").dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
            guard parts.count == 4,
                  let pid = Int32(parts[0]),
                  let cpu = Double(parts[1].replacingOccurrences(of: ",", with: ".")),
                  let rss = Int64(parts[2]) else { continue }
            let rawPath = String(parts[3])
            let resolved = resolveProcessIdentity(rawPath: rawPath)
            guard !resolved.name.isEmpty else { continue }

            var cur = byGroup[resolved.key] ?? (resolved.name, resolved.appPath, 0, 0, 0)
            cur.count += 1
            cur.cpu += cpu
            if let footprint = physFootprint(pid: pid) {
                cur.memBytes += footprint
            } else {
                // Another user's process (WindowServer, root daemons): RSS undercounts it,
                // so take the figure from top when we have it
                if systemFootprints == nil { systemFootprints = await SystemFootprintCache.shared.footprints() }
                cur.memBytes += systemFootprints?[pid] ?? rss * 1024
            }
            byGroup[resolved.key] = cur
        }

        let all = byGroup.map { key, val in
            ProcessStat(
                id: key,
                name: val.name,
                appBundlePath: val.appPath,
                processCount: val.count,
                cpuPercent: val.cpu,
                memoryBytes: val.memBytes
            )
        }
        let topCPU = Array(all.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(6))
        let topMem = Array(all.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(6))
        return (topCPU, topMem)
    }

    /// The "Memory" figure Activity Monitor shows: includes compressed and swapped pages,
    /// unlike RSS. Not readable for other users' processes (root daemons), so nil there.
    nonisolated private static func physFootprint(pid: pid_t) -> Int64? {
        var info = rusage_info_v4()
        let r = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return r == 0 ? Int64(info.ri_phys_footprint) : nil
    }

    /// Name and .app for a process; helpers are grouped with their parent app.
    nonisolated private static func resolveProcessIdentity(rawPath: String) -> (key: String, name: String, appPath: String?) {
        let base = URL(fileURLWithPath: rawPath).lastPathComponent
        // Known system processes first: some live in their own .app (ControlCenter, Dock)
        // and would otherwise show up under their raw bundle name
        if let known = knownProcessIdentity(base: base) {
            return known
        }

        // Take the outermost .app; nested helpers belong to it
        if let range = rawPath.range(of: ".app/") {
            let appPath = String(rawPath[..<range.upperBound].dropLast())
            let appName = URL(fileURLWithPath: appPath).deletingPathExtension().lastPathComponent
            return (appPath, appName, appPath)
        }

        return (base, base, nil)
    }

    nonisolated private static func knownProcessIdentity(base: String) -> (key: String, name: String, appPath: String?)? {
        // WebContent, WebContent.EnhancedSecurity, GPU, Networking and other WebKit services
        if base.hasPrefix("com.apple.WebKit.") {
            return ("webkit", L("Веб-контент (Safari / WebKit)", "Web content (Safari / WebKit)"), "/Applications/Safari.app")
        }
        switch base {
        case "WindowServer":
            return ("WindowServer", L("Экран и окна (WindowServer)", "Display and windows (WindowServer)"), nil)
        case "mds", "mds_stores", "mdworker_shared":
            return ("spotlight", L("Поиск Spotlight", "Spotlight search"), nil)
        case "agy":
            return ("agy", "Antigravity", nil)
        case "claude":
            return ("claude", "Claude Code", "/Applications/Claude.app")
        case "SWBBuildService", "lldb-rpc-server", "SourceKitService":
            return ("/Applications/Xcode.app", "Xcode", "/Applications/Xcode.app")
        case "ControlCenter":
            return ("ControlCenter", L("Пункт управления macOS", "macOS Control Center"), "/System/Library/CoreServices/ControlCenter.app")
        case "Dock":
            return ("Dock", L("Dock и рабочие столы", "Dock and desktops"), "/System/Library/CoreServices/Dock.app")
        default:
            return nil
        }
    }

    /// The same values System Settings shows.
    nonisolated private static func readOfficialBatteryHealth() async -> (maxCapacity: Int?, condition: String?) {
        let out = await ShellRunner.run("/usr/sbin/system_profiler", args: ["SPPowerDataType"], timeoutSeconds: 8)
        var maxCap: Int?
        var cond: String?

        for rawLine in out.stdout.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("Maximum Capacity:") {
                let digits = line.filter(\.isNumber)
                if let val = Int(digits) {
                    maxCap = val
                }
            } else if line.hasPrefix("Condition:") {
                let rawCond = line.replacingOccurrences(of: "Condition:", with: "").trimmingCharacters(in: .whitespaces)
                switch rawCond.lowercased() {
                case "normal": cond = L("Нормальное", "Normal")
                case "service recommended": cond = L("Рекомендуется обслуживание", "Service recommended")
                default: cond = rawCond
                }
            }
        }
        return (maxCap, cond)
    }

    private func readNetworkTotals() -> (up: UInt64, down: UInt64) {
        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0, let first = ifaddrPtr else { return (0, 0) }
        defer { freeifaddrs(first) }

        var totalUp: UInt64 = 0
        var totalDown: UInt64 = 0

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            if isUp && !isLoopback, let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK) {
                let name = String(cString: current.pointee.ifa_name)
                if name.hasPrefix("en"), let data = current.pointee.ifa_data {
                    let netData = data.assumingMemoryBound(to: if_data.self).pointee
                    totalUp += UInt64(netData.ifi_obytes)
                    totalDown += UInt64(netData.ifi_ibytes)
                }
            }
            cursor = current.pointee.ifa_next
        }
        return (totalUp, totalDown)
    }

    private func readDiskTotals() -> (read: UInt64, write: UInt64) {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOBlockStorageDriver") else { return (0, 0) }
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return (0, 0)
        }
        defer { IOObjectRelease(iterator) }

        var totalRead: UInt64 = 0
        var totalWrite: UInt64 = 0

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            if let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any] {
                if let r = stats["Bytes (Read)"] as? NSNumber { totalRead += r.uint64Value }
                if let w = stats["Bytes (Write)"] as? NSNumber { totalWrite += w.uint64Value }
            }
        }
        return (totalRead, totalWrite)
    }

    /// 512-byte NVMe SMART log through an IOKit plug-in; no root needed.
    private func readNVMeSMART() -> NVMeSMARTTelemetry {
        var result = NVMeSMARTTelemetry()

        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IONVMeController"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return result
        }
        defer { IOObjectRelease(iterator) }

        let clientUUID = CFUUIDCreateFromString(kCFAllocatorDefault, "AA0FA6F9-C2D6-457F-B10B-59A13253292F" as CFString)
        let pluginUUID = CFUUIDCreateFromString(kCFAllocatorDefault, "C244E858-109C-11D4-91D4-0050E4C6426F" as CFString)
        let smartUUID = CFUUIDCreateFromString(kCFAllocatorDefault, "CC5ABAA2-69F6-40D4-9F71-61402F2C222B" as CFString)
        guard let clientUUID, let pluginUUID, let smartUUID else { return result }

        typealias QueryInterfaceFn = @convention(c) (UnsafeMutableRawPointer?, CFUUIDBytes, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> Int32
        typealias ReleaseFn = @convention(c) (UnsafeMutableRawPointer?) -> UInt32
        typealias ReadSMARTFn = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<UInt8>?) -> Int32

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var pluginPtr: UnsafeMutablePointer<UnsafeMutablePointer<IOCFPlugInInterface>?>?
            var score: Int32 = 0
            let kr = IOCreatePlugInInterfaceForService(service, clientUUID, pluginUUID, &pluginPtr, &score)
            guard kr == kIOReturnSuccess, let plugin = pluginPtr, let vtable = plugin.pointee else { continue }
            defer { IODestroyPlugInInterface(plugin) }

            var rawInterface: UnsafeMutableRawPointer?
            let qRes = vtable.pointee.QueryInterface(plugin, CFUUIDGetUUIDBytes(smartUUID), &rawInterface)
            guard qRes == 0, let ifacePtr = rawInterface else { continue }

            // NVMeSMARTInterface vtable: [0]=reserved, [1]=Query, [2]=AddRef, [3]=Release, [4]=version/rev, [5]=SMARTReadData
            let vtableBase = ifacePtr.assumingMemoryBound(to: UnsafePointer<UnsafeMutableRawPointer?>.self).pointee
            let releaseFn = unsafeBitCast(vtableBase[3], to: ReleaseFn.self)
            defer { _ = releaseFn(ifacePtr) }

            let readFn = unsafeBitCast(vtableBase[5], to: ReadSMARTFn.self)
            var buf = [UInt8](repeating: 0, count: 512)
            let readRes = buf.withUnsafeMutableBufferPointer { ptr in
                readFn(ifacePtr, ptr.baseAddress)
            }
            guard readRes == 0 else { continue }

            func u64LE(_ offset: Int) -> UInt64 {
                var val: UInt64 = 0
                for i in 0..<8 {
                    val |= UInt64(buf[offset + i]) << (i * 8)
                }
                return val
            }

            result.available = true
            result.hasCriticalWarning = buf[0] != 0
            let kelvin = Int(buf[1]) | (Int(buf[2]) << 8)
            if kelvin > 250 && kelvin < 400 {
                result.temperatureC = kelvin - 273
            }
            let usedPct = Int(buf[5])
            result.healthPercent = max(0, 100 - usedPct)
            result.totalReadTB = Double(u64LE(32)) * 512_000.0 / 1_000_000_000_000.0
            result.totalWrittenTB = Double(u64LE(48)) * 512_000.0 / 1_000_000_000_000.0
            result.powerCycles = u64LE(112)
            result.powerOnHours = u64LE(128)
            result.mediaErrors = u64LE(160)
            return result
        }

        return result
    }
}

enum RateFormatter {
    static func string(_ bytesPerSec: Double) -> String {
        if bytesPerSec < 1024 {
            return "\(Int(bytesPerSec)) B/s"
        } else if bytesPerSec < 1_048_576 {
            return String(format: "%.0f KB/s", bytesPerSec / 1024.0)
        } else {
            return String(format: "%.1f MB/s", bytesPerSec / 1_048_576.0)
        }
    }
}

/// A string from a C buffer up to the first zero byte.
private func cString(_ buffer: [CChar]) -> String {
    String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
}

/// Memory of processes we can't read with proc_pid_rusage, as reported by top
/// (setuid root). top costs about a quarter of a second, so its answer is kept for a while.
actor SystemFootprintCache {
    static let shared = SystemFootprintCache()

    private var cached: [Int32: Int64] = [:]
    private var fetchedAt: Date = .distantPast
    private let maxAge: TimeInterval = 10

    func footprints() async -> [Int32: Int64] {
        if Date().timeIntervalSince(fetchedAt) < maxAge { return cached }
        fetchedAt = Date()
        let out = await ShellRunner.run("/usr/bin/top", args: ["-l", "1", "-stats", "pid,mem"], timeoutSeconds: 4)
        let result = Self.parseTopOutput(out.stdout)
        if !result.isEmpty { cached = result }
        return cached
    }

    /// Rows of `top -l 1 -stats pid,mem`; the summary lines above them are skipped
    static func parseTopOutput(_ text: String) -> [Int32: Int64] {
        var result: [Int32: Int64] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            guard parts.count == 2, let pid = Int32(parts[0]),
                  let bytes = parseTopSize(String(parts[1])) else { continue }
            result[pid] = bytes
        }
        return result
    }

    /// "849M", "40K", "1467M+", "2G" → bytes
    static func parseTopSize(_ raw: String) -> Int64? {
        let text = raw.trimmingCharacters(in: CharacterSet(charactersIn: "+-"))
        guard let unit = text.last else { return nil }
        let multiplier: Double
        switch unit {
        case "B": multiplier = 1
        case "K": multiplier = 1024
        case "M": multiplier = 1024 * 1024
        case "G": multiplier = 1024 * 1024 * 1024
        case "T": multiplier = 1024 * 1024 * 1024 * 1024
        default: return Int64(text)
        }
        guard let value = Double(text.dropLast()) else { return nil }
        return Int64(value * multiplier)
    }
}
