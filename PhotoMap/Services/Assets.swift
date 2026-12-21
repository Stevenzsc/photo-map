import Foundation
import Photos
import UIKit
import ImageIO
import CoreLocation

/// Thread-safe id -> PHAsset lookup shared by views and the map.
final class AssetRegistry: @unchecked Sendable {
    static let shared = AssetRegistry()
    private let lock = NSLock()
    private var map: [String: PHAsset] = [:]

    func replace(_ m: [String: PHAsset]) {
        lock.lock(); map = m; lock.unlock()
    }

    func remove(_ id: String) {
        lock.lock(); map[id] = nil; lock.unlock()
    }

    func asset(_ id: String) -> PHAsset? {
        lock.lock(); defer { lock.unlock() }
        return map[id]
    }
}

struct AssetRef: @unchecked Sendable {
    let asset: PHAsset
}

enum MetadataReader {
    /// Returns nil when the original is not available on the device.
    static func read(_ asset: PHAsset, allowNetwork: Bool) async -> PhotoMeta? {
        await withCheckedContinuation { (cont: CheckedContinuation<PhotoMeta?, Never>) in
            let opts = PHImageRequestOptions()
            opts.isNetworkAccessAllowed = allowNetwork
            opts.version = .original
            opts.deliveryMode = .highQualityFormat
            opts.isSynchronous = false
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: opts) { data, _, _, _ in
                guard let data else {
                    cont.resume(returning: nil)
                    return
                }
                DispatchQueue.global(qos: .utility).async {
                    cont.resume(returning: parse(data))
                }
            }
        }
    }

    static func parse(_ data: Data) -> PhotoMeta {
        var m = PhotoMeta()
        let opts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, opts),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, opts) as? [CFString: Any] else { return m }
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let aux = props[kCGImagePropertyExifAuxDictionary] as? [CFString: Any]
        m.make = tiff?[kCGImagePropertyTIFFMake] as? String
        m.model = tiff?[kCGImagePropertyTIFFModel] as? String
        m.lensMake = exif?[kCGImagePropertyExifLensMake] as? String
        m.lensModel = (exif?[kCGImagePropertyExifLensModel] as? String) ?? (aux?[kCGImagePropertyExifAuxLensModel] as? String)
        m.focalLength = number(exif?[kCGImagePropertyExifFocalLength])
        m.focal35 = number(exif?[kCGImagePropertyExifFocalLenIn35mmFilm])
        m.fNumber = number(exif?[kCGImagePropertyExifFNumber])
        m.exposureTime = number(exif?[kCGImagePropertyExifExposureTime])
        if let isos = exif?[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber], let first = isos.first {
            m.iso = first.intValue
        }
        if m.focal35 == 0 { m.focal35 = nil }
        if m.focalLength == 0 { m.focalLength = nil }
        if m.fNumber == 0 { m.fNumber = nil }
        return m
    }

    private static func number(_ v: Any?) -> Double? {
        (v as? NSNumber)?.doubleValue
    }
}

final class ThumbnailLoader {
    static let shared = ThumbnailLoader()
    let manager = PHCachingImageManager()

    /// May call completion more than once (fast preview, then sharper image). Always on main.
    @discardableResult
    func request(id: String, pointSize: CGSize, completion: @escaping (UIImage?) -> Void) -> PHImageRequestID? {
        guard let asset = AssetRegistry.shared.asset(id) else {
            completion(nil)
            return nil
        }
        let opts = PHImageRequestOptions()
        opts.deliveryMode = .opportunistic
        opts.resizeMode = .fast
        opts.isNetworkAccessAllowed = true
        let scale: CGFloat = 3
        let size = CGSize(width: pointSize.width * scale, height: pointSize.height * scale)
        return manager.requestImage(for: asset, targetSize: size, contentMode: .aspectFill, options: opts) { image, _ in
            if Thread.isMainThread {
                completion(image)
            } else {
                DispatchQueue.main.async { completion(image) }
            }
        }
    }

    func cancel(_ id: PHImageRequestID?) {
        if let id { manager.cancelImageRequest(id) }
    }
}

enum ImageLoader {
    static func load(id: String, maxPixel: CGFloat) async -> UIImage? {
        guard let asset = AssetRegistry.shared.asset(id) else { return nil }
        return await withCheckedContinuation { (cont: CheckedContinuation<UIImage?, Never>) in
            let opts = PHImageRequestOptions()
            opts.deliveryMode = .highQualityFormat
            opts.resizeMode = .fast
            opts.isNetworkAccessAllowed = true
            let size = CGSize(width: maxPixel, height: maxPixel)
            PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: opts) { image, _ in
                cont.resume(returning: image)
            }
        }
    }
}

@MainActor
enum Geo {
    private static var cache: [String: String] = [:]

    static func place(for coordinate: CLLocationCoordinate2D?) async -> String? {
        guard let c = coordinate else { return nil }
        let key = String(format: "%.3f,%.3f", c.latitude, c.longitude)
        if let hit = cache[key] { return hit }
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: c.latitude, longitude: c.longitude)
        guard let placemarks = try? await geocoder.reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "zh_CN")),
              let pm = placemarks.first else { return nil }
        var parts: [String] = []
        for p in [pm.country, pm.administrativeArea, pm.locality, pm.subLocality, pm.name] {
            if let p, !p.isEmpty, !parts.contains(p) { parts.append(p) }
        }
        let text = parts.joined(separator: " · ")
        cache[key] = text
        return text
    }
}
