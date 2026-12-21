import Foundation

enum GearNaming {
    private static let brands: [(String, String)] = [
        ("NIKON", "Nikon"), ("CANON", "Canon"), ("SONY", "Sony"), ("FUJIFILM", "Fujifilm"), ("FUJI", "Fujifilm"),
        ("OLYMPUS", "Olympus"), ("OM DIGITAL", "OM System"), ("PANASONIC", "Panasonic"), ("LEICA", "Leica"),
        ("PENTAX", "Pentax"), ("RICOH", "Ricoh"), ("HASSELBLAD", "Hasselblad"), ("SIGMA", "Sigma"),
        ("APPLE", "Apple"), ("SAMSUNG", "Samsung"), ("GOOGLE", "Google"), ("DJI", "DJI"), ("GOPRO", "GoPro"),
        ("XIAOMI", "Xiaomi"), ("HUAWEI", "Huawei"), ("HONOR", "Honor"), ("OPPO", "OPPO"), ("VIVO", "vivo"),
        ("ONEPLUS", "OnePlus"), ("INSTA360", "Insta360"), ("ARASHI VISION", "Insta360"), ("TAMRON", "Tamron"),
        ("ZEISS", "Zeiss"), ("VILTROX", "Viltrox"), ("TTARTISAN", "TTArtisan"), ("7ARTISANS", "7Artisans"),
        ("LAOWA", "Laowa"), ("VOIGTLANDER", "Voigtländer"), ("SAMYANG", "Samyang"), ("TOKINA", "Tokina"),
        ("PHASE ONE", "Phase One"), ("SIGMA", "Sigma"),
    ]

    private static let phoneBrands: Set<String> = ["Apple", "Samsung", "Google", "Xiaomi", "Huawei", "Honor", "OPPO", "vivo", "OnePlus"]

    static func clean(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\0"))), !t.isEmpty else { return nil }
        return t
    }

    static func brand(_ make: String?) -> String? {
        guard let m = clean(make) else { return nil }
        let u = m.uppercased()
        for (k, v) in brands where u.hasPrefix(k) { return v }
        return m.capitalized
    }

    static func cameraName(make: String?, model: String?) -> String? {
        guard var name = clean(model) else { return nil }
        let b = brand(make)
        if let mk = clean(make), name.uppercased().hasPrefix(mk.uppercased()) {
            name = String(name.dropFirst(mk.count)).trimmingCharacters(in: .whitespaces)
        }
        if let b {
            if name.uppercased().hasPrefix(b.uppercased()) {
                name = String(name.dropFirst(b.count)).trimmingCharacters(in: .whitespaces)
            }
            if b == "Apple" { return name.isEmpty ? "Apple" : name }
            return name.isEmpty ? b : "\(b) \(name)"
        }
        return name
    }

    static func lensName(model: String?) -> String? {
        guard let m = clean(model) else { return nil }
        if m.allSatisfy({ $0 == "-" || $0 == " " }) { return nil }
        if m.contains("0.0 mm") || m == "0mm f/0" { return nil }
        return m
    }

    static func lensBrand(lensName: String, lensMake: String?, cameraBrand: String?) -> String? {
        if let b = brand(lensMake) { return b }
        let u = lensName.uppercased()
        for (k, v) in brands where u.hasPrefix(k) || u.contains(" " + k) { return v }
        if u.contains("NIKKOR") { return "Nikon" }
        if u.hasPrefix("RF") || u.hasPrefix("EF") { return "Canon" }
        if u.hasPrefix("FE ") || u.hasPrefix("E ") { return "Sony" }
        if u.hasPrefix("XF") || u.hasPrefix("XC") || u.hasPrefix("GF") { return "Fujifilm" }
        if u.contains("ZUIKO") { return "Olympus" }
        if u.hasPrefix("LUMIX") { return "Panasonic" }
        if u.contains("IPHONE") || u.contains("IPAD") { return "Apple" }
        return cameraBrand
    }

