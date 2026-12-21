import Foundation
import UIKit
import Vision
import CoreImage

/// Where a gear picture came from, so the app can credit it.
struct GearImageRecord: Codable, Hashable {
    enum Source: String, Codable { case wikimedia, custom, icon, notFound }
    var source: Source
    var file: String?
    var title: String?
    var author: String?
    var license: String?
    var pageURL: String?
    var date = Date()
}

/// Finds real photos of cameras and lenses on Wikimedia Commons (free licences only),
/// cuts out the background on device, and caches the result as a transparent PNG.
@MainActor
final class GearImageStore: ObservableObject {
    static let shared = GearImageStore()

    @Published private(set) var records: [String: GearImageRecord] = [:]
    private var memory: [String: UIImage] = [:]
    private var inFlight = Set<String>()
    private var queue: [(String, GearQuery)] = []
    private var running = 0
    private let maxConcurrent = 2

    private let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("gear-images", isDirectory: true)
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

    static var autoDownload: Bool {
        UserDefaults.standard.object(forKey: Prefs.autoGearPhotos) as? Bool ?? true
    }

    func image(for key: String) -> UIImage? {
        if let img = memory[key] { return img }
        guard let rec = records[key], let file = rec.file else { return nil }
        guard let img = UIImage(contentsOfFile: dir.appendingPathComponent(file).path) else { return nil }
        memory[key] = img
        return img
    }

    /// Starts a lookup if this gear has no picture yet.
    func ensure(_ stat: GearStat) {
        let key = stat.id
        guard Self.autoDownload, !inFlight.contains(key) else { return }
        if let rec = records[key] {
            switch rec.source {
            case .wikimedia, .custom, .icon: return
            case .notFound:
                if Date().timeIntervalSince(rec.date) < 14 * 86_400 { return }
            }
        }
        inFlight.insert(key)
        queue.append((key, GearQuery(stat: stat)))
        pump()
    }

    func retry(_ stat: GearStat) {
        remove(key: stat.id)
        records[stat.id] = nil
        save()
        ensure(stat)
    }

    func useIcon(_ stat: GearStat) {
        remove(key: stat.id)
        records[stat.id] = GearImageRecord(source: .icon)
        save()
    }

    func setCustom(_ stat: GearStat, data: Data) async -> Bool {
        guard let raw = UIImage(data: data) else { return false }
        let key = stat.id
        let cut = await Task.detached(priority: .userInitiated) { () -> Data? in
            let small = BackgroundRemover.downscale(raw, maxSide: 1400)
            let result = BackgroundRemover.cutout(small) ?? small
            return result.pngData()
        }.value
        guard let png = cut else { return false }
        store(key: key, png: png, record: GearImageRecord(source: .custom))
        return true
    }

    // MARK: Private

    private func pump() {
        while running < maxConcurrent, !queue.isEmpty {
            let (key, query) = queue.removeFirst()
            running += 1
            Task {
                let found = await WikimediaLookup.find(query)
                self.finish(key: key, found: found)
            }
        }
    }

    private func finish(key: String, found: WikimediaLookup.Result?) {
        running -= 1
        inFlight.remove(key)
        if let found {
            store(key: key, png: found.png, record: GearImageRecord(source: .wikimedia, title: found.title,
                                                                   author: found.author, license: found.license,
                                                                   pageURL: found.pageURL))
        } else if records[key] == nil || records[key]?.source == .notFound {
            records[key] = GearImageRecord(source: .notFound)
            save()
        }
        pump()
    }

