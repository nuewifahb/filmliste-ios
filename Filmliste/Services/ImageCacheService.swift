import CryptoKit
import Foundation
import UIKit

private final class SendableMemoryImageCache: @unchecked Sendable {
    let storage: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 250
        cache.totalCostLimit = 90 * 1024 * 1024 // 90 MB RAM cap
        return cache
    }()
}

/// High-throughput memory + disk poster cache for 120fps scrolling without hitching
actor ImageCacheService {
    static let shared = ImageCacheService()

    private let memoryCache = SendableMemoryImageCache()

    private var inFlightTasks: [String: Task<UIImage?, Never>] = [:]
    private let diskDirectory: URL
    private let session: URLSession

    private init() {
        let fm = FileManager.default
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let legacyDir = caches.appendingPathComponent("FilmlistePosterCache", isDirectory: true)
        let dir = caches.appendingPathComponent("FTWPosterCache", isDirectory: true)
        if fm.fileExists(atPath: legacyDir.path) && !fm.fileExists(atPath: dir.path) {
            try? fm.moveItem(at: legacyDir, to: dir)
        }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.diskDirectory = dir

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        config.urlCache = nil // Managed explicitly by disk + NSCache
        self.session = URLSession(configuration: config)
    }

    nonisolated func cachedMemoryImage(for urlString: String) -> UIImage? {
        guard !urlString.isEmpty else { return nil }
        return memoryCache.storage.object(forKey: urlString as NSString)
    }

    func image(for urlString: String) async -> UIImage? {
        guard !urlString.isEmpty, let url = URL(string: urlString) else { return nil }

        if let mem = memoryCache.storage.object(forKey: urlString as NSString) {
            return mem
        }

        let fileURL = diskFileURL(for: urlString)
        if FileManager.default.fileExists(atPath: fileURL.path),
           let data = try? Data(contentsOf: fileURL),
           let diskImage = UIImage(data: data) {
            let cost = Int(diskImage.size.width * diskImage.size.height * 4)
            memoryCache.storage.setObject(diskImage, forKey: urlString as NSString, cost: cost)
            return diskImage
        }

        if let existing = inFlightTasks[urlString] {
            return await existing.value
        }

        let task = Task<UIImage?, Never> { [session, fileURL] in
            do {
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse,
                      (200...299).contains(http.statusCode),
                      let downloaded = UIImage(data: data) else {
                    return nil
                }
                try? data.write(to: fileURL, options: .atomic)
                return downloaded
            } catch {
                return nil
            }
        }

        inFlightTasks[urlString] = task
        let result = await task.value
        inFlightTasks[urlString] = nil

        if let result {
            let cost = Int(result.size.width * result.size.height * 4)
            memoryCache.storage.setObject(result, forKey: urlString as NSString, cost: cost)
        }
        return result
    }

    func clearDiskCache() {
        memoryCache.storage.removeAllObjects()
        try? FileManager.default.removeItem(at: diskDirectory)
        try? FileManager.default.createDirectory(at: diskDirectory, withIntermediateDirectories: true)
    }

    func diskCacheSizeBytes() -> Int64 {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: diskDirectory,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }

        var total: Int64 = 0
        for fileURL in urls {
            if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
               values.isRegularFile == true,
               let size = values.fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    nonisolated static func formattedByteCount(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "0 MB" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    private func diskFileURL(for key: String) -> URL {
        let digest = SHA256.hash(data: Data(key.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return diskDirectory.appendingPathComponent("\(hex).img")
    }
}
