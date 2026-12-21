import MapKit
import UIKit

/// World-sized overlay holding the photo locations (sorted by x for fast range lookup).
final class HeatmapOverlay: NSObject, MKOverlay {
    let points: [MKMapPoint]
    let radius: CGFloat
    let coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)
    let boundingMapRect = MKMapRect.world

    init(points: [MKMapPoint], radius: CGFloat) {
        self.points = points.sorted { $0.x < $1.x }
        self.radius = radius
        super.init()
    }

    /// First index whose x >= value.
    func lowerBound(_ value: Double) -> Int {
        var lo = 0, hi = points.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if points[mid].x < value { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }
}

/// Draws a Google Photos style heatmap: soft blobs accumulated into an
/// intensity mask, then colourised purple → blue → green → yellow → red.
final class HeatmapRenderer: MKOverlayRenderer {
    private let heat: HeatmapOverlay

    init(heat: HeatmapOverlay) {
        self.heat = heat
        super.init(overlay: heat)
    }

    private struct Bin {
        var n = 0
        var sx = 0.0
        var sy = 0.0
    }

    private static let gradient: CGGradient = {
        let space = CGColorSpaceCreateDeviceRGB()
        let colors = [UIColor(white: 0, alpha: 1).cgColor, UIColor(white: 0, alpha: 0.45).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray
        let locations: [CGFloat] = [0, 0.45, 1]
        return CGGradient(colorsSpace: space, colors: colors, locations: locations)!
    }()

    /// 256-entry premultiplied RGBA lookup table.
    private static let palette: [UInt8] = {
        let stops: [(Double, (Double, Double, Double))] = [
            (0.0, (0.55, 0.36, 0.95)),
            (0.30, (0.33, 0.50, 1.00)),
            (0.52, (0.30, 0.82, 0.72)),
            (0.72, (1.00, 0.84, 0.30)),
            (1.0, (1.00, 0.36, 0.46)),
        ]
        var out = [UInt8](repeating: 0, count: 256 * 4)
        for i in 0..<256 {
            let t = Double(i) / 255
            var c = stops.last!.1
            for k in 0..<(stops.count - 1) where t <= stops[k + 1].0 {
                let (a, ca) = stops[k]
                let (b, cb) = stops[k + 1]
                let u = (t - a) / (b - a)
                c = (ca.0 + (cb.0 - ca.0) * u, ca.1 + (cb.1 - ca.1) * u, ca.2 + (cb.2 - ca.2) * u)
                break
            }
            let alpha = i == 0 ? 0 : min(1.0, 0.25 + t * 1.4) * 0.82
            out[i * 4] = UInt8(c.0 * alpha * 255)
            out[i * 4 + 1] = UInt8(c.1 * alpha * 255)
            out[i * 4 + 2] = UInt8(c.2 * alpha * 255)
            out[i * 4 + 3] = UInt8(alpha * 255)
        }
        return out
    }()

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        let pixelScale = 2.0
        let zs = Double(zoomScale)
        let side = Int((mapRect.size.width * zs * pixelScale).rounded(.up))
        guard side > 0, side <= 2048, !heat.points.isEmpty else { return }

        let radiusPx = Double(heat.radius) * pixelScale
        let radiusMap = Double(heat.radius) / zs
        let ex = mapRect.insetBy(dx: -radiusMap, dy: -radiusMap)

        // Bin nearby points so dense areas stay fast at low zoom.
        let cell = max(2.0, radiusPx / 3)
        var bins: [Int: Bin] = [:]
        var i = heat.lowerBound(ex.minX)
        let pts = heat.points
        while i < pts.count, pts[i].x <= ex.maxX {
            let p = pts[i]
            i += 1
            if p.y < ex.minY || p.y > ex.maxY { continue }
            let px = (p.x - mapRect.minX) * zs * pixelScale
            let py = (p.y - mapRect.minY) * zs * pixelScale
            let key = (Int(floor(px / cell)) + 50_000) * 100_000 + (Int(floor(py / cell)) + 50_000)
            var b = bins[key] ?? Bin()
            b.n += 1
            b.sx += px
            b.sy += py
            bins[key] = b
        }
        guard !bins.isEmpty else { return }

        let bytesPerRow = side * 4
        guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }

        for b in bins.values {
            let c = CGPoint(x: b.sx / Double(b.n), y: b.sy / Double(b.n))
            let strength = min(1.0, 0.16 + 0.14 * log2(Double(b.n) + 1))
            ctx.saveGState()
            ctx.setAlpha(CGFloat(strength))
            ctx.drawRadialGradient(Self.gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: CGFloat(radiusPx), options: [])
            ctx.restoreGState()
        }

        guard let data = ctx.data else { return }
        let buf = data.bindMemory(to: UInt8.self, capacity: side * bytesPerRow)
        let lut = Self.palette
        for idx in stride(from: 0, to: side * bytesPerRow, by: 4) {
            let a = Int(buf[idx + 3])
            let o = a * 4
            buf[idx] = lut[o]
            buf[idx + 1] = lut[o + 1]
            buf[idx + 2] = lut[o + 2]
            buf[idx + 3] = lut[o + 3]
        }

        guard let image = ctx.makeImage() else { return }
        context.draw(image, in: rect(for: mapRect))
    }
}

// MARK: - Photo pins

final class PhotoAnnotation: NSObject, MKAnnotation {
    let id: String
    let coordinate: CLLocationCoordinate2D

    init(id: String, coordinate: CLLocationCoordinate2D) {
        self.id = id
        self.coordinate = coordinate
        super.init()
    }
}

class ThumbAnnotationView: MKAnnotationView {
    let imageView = UIImageView()
    private var requestID: PHImageRequestIDBox?

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 50, height: 50)
        centerOffset = CGPoint(x: 0, y: -25)
        backgroundColor = .white
        layer.cornerRadius = 9
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 0, height: 2)
        imageView.frame = bounds.insetBy(dx: 3, dy: 3)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 7
        imageView.backgroundColor = UIColor.secondarySystemBackground
        addSubview(imageView)
        collisionMode = .rectangle
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        ThumbnailLoader.shared.cancel(requestID?.value)
        requestID = nil
        imageView.image = nil
    }

    func loadThumb(id: String) {
        ThumbnailLoader.shared.cancel(requestID?.value)
        let box = PHImageRequestIDBox()
        requestID = box
        box.value = ThumbnailLoader.shared.request(id: id, pointSize: CGSize(width: 44, height: 44)) { [weak self, weak box] image in
            guard let self, let box, self.requestID === box else { return }
            self.imageView.image = image
        }
    }
}

final class PHImageRequestIDBox {
    var value: Int32?
}

final class PhotoAnnotationView: ThumbAnnotationView {
    static let reuseID = "photo"

    override var annotation: MKAnnotation? {
        didSet {
            clusteringIdentifier = "photo"
            if let a = annotation as? PhotoAnnotation { loadThumb(id: a.id) }
        }
    }

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        clusteringIdentifier = "photo"
        displayPriority = .defaultLow
        if let a = annotation as? PhotoAnnotation { loadThumb(id: a.id) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class PhotoClusterView: ThumbAnnotationView {
    static let reuseID = "photoCluster"
    private let badge = UILabel()

    override var annotation: MKAnnotation? {
        didSet { configure() }
    }

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        displayPriority = .defaultHigh
        badge.font = .systemFont(ofSize: 12, weight: .bold)
        badge.textColor = .white
        badge.backgroundColor = UIColor.systemPink
        badge.textAlignment = .center
        badge.layer.cornerRadius = 10
        badge.clipsToBounds = true
        addSubview(badge)
        configure()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func configure() {
        guard let cluster = annotation as? MKClusterAnnotation else { return }
        let n = cluster.memberAnnotations.count
        badge.text = n > 999 ? "999+" : "\(n)"
        let w = max(20, badge.intrinsicContentSize.width + 10)
        badge.frame = CGRect(x: bounds.width - w + 8, y: -8, width: w, height: 20)
        if let first = cluster.memberAnnotations.compactMap({ $0 as? PhotoAnnotation }).first {
            loadThumb(id: first.id)
        }
    }
}