    private func store(key: String, png: Data, record: GearImageRecord) {
        remove(key: key)
        let file = "\(UUID().uuidString).png"
        do {
            try png.write(to: dir.appendingPathComponent(file), options: .atomic)
        } catch {
            return
        }
        var rec = record
        rec.file = file
        records[key] = rec
        memory[key] = nil
        save()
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

/// Search words for one camera or lens, plus the tokens a match must contain.
struct GearQuery: Sendable {
    let search: String
    let required: [String]
    let brand: String?

    init(stat: GearStat) {
        var name = stat.name
        if stat.kind == .lens, stat.lensKind == .phone {
            // "iPhone 15 Pro back triple camera 6.765mm f/1.78" -> "iPhone 15 Pro"
            if let r = name.range(of: #"\s+(back|front)\b.*$"#, options: [.regularExpression, .caseInsensitive]) {
                name.removeSubrange(r)
            }
        }
        name = GearQuery.expandModelCodes(name, brand: stat.brand)
        if let b = stat.brand, !name.lowercased().contains(b.lowercased()), b != "Apple" {
            name = "\(b) \(name)"
        }
        search = name
        brand = stat.brand == "Apple" ? nil : stat.brand?.lowercased()
        let stop: Set<String> = ["mm", "f", "lens", "camera", "digital"]
        required = name.lowercased()
            .replacingOccurrences(of: "α", with: "alpha ")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { !stop.contains($0) }
    }

    /// Turns maker codes into the names Wikipedia uses, e.g. Sony ILCE-7M4 -> Sony Alpha 7 IV, Nikon Z 6_2 -> Nikon Z 6 II.
    static func expandModelCodes(_ name: String, brand: String?) -> String {
        var s = name
        let roman = ["", "", "II", "III", "IV", "V", "VI"]
        if brand == "Sony", let r = s.range(of: #"ILCE-(\d+)([A-Z]*?)(?:M(\d))?$"#, options: .regularExpression) {
            let code = String(s[r])
            let parts = code.replacingOccurrences(of: "ILCE-", with: "")
            var number = ""
            var suffix = ""
            var mark = ""
            if let m = parts.range(of: #"M\d$"#, options: .regularExpression) {
                let d = Int(parts[m].dropFirst()) ?? 0
                mark = d < roman.count ? roman[d] : ""
                let head = String(parts[..<m.lowerBound])
                number = String(head.prefix { $0.isNumber })
                suffix = String(head.drop { $0.isNumber })
            } else {
                number = String(parts.prefix { $0.isNumber })
                suffix = String(parts.drop { $0.isNumber })
            }
            var alpha = "Alpha \(number)\(suffix)"
            if !mark.isEmpty { alpha += " \(mark)" }
            s.replaceSubrange(r, with: alpha)
        }
        if let r = s.range(of: #"_(\d)$"#, options: .regularExpression) {
            let d = Int(s[r].dropFirst()) ?? 0
            s.replaceSubrange(r, with: d < roman.count ? " \(roman[d])" : "")
        }
        return s
    }
}

enum WikimediaLookup {
    struct Result: Sendable {
        let png: Data
        let title: String
        let author: String?
        let license: String?
        let pageURL: String?
    }

    private struct Candidate {
        let fileTitle: String
        let thumbURL: URL
        let author: String?
        let license: String?
        let pageURL: String?
        let score: Int
    }

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.httpAdditionalHeaders = ["User-Agent": "PhotoMapApp/1.0 (iOS; personal photo album)"]
        cfg.timeoutIntervalForRequest = 20
        return URLSession(configuration: cfg)
    }()

    static func find(_ q: GearQuery) async -> Result? {
        var candidates: [Candidate] = []
        // 1. The lead image of a matching English Wikipedia article.
        for title in await wikipediaFiles(q) {
            if let c = await commonsInfo(fileTitle: title, q: q, bonus: 100) { candidates.append(c) }
        }
        // 2. Files on Wikimedia Commons whose names match the model.
        if candidates.isEmpty {
            candidates += await commonsSearch(q)
        }
        for c in candidates.sorted(by: { $0.score > $1.score }).prefix(3) {
            guard let fetched = try? await session.data(from: c.thumbURL), let img = UIImage(data: fetched.0) else { continue }
            let png: Data? = await Task.detached(priority: .utility) {
                let small = BackgroundRemover.downscale(img, maxSide: 1200)
                guard let cut = BackgroundRemover.cutout(small) else { return nil }
                return cut.pngData()
            }.value
            guard let png else { continue }
            let display = c.fileTitle.replacingOccurrences(of: "File:", with: "")
            return Result(png: png, title: display, author: c.author, license: c.license, pageURL: c.pageURL)
        }
        return nil
    }

    private static func api(_ host: String, _ params: [String: String]) -> URL? {
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = host
        comps.path = "/w/api.php"
        var items = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        items.append(URLQueryItem(name: "format", value: "json"))
        items.append(URLQueryItem(name: "formatversion", value: "2"))
        comps.queryItems = items
        return comps.url
    }

    private static func json(_ url: URL?) async -> [String: Any]? {
        guard let url, let fetched = try? await session.data(from: url) else { return nil }
        return (try? JSONSerialization.jsonObject(with: fetched.0)) as? [String: Any]
    }

    /// Normalised text used to compare names: lower-case letters and digits only.
    static func squash(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: "α", with: "alpha")
            .filter { $0.isLetter || $0.isNumber }
    }

