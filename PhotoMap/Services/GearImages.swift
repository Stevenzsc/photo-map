import Foundation
import UIKit
import Vision
import CoreImage

/// One checked, background-free gear photo bundled with the app.
struct GearLibraryEntry: Codable, Hashable {
    let id: String
    let kind: String        // camera, lens, phonelens
    let brand: String
    let display: String
    let keys: [String]
    let file: String
    let title: String
    let author: String?
    let license: String
    let page: String?
}

/// Bundled gear photos, matched to EXIF model names.
enum GearLibrary {
    static let entries: [GearLibraryEntry] = {
        guard let url = Bundle.main.url(forResource: "library", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([GearLibraryEntry].self, from: data) else { return [] }
        return list
    }()

    private static let brandAliases: [String: Set<String>] = [
        "panasonic": ["panasonic", "leica"],
        "pentax": ["pentax", "ricoh"],
        "ricoh": ["ricoh", "pentax"],
        "olympus": ["olympus", "omsystem"],
        "omsystem": ["omsystem", "olympus"],
    ]

    private static var cache: [String: GearLibraryEntry?] = [:]
    private static let lock = NSLock()

    static func squash(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "α", with: "alpha").filter { $0.isLetter || $0.isNumber }
    }

    static func entry(for stat: GearStat) -> GearLibraryEntry? {
        lock.lock()
        if let hit = cache[stat.id] { lock.unlock(); return hit }
        lock.unlock()
        let found = findEntry(for: stat)
        lock.lock()
        cache[stat.id] = found
        lock.unlock()
        return found
    }

    private static func findEntry(for stat: GearStat) -> GearLibraryEntry? {
        let kind: String
        switch stat.kind {
        case .camera: kind = "camera"
        case .lens: kind = stat.lensKind == .phone ? "phonelens" : "lens"
        }
        let name = Array(squash(stat.name))
        let statBrand = stat.brand.map(squash)
        var best: (GearLibraryEntry, Int)?
        for e in entries where e.kind == kind {
            let eb = squash(e.brand)
            if let sb = statBrand, eb != "apple" {
                let allowed = brandAliases[eb] ?? [eb]
                if !allowed.contains(sb) { continue }
            }
            for key in e.keys where !key.isEmpty {
                let hit: Bool
                if eb == "apple" {
                    // iPhone names must match exactly ("iphone15" must not match "iphone15pro");
                    // lens names continue with "back"/"front" after the model.
                    let n = String(name)
                    if kind == "camera" {
                        hit = n == key
                    } else {
                        hit = n == key || (n.hasPrefix(key) && ["back", "front", "camera", "wide", "tele"].contains { n.dropFirst(key.count).hasPrefix($0) })
                    }
                } else {
                    hit = contains(name, Array(key))
                }
                if hit, key.count > (best?.1 ?? 0) {
                    best = (e, key.count)
                }
            }
        }
        return best?.0
    }

    /// True when key appears in name and is not directly followed by another digit
    /// (so "dcg9" doesn't match "dcg90").
    private static func contains(_ name: [Character], _ key: [Character]) -> Bool {
        guard key.count <= name.count else { return false }
        var i = 0
        while i + key.count <= name.count {
            if name[i] == key[0] && Array(name[i..<(i + key.count)]) == key {
                let next = i + key.count
                let prevOK = i == 0 || !(name[i - 1].isNumber && key[0].isNumber)
                let rest = String(name[next...])
                // A following "II", "Mark", "M2"... means a later model, not this one.
                let laterModel = ["ii", "iv", "mark", "mk", "m2", "m3", "m4", "m5"].contains { rest.hasPrefix($0) }
                    || (["i", "v"].contains { rest.hasPrefix($0) } && (key.last == "i" || key.last == "v"))
                if prevOK && !laterModel && (next == name.count || !name[next].isNumber) { return true }
            }
            i += 1
        }
        return false
    }

    static func image(for entry: GearLibraryEntry) -> UIImage? {
        guard let url = Bundle.main.url(forResource: entry.file, withExtension: "webp"),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }
}

/// The user's own choice for a gear picture: their photo, or the drawing.
struct GearImageRecord: Codable, Hashable {
    enum Source: String, Codable { case custom, icon }
    var source: Source
    var file: String?
}

@MainActor
final class GearImageStore: ObservableObject {
    static let shared = GearImageStore()

    @Published private(set) var records: [String: GearImageRecord] = [:]
    private var memory: [String: UIImage] = [:]

    private let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("gear-images-v2", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private var indexURL: URL { dir.appendingPathComponent("index.json") }

    init() {
        if let data = try? Data(contentsOf: indexURL),
           let decoded = try? JSONDecoder().decode([String: GearImageRecord].self, from: data) {
            records = decoded
        }
    }

    enum Picture {
        case photo(UIImage, GearLibraryEntry?)
        case drawing
    }

    func picture(for stat: GearStat) -> Picture {
        let key = stat.id
        if let rec = records[key] {
            if rec.source == .icon { return .drawing }
            if let img = memory[key] { return .photo(img, nil) }
            if let file = rec.file, let img = UIImage(contentsOfFile: dir.appendingPathComponent(file).path) {
                memory[key] = img
                return .photo(img, nil)
            }
        }
        if let entry = GearLibrary.entry(for: stat) {
            let cacheKey = "lib:" + entry.id
            if let img = memory[cacheKey] { return .photo(img, entry) }
            if let img = GearLibrary.image(for: entry) {
                memory[cacheKey] = img
                return .photo(img, entry)
            }
        }
        return .drawing
    }

    func hasLibraryPhoto(_ stat: GearStat) -> Bool { GearLibrary.entry(for: stat) != nil }

    /// Back to the bundled photo (or the drawing when there is none).
    func reset(_ stat: GearStat) {
        remove(key: stat.id)
        records[stat.id] = nil
        save()
    }

    func useIcon(_ stat: GearStat) {
        remove(key: stat.id)
        records[stat.id] = GearImageRecord(source: .icon)
        save()
    }

    func setCustom(_ stat: GearStat, data: Data) async -> Bool {
        guard let raw = UIImage(data: data) else { return false }
        let cut = await Task.detached(priority: .userInitiated) { () -> Data? in
            let small = BackgroundRemover.downscale(raw, maxSide: 1400)
            let result = BackgroundRemover.cutout(small) ?? small
            return result.pngData()
        }.value
        guard let png = cut else { return false }
        remove(key: stat.id)
        let file = "\(UUID().uuidString).png"
        do {
            try png.write(to: dir.appendingPathComponent(file), options: .atomic)
        } catch {
            return false
        }
        records[stat.id] = GearImageRecord(source: .custom, file: file)
        save()
        return true
    }

    private func remove(key: String) {
        if let file = records[key]?.file {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(file))
        }
        memory[key] = nil
    }

    private func save() {
        let snapshot = records
        let url = indexURL
        Task.detached(priority: .utility) {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }
}

enum BackgroundRemover {
    static func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        let scale = longest > maxSide ? maxSide / longest : 1
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Keeps the main subject and makes the rest transparent (Vision, iOS 17).
    static func cutout(_ image: UIImage) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do {
            try handler.perform([request])
            guard let result = request.results?.first, !result.allInstances.isEmpty else { return nil }
            let buffer = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: true)
            let ci = CIImage(cvPixelBuffer: buffer)
            guard let out = CIContext().createCGImage(ci, from: ci.extent) else { return nil }
            return UIImage(cgImage: out)
        } catch {
            return nil
        }
    }
}
