import Foundation
import CoreLocation
import MapKit

/// EXIF information read from the original image file.
struct PhotoMeta: Codable, Hashable {
    var make: String?
    var model: String?
    var lensMake: String?
    var lensModel: String?
    var focalLength: Double?
    var focal35: Double?
    var fNumber: Double?
    var exposureTime: Double?
    var iso: Int?

    var hasExposure: Bool {
        focalLength != nil || fNumber != nil || exposureTime != nil || iso != nil
    }
}

struct PhotoItem: Identifiable, Hashable {
    let id: String
    let latitude: Double?
    let longitude: Double?
    let date: Date?
    var isFavorite: Bool
    let pixelWidth: Int
    let pixelHeight: Int
    private(set) var meta: PhotoMeta?
    private(set) var camera: String?
    private(set) var lens: String?
    private(set) var cameraBrand: String?
    private(set) var lensBrand: String?

    init(id: String, latitude: Double?, longitude: Double?, date: Date?, isFavorite: Bool, pixelWidth: Int, pixelHeight: Int) {
        self.id = id
        self.latitude = latitude
        self.longitude = longitude
        self.date = date
        self.isFavorite = isFavorite
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    mutating func apply(meta m: PhotoMeta) {
        meta = m
        cameraBrand = GearNaming.brand(m.make)
        camera = GearNaming.cameraName(make: m.make, model: m.model)
        lens = GearNaming.lensName(model: m.lensModel)
        lensBrand = lens.flatMap { GearNaming.lensBrand(lensName: $0, lensMake: m.lensMake, cameraBrand: cameraBrand) }
    }
}

struct PhotoFilter: Hashable {
    var camera: String?
    var lens: String?
    var favoritesOnly = false
    var startDate: Date?
    var endDate: Date?

    var isActive: Bool {
        camera != nil || lens != nil || favoritesOnly || startDate != nil || endDate != nil
    }

    func matcher() -> (PhotoItem) -> Bool {
        let cal = Calendar.current
        let lower = startDate.map { cal.startOfDay(for: $0) }
        let upper = endDate.flatMap { cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: $0)) }
        let cam = self.camera
        let lns = self.lens
        let fav = self.favoritesOnly
        return { p in
            if let cam, p.camera != cam { return false }
            if let lns, p.lens != lns { return false }
            if fav && !p.isFavorite { return false }
            if let lower {
                guard let d = p.date, d >= lower else { return false }
            }
            if let upper {
                guard let d = p.date, d < upper else { return false }
            }
            return true
        }
    }
}

enum CameraKind: String, Hashable {
    case phone, mirrorless, dslr, compact, drone, action, unknown

    var label: String {
        switch self {
        case .phone: return L("手机")
        case .mirrorless: return L("无反相机")
        case .dslr: return L("单反相机")
        case .compact: return L("便携相机")
        case .drone: return L("无人机")
        case .action: return L("运动相机")
        case .unknown: return L("相机")
        }
    }
}

enum LensKind: String, Hashable {
    case phone, wide, standard, tele, zoom, unknown

    var label: String {
        switch self {
        case .phone: return L("手机镜头")
        case .wide: return L("广角定焦")
        case .standard: return L("标准定焦")
        case .tele: return L("长焦定焦")
        case .zoom: return L("变焦镜头")
        case .unknown: return L("镜头")
        }
    }
}

struct GearStat: Identifiable, Hashable {
    enum Kind: String, Hashable { case camera, lens }

    var id: String { kind.rawValue + "|" + name }
    let kind: Kind
    let name: String
    let brand: String?
    let cameraKind: CameraKind
    let lensKind: LensKind
    let focalLabel: String?
    var count = 0
    var firstDate: Date?
    var lastDate: Date?

    init(kind: Kind, name: String, sample: PhotoItem) {
        self.kind = kind
        self.name = name
        switch kind {
        case .camera:
            brand = sample.cameraBrand
            cameraKind = GearNaming.cameraKind(brand: sample.cameraBrand, name: name)
            lensKind = .unknown
            focalLabel = nil
        case .lens:
            brand = sample.lensBrand
            cameraKind = .unknown
            let isPhone = GearNaming.cameraKind(brand: sample.cameraBrand, name: sample.camera ?? "") == .phone
            lensKind = GearNaming.lensKind(name: name, focal35: sample.meta?.focal35, focal: sample.meta?.focalLength, isPhone: isPhone)
            focalLabel = GearNaming.focalLabel(lensName: name, focal: sample.meta?.focalLength)
        }
    }

    mutating func add(_ p: PhotoItem) {
        count += 1
        if let d = p.date {
            if firstDate == nil || d < firstDate! { firstDate = d }
            if lastDate == nil || d > lastDate! { lastDate = d }
        }
    }
}

/// Navigation routes. Equality uses a token so big id arrays are never hashed.
struct PagerRoute: Hashable {
    let token = UUID()
    let ids: [String]
    let start: String
    static func == (a: PagerRoute, b: PagerRoute) -> Bool { a.token == b.token }
    func hash(into h: inout Hasher) { h.combine(token) }
}

struct GridRoute: Hashable {
    let token = UUID()
    let ids: [String]
    let title: String
    static func == (a: GridRoute, b: GridRoute) -> Bool { a.token == b.token }
    func hash(into h: inout Hasher) { h.combine(token) }
}

struct GearRoute: Hashable {
    let kind: GearStat.Kind
    let name: String
}

enum AppTab: Hashable { case map, photos, gear, settings }

enum Prefs {
    static let hideScreenshots = "hideScreenshots"
    static let allowICloud = "allowICloud"
    static let heatRadius = "heatRadius"
    static let mapStyle = "mapStyle"
    static let autoGearPhotos = "autoGearPhotos"
}
