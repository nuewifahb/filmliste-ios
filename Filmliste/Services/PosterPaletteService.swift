import SwiftUI
import UIKit

/// Extracts a muted, cinematic dominant color from poster artwork for the Detail View's adaptive ambient hero wash.
@MainActor
final class PosterPaletteService {
    static let shared = PosterPaletteService()

    private var colorCache: [String: Color] = [:]

    private init() {}

    func cachedColor(for urlString: String) -> Color? {
        let key = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        return colorCache[key]
    }

    func ambientColor(for urlString: String) async -> Color? {
        let key = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        if let cached = colorCache[key] {
            return cached
        }

        let image: UIImage?
        if let mem = ImageCacheService.shared.cachedMemoryImage(for: key) {
            image = mem
        } else {
            image = await ImageCacheService.shared.image(for: key)
        }

        guard let cgImage = image?.cgImage else { return nil }

        let extracted = await Task.detached(priority: .utility) {
            Self.extractDominantColor(from: cgImage)
        }.value

        if let extracted {
            colorCache[key] = extracted
        }
        return extracted
    }

    nonisolated private static func extractDominantColor(from cgImage: CGImage) -> Color? {
        let width = 12
        let height = 18
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var rawData = [UInt8](repeating: 0, count: height * bytesPerRow)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: &rawData,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: bytesPerRow,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
              ) else {
            return nil
        }

        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var sumSinHue: Double = 0
        var sumCosHue: Double = 0
        var sumSat: Double = 0
        var sumBright: Double = 0
        var totalWeight: Double = 0

        for y in 0..<height {
            for x in 0..<width {
                let offset = (y * bytesPerRow) + (x * bytesPerPixel)
                let a = Double(rawData[offset + 3]) / 255.0
                guard a > 0.5 else { continue }

                let r = Double(rawData[offset]) / 255.0 / a
                let g = Double(rawData[offset + 1]) / 255.0 / a
                let b = Double(rawData[offset + 2]) / 255.0 / a

                let maxC = max(r, max(g, b))
                let minC = min(r, min(g, b))
                let delta = maxC - minC

                let brightness = maxC
                let saturation = maxC > 0.0001 ? delta / maxC : 0.0

                // Skip near-black, near-white, and achromatic gray pixels
                if brightness < 0.14 { continue }
                if brightness > 0.92 && saturation < 0.14 { continue }
                if saturation < 0.12 { continue }

                var hue: Double = 0
                if delta > 0.0001 {
                    if maxC == r {
                        hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0)
                    } else if maxC == g {
                        hue = ((b - r) / delta) + 2.0
                    } else {
                        hue = ((r - g) / delta) + 4.0
                    }
                    hue /= 6.0
                    if hue < 0 { hue += 1.0 }
                }

                // Prefer rich mid-tone colors typical of cinema poster atmosphere
                let weight = saturation * (0.4 + 0.6 * (1.0 - abs(brightness - 0.55)))
                let angle = hue * 2.0 * .pi
                sumSinHue += sin(angle) * weight
                sumCosHue += cos(angle) * weight
                sumSat += saturation * weight
                sumBright += brightness * weight
                totalWeight += weight
            }
        }

        guard totalWeight > 0.01 else {
            return nil
        }

        var meanAngle = atan2(sumSinHue, sumCosHue)
        if meanAngle < 0 { meanAngle += 2.0 * .pi }
        let meanHue = meanAngle / (2.0 * .pi)
        let meanSat = sumSat / totalWeight
        let meanBright = sumBright / totalWeight

        // Clamp strictly to muted, cinematic dark ambient tones (never neon or muddy brown)
        let clampedSat = min(0.58, max(0.30, meanSat))
        let clampedBright = min(0.45, max(0.28, meanBright * 0.72))

        return Color(hue: meanHue, saturation: clampedSat, brightness: clampedBright)
    }
}
