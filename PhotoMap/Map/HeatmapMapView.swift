import SwiftUI
import MapKit
import CoreLocation

enum MapMode: String { case heat, pins }

struct PhotoPin {
    let id: String
    let coordinate: CLLocationCoordinate2D
}

final class MapController: NSObject, ObservableObject, CLLocationManagerDelegate {
    weak var mapView: MKMapView?
    private let locationManager = CLLocationManager()
    private var wantsLocation = false

    override init() {
        super.init()
        locationManager.delegate = self
    }

    func fit(points: [MKMapPoint], animated: Bool = true) {
        guard let map = mapView, let first = points.first else { return }
        if map.bounds.width < 10 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.fit(points: points, animated: animated) }
            return
        }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for p in points {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        let minSize = 4000.0
        let w = max(maxX - minX, minSize), h = max(maxY - minY, minSize)
        let rect = MKMapRect(x: (minX + maxX) / 2 - w / 2, y: (minY + maxY) / 2 - h / 2, width: w, height: h)
        map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 140, left: 40, bottom: 170, right: 60), animated: animated)
    }

    func show(region: MKCoordinateRegion) {
        mapView?.setRegion(region, animated: true)
    }

    func show(coordinate: CLLocationCoordinate2D, meters: CLLocationDistance) {
        show(region: MKCoordinateRegion(center: coordinate, latitudinalMeters: meters, longitudinalMeters: meters))
    }

    func locateUser() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            wantsLocation = true
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            followUser()
        default:
            break
        }
    }

    private func followUser() {
        guard let map = mapView else { return }
        map.showsUserLocation = true
        map.setUserTrackingMode(.follow, animated: true)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        if wantsLocation && (s == .authorizedWhenInUse || s == .authorizedAlways) {
            wantsLocation = false
            followUser()
        }
    }
}

struct HeatmapMapView: UIViewRepresentable {
    let points: [MKMapPoint]
    let pins: [PhotoPin]
    let signature: Int
    let mode: MapMode
    let mapType: MKMapType
    let radius: CGFloat
    let controller: MapController
    var onRegionChange: (MKMapRect) -> Void
    var onSelectPhoto: (String) -> Void
    var onSelectCluster: ([String]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsCompass = false
        map.showsScale = false
        map.register(PhotoAnnotationView.self, forAnnotationViewWithReuseIdentifier: PhotoAnnotationView.reuseID)
        map.register(PhotoClusterView.self, forAnnotationViewWithReuseIdentifier: PhotoClusterView.reuseID)
        map.mapType = mapType
        controller.mapView = map
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let c = context.coordinator
        c.parent = self
        if map.mapType != mapType { map.mapType = mapType }
        if c.signature != signature || c.radius != radius || c.mode != mode {
            c.signature = signature
            c.radius = radius
            c.mode = mode
            c.pins = pins
            c.apply(points: points, on: map)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: HeatmapMapView
        var signature = Int.min
        var radius: CGFloat = 0
        var mode: MapMode = .heat
        var pins: [PhotoPin] = []
        private var heatOverlay: HeatmapOverlay?
        private var shown: [String: PhotoAnnotation] = [:]
        private let maxPins = 500

        init(parent: HeatmapMapView) {
            self.parent = parent
        }

        func apply(points: [MKMapPoint], on map: MKMapView) {
            if let old = heatOverlay {
                map.removeOverlay(old)
                heatOverlay = nil
            }
            if mode == .heat {
                removeAllPins(map)
                let overlay = HeatmapOverlay(points: points, radius: radius)
                heatOverlay = overlay
                map.addOverlay(overlay, level: .aboveRoads)
            } else {
                removeAllPins(map)
                refreshPins(map)
            }
        }

        private func removeAllPins(_ map: MKMapView) {
            if !shown.isEmpty {
                map.removeAnnotations(Array(shown.values))
                shown.removeAll()
            }
        }

        private func refreshPins(_ map: MKMapView) {
            let rect = map.visibleMapRect
            var wanted: [String: PhotoPin] = [:]
            for p in pins {
                if rect.contains(MKMapPoint(p.coordinate)) {
                    wanted[p.id] = p
                    if wanted.count >= maxPins { break }
                }
            }
            let remove = shown.filter { wanted[$0.key] == nil }
            if !remove.isEmpty {
                map.removeAnnotations(Array(remove.values))
                for k in remove.keys { shown[k] = nil }
            }
            var add: [PhotoAnnotation] = []
            for (id, p) in wanted where shown[id] == nil {
                let a = PhotoAnnotation(id: id, coordinate: p.coordinate)
                shown[id] = a
                add.append(a)
            }
            if !add.isEmpty { map.addAnnotations(add) }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let heat = overlay as? HeatmapOverlay {
                return HeatmapRenderer(heat: heat)
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            let rect = mapView.visibleMapRect
            if mode == .pins { refreshPins(mapView) }
            DispatchQueue.main.async { self.parent.onRegionChange(rect) }
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let cluster = annotation as? MKClusterAnnotation {
                return mapView.dequeueReusableAnnotationView(withIdentifier: PhotoClusterView.reuseID, for: cluster)
            }
            if annotation is PhotoAnnotation {
                return mapView.dequeueReusableAnnotationView(withIdentifier: PhotoAnnotationView.reuseID, for: annotation)
            }
            return nil
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            if let cluster = view.annotation as? MKClusterAnnotation {
                let ids = cluster.memberAnnotations.compactMap { ($0 as? PhotoAnnotation)?.id }
                mapView.deselectAnnotation(cluster, animated: false)
                parent.onSelectCluster(ids)
            } else if let a = view.annotation as? PhotoAnnotation {
                mapView.deselectAnnotation(a, animated: false)
                parent.onSelectPhoto(a.id)
            }
        }
    }
}
