import CryptoKit
import Foundation

enum DuplicateScanner {
    /// Filter by size, then by a hash of the first 8 KB, then by full SHA-256.
    static func scan(roots: [String], minSizeBytes: Int64 = 1_048_576) async -> [DuplicateGroup] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]

        var bySize: [Int64: [(URL, Date)]] = [:]

        for root in roots {
            let rootURL = URL(fileURLWithPath: (root as NSString).expandingTildeInPath)
            guard fm.fileExists(atPath: rootURL.path) else { continue }
            guard let enumerator = fm.enumerator(
                at: rootURL,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }

            while let url = enumerator.nextObject() as? URL {
                guard let rv = try? url.resourceValues(forKeys: Set(keys)) else { continue }
                if rv.isSymbolicLink == true {
                    continue
                }
                guard rv.isRegularFile == true else { continue }
                let size = Int64(rv.fileSize ?? 0)
                guard size >= minSizeBytes else { continue }
                let mdate = rv.contentModificationDate ?? Date.distantPast
                bySize[size, default: []].append((url, mdate))
            }
        }

        let sizeCandidates = bySize.filter { $0.value.count > 1 }

        var byPartial: [String: (Int64, [(URL, Date)])] = [:]
        for (size, files) in sizeCandidates {
            for (url, date) in files {
                guard let partial = partialSHA256(url: url, byteCount: 8192) else { continue }
                let key = "\(size)_\(partial)"
                if byPartial[key] == nil {
                    byPartial[key] = (size, [(url, date)])
                } else {
                    byPartial[key]?.1.append((url, date))
                }
            }
        }

        let partialCandidates = byPartial.values.filter { $0.1.count > 1 }

        var byFullHash: [String: (Int64, [(URL, Date)])] = [:]
        for (size, files) in partialCandidates {
            for (url, date) in files {
                guard let full = fullSHA256(url: url) else { continue }
                if byFullHash[full] == nil {
                    byFullHash[full] = (size, [(url, date)])
                } else {
                    byFullHash[full]?.1.append((url, date))
                }
            }
        }

        var groups: [DuplicateGroup] = []
        for (hash, (size, files)) in byFullHash where files.count > 1 {
            // The newest copy is treated as the original
            let sorted = files.sorted { $0.1 > $1.1 }
            let dupFiles = sorted.enumerated().map { idx, item in
                DuplicateFile(
                    name: item.0.lastPathComponent,
                    path: item.0.path,
                    modifiedDate: item.1,
                    isOriginal: idx == 0,
                    isSelectedForTrash: idx > 0
                )
            }
            groups.append(DuplicateGroup(
                id: hash,
                fileSize: size,
                files: dupFiles
            ))
        }

        return groups.sorted { $0.reclaimableSize > $1.reclaimableSize }
    }

    static func partialSHA256(url: URL, byteCount: Int) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: byteCount) else { return nil }
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func fullSHA256(url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            guard let chunk = try? handle.read(upToCount: 1_048_576), !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
