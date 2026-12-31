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

/// High-throughput memory + disk poster cache with off-main-thread bitmap decoding for 120fps scrolling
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
        config.timeoutIntervalForResource = 20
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

        if let existing = inFlightTasks[urlString] {
            return await existing.value
        }

        let fileURL = diskFileURL(for: urlString)
        let session = self.session

        let task = Task.detached(priority: .userInitiated) { () -> UIImage? in
            if Task.isCancelled { return nil }

            // 1. Off-actor disk read + background bitmap decompression
            if FileManager.default.fileExists(atPath: fileURL.path),
               let diskData = try? Data(contentsOf: fileURL),
               !Task.isCancelled,
               let rawDiskImage = UIImage(data: diskData) {
                return await rawDiskImage.byPreparingForDisplay() ?? rawDiskImage
            }

            if Task.isCancelled { return nil }

            // 2. Network download + atomic disk write + background bitmap decompression
            do {
                let (data, response) = try await session.data(from: url)
                guard !Task.isCancelled,
                      let http = response as? HTTPURLResponse,
                      (200...299).contains(http.statusCode),
                      let downloaded = UIImage(data: data) else {
                    return nil
                }
                try? data.write(to: fileURL, options: .atomic)
                return await downloaded.byPreparingForDisplay() ?? downloaded
            } catch {
                return nil
            }
        }

        inFlightTasks[urlString] = task
        let result = await task.value

        // Only populate memory cache if task was not cancelled by clearDiskCache()
        let wasTracked = inFlightTasks.removeValue(forKey: urlString) != nil
        if wasTracked, !task.isCancelled, let result {
            let cost = Self.pixelByteCost(for: result)
            memoryCache.storage.setObject(result, forKey: urlString as NSString, cost: cost)
        }
        return task.isCancelled ? nil : result
    }

    func clearDiskCache() {
        for task in inFlightTasks.values {
            task.cancel()
        }
        inFlightTasks.removeAll()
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

    nonisolated private static func pixelByteCost(for image: UIImage) -> Int {
        if let cgImage = image.cgImage {
            let bytes = cgImage.bytesPerRow * cgImage.height
            if bytes > 0 { return bytes }
        }
        let pxWidth = image.size.width * image.scale
        let pxHeight = image.size.height * image.scale
        return max(1, Int(pxWidth * pxHeight * 4.0))
    }

    private func diskFileURL(for key: String) -> URL {
        let digest = SHA256.hash(data: Data(key.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return diskDirectory.appendingPathComponent("\(hex).img")
    }
}