    /// Score > 0 when every required token of the gear name appears in the title.
    private static func matchScore(title: String, q: GearQuery) -> Int {
        let t = squash(title.replacingOccurrences(of: "File:", with: ""))
        if let b = q.brand, !t.contains(squash(b)) { return 0 }
        for token in q.required where !t.contains(token) { return 0 }
        let bad = ["sample", "taken", "shotwith", "photoby", "box", "manual", "logo", "diagram", "sensor", "mount"]
        if bad.contains(where: { t.contains($0) }) { return 0 }
        // Prefer titles with little extra text.
        return max(1, 100 - max(0, t.count - squash(q.search).count))
    }

    private static func wikipediaFiles(_ q: GearQuery) async -> [String] {
        let url = api("en.wikipedia.org", [
            "action": "query", "generator": "search", "gsrsearch": q.search, "gsrlimit": "4",
            "gsrnamespace": "0", "prop": "pageimages", "piprop": "name", "redirects": "1",
        ])
        guard let root = await json(url), let query = root["query"] as? [String: Any],
              let pages = query["pages"] as? [[String: Any]] else { return [] }
        let sorted = pages.sorted { ($0["index"] as? Int ?? 99) < ($1["index"] as? Int ?? 99) }
        var files: [String] = []
        for p in sorted {
            guard let title = p["title"] as? String, matchScore(title: title, q: q) > 0,
                  let image = p["pageimage"] as? String else { continue }
            let lower = image.lowercased()
            if lower.hasSuffix(".svg") { continue }
            files.append("File:" + image)
        }
        return files
    }

    private static func parseInfo(_ page: [String: Any], q: GearQuery, bonus: Int, requireTitleMatch: Bool) -> Candidate? {
        guard let title = page["title"] as? String,
              let infos = page["imageinfo"] as? [[String: Any]], let info = infos.first else { return nil }
        let mime = info["mime"] as? String ?? ""
        guard mime == "image/jpeg" || mime == "image/png" else { return nil }
        let meta = info["extmetadata"] as? [String: Any]
        func value(_ k: String) -> String? {
            guard let entry = meta?[k] as? [String: Any], let v = entry["value"] as? String else { return nil }
            return stripHTML(v)
        }
        let license = value("LicenseShortName")
        if let l = license?.lowercased(), l.contains("fair use") || l.contains("non-free") { return nil }
        let score: Int
        if requireTitleMatch {
            score = matchScore(title: title, q: q)
            if score == 0 { return nil }
        } else {
            score = 1
        }
        guard let thumb = (info["thumburl"] as? String).flatMap({ URL(string: $0) }) ?? (info["url"] as? String).flatMap({ URL(string: $0) }) else { return nil }
        return Candidate(fileTitle: title, thumbURL: thumb, author: value("Artist"), license: license,
                         pageURL: info["descriptionurl"] as? String, score: score + bonus)
    }

    private static func commonsInfo(fileTitle: String, q: GearQuery, bonus: Int) async -> Candidate? {
        let url = api("commons.wikimedia.org", [
            "action": "query", "titles": fileTitle, "prop": "imageinfo",
            "iiprop": "url|mime|extmetadata", "iiurlwidth": "1000",
            "iiextmetadatafilter": "LicenseShortName|Artist",
        ])
        // Files that exist only on English Wikipedia are usually non-free, so they are skipped here.
        guard let root = await json(url), let query = root["query"] as? [String: Any],
              let pages = query["pages"] as? [[String: Any]], let page = pages.first,
              page["missing"] == nil else { return nil }
        return parseInfo(page, q: q, bonus: bonus, requireTitleMatch: false)
    }

    private static func commonsSearch(_ q: GearQuery) async -> [Candidate] {
        let url = api("commons.wikimedia.org", [
            "action": "query", "generator": "search", "gsrsearch": "\(q.search) filetype:bitmap",
            "gsrnamespace": "6", "gsrlimit": "12", "prop": "imageinfo",
            "iiprop": "url|mime|extmetadata", "iiurlwidth": "1000",
            "iiextmetadatafilter": "LicenseShortName|Artist",
        ])
        guard let root = await json(url), let query = root["query"] as? [String: Any],
              let pages = query["pages"] as? [[String: Any]] else { return [] }
        return pages.compactMap { parseInfo($0, q: q, bonus: 0, requireTitleMatch: true) }
    }

    static func stripHTML(_ s: String) -> String {
        let noTags = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        return noTags.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum BackgroundRemover {
    static func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return image.normalized() }
        let scale = maxSide / longest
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

private extension UIImage {
    /// Redraws the image upright so Vision and PNG export see the right orientation.
    func normalized() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in draw(at: .zero) }
    }
}