    static func cameraKind(brand: String?, name: String) -> CameraKind {
        let u = name.uppercased()
        guard let brand else { return u.contains("IPHONE") ? .phone : .unknown }
        if phoneBrands.contains(brand) || u.contains("IPHONE") { return .phone }
        switch brand {
        case "DJI":
            if u.contains("OSMO") || u.contains("POCKET") || u.contains("ACTION") { return .action }
            return .drone
        case "GoPro", "Insta360":
            return .action
        case "Canon":
            if u.contains("POWERSHOT") || u.contains("IXUS") { return .compact }
            if u.contains("EOS R") || u.contains("EOS M") { return .mirrorless }
            if u.contains("EOS") { return .dslr }
            return .mirrorless
        case "Nikon":
            if u.contains("COOLPIX") { return .compact }
            if u.range(of: #"NIKON Z|\bZ ?\d|\bZF|\bZFC"#, options: .regularExpression) != nil { return .mirrorless }
            if u.range(of: #"\bD ?\d"#, options: .regularExpression) != nil { return .dslr }
            return .mirrorless
        case "Sony":
            if u.contains("DSC") || u.contains("ZV-1") || u.contains("RX") { return .compact }
            if u.contains("ILCA") || u.contains("SLT") { return .dslr }
            return .mirrorless
        case "Fujifilm":
            if u.contains("X100") || u.contains("XF10") || u.contains("X70") || u.contains("FINEPIX") { return .compact }
            return .mirrorless
        case "Ricoh":
            return u.contains("GR") ? .compact : .dslr
        case "Pentax":
            return .dslr
        case "Leica":
            if u.contains(" Q") || u.contains("D-LUX") { return .compact }
            return .mirrorless
        default:
            return .mirrorless
        }
    }

    private static let zoomPattern = #"(\d+(\.\d+)?)\s*-\s*(\d+(\.\d+)?)\s*mm"#
    private static let primePattern = #"(\d+(\.\d+)?)\s*mm"#

    static func lensKind(name: String, focal35: Double?, focal: Double?, isPhone: Bool) -> LensKind {
        let u = name.uppercased()
        if isPhone || u.contains("IPHONE") || u.contains("IPAD") || u.contains("BACK") || u.contains("FRONT") { return .phone }
        if name.range(of: zoomPattern, options: [.regularExpression, .caseInsensitive]) != nil { return .zoom }
        var f: Double? = nil
        if let r = name.range(of: primePattern, options: [.regularExpression, .caseInsensitive]) {
            f = Double(name[r].lowercased().replacingOccurrences(of: "mm", with: "").trimmingCharacters(in: .whitespaces))
        }
        guard let mm = f ?? focal35 ?? focal else { return .unknown }
        if mm <= 30 { return .wide }
        if mm <= 60 { return .standard }
        return .tele
    }

    static func focalLabel(lensName: String, focal: Double?) -> String? {
        if let r = lensName.range(of: zoomPattern, options: [.regularExpression, .caseInsensitive]) {
            return lensName[r].replacingOccurrences(of: " ", with: "").lowercased()
        }
        if let r = lensName.range(of: primePattern, options: [.regularExpression, .caseInsensitive]) {
            return lensName[r].replacingOccurrences(of: " ", with: "").lowercased()
        }
        if let focal { return "\(Fmt.number(focal))mm" }
        return nil
    }
}

enum Fmt {
    static func number(_ v: Double) -> String {
        v.rounded() == v ? String(Int(v)) : String(format: "%.1f", v)
    }

    static func shutter(_ t: Double) -> String {
        if t >= 1 { return "\(number(t))s" }
        let d = (1 / t).rounded()
        return "1/\(Int(d))s"
    }

    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.autoupdatingCurrent
        f.setLocalizedDateFormatFromTemplate("yMMMM")
        return f
    }()

    private static let fullFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.autoupdatingCurrent
        f.setLocalizedDateFormatFromTemplate("yMMMdEEEEjmm")
        return f
    }()

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.autoupdatingCurrent
        f.setLocalizedDateFormatFromTemplate("yMMMd")
        return f
    }()

    static func month(_ d: Date) -> String { monthFormatter.string(from: d) }
    static func full(_ d: Date) -> String { fullFormatter.string(from: d) }
    static func day(_ d: Date) -> String { dayFormatter.string(from: d) }

    static func range(_ a: Date?, _ b: Date?) -> String {
        guard let a, let b else { return "" }
        let x = month(a), y = month(b)
        return x == y ? x : "\(x) - \(y)"
    }

    static func count(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: n)) ?? String(n)
    }
}
