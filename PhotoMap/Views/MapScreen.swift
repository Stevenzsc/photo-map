import SwiftUI
import MapKit

struct MapScreen: View {
    @EnvironmentObject var store: PhotoStore
    @StateObject private var controller = MapController()
    @AppStorage(Prefs.heatRadius) private var heatRadius = 22.0
    @AppStorage(Prefs.mapStyle) private var mapStyle = 0
    @State private var mode: MapMode = .heat
    @State private var points: [MKMapPoint] = []
    @State private var pins: [PhotoPin] = []
    @State private var signature = 0
    @State private var visibleRect: MKMapRect?
    @State private var visibleIDs: [String] = []
    @State private var visibleRange = ""
    @State private var didFit = false
    @State private var showFilter = false
    @State private var path = NavigationPath()

    private var mapType: MKMapType {
        switch mapStyle {
        case 1: return .hybrid
        case 2: return .satellite
        default: return .standard
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            HeatmapMapView(points: points, pins: pins, signature: signature, mode: mode, mapType: mapType,
                           radius: CGFloat(heatRadius), controller: controller,
                           onRegionChange: { rect in
                               visibleRect = rect
                               updateVisible()
                           },
                           onSelectPhoto: { id in
                               let ids = visibleIDs.contains(id) ? visibleIDs : [id]
                               path.append(PagerRoute(ids: ids, start: id))
                           },
                           onSelectCluster: { ids in
                               let set = Set(ids)
                               let ordered = store.filtered.filter { set.contains($0.id) }.map(\.id)
                               path.append(GridRoute(ids: ordered, title: L("%@ 张照片", Fmt.count(ordered.count))))
                           })
                .ignoresSafeArea(edges: .top)
                .overlay(alignment: .top) { topBar }
                .overlay(alignment: .trailing) { sideButtons }
                .safeAreaInset(edge: .bottom) { bottomCard }
                .toolbar(.hidden, for: .navigationBar)
                .sheet(isPresented: $showFilter) { FilterSheet(filter: store.filter) }
                .task(id: store.filteredVersion) { rebuild() }
                .appDestinations()
        }
    }

    // MARK: Overlays

    private var topBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                PlaceSearchBar(controller: controller)
                Button { showFilter = true } label: {
                    Image(systemName: store.filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            FilterChips()
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private var sideButtons: some View {
        VStack(spacing: 0) {
            mapButton(mode == .heat ? "photo.stack" : "flame", label: mode == .heat ? L("照片") : L("热度")) {
                mode = mode == .heat ? .pins : .heat
            }
            Divider().frame(width: 44)
            mapButton(mapStyle == 0 ? "globe.asia.australia" : "map", label: L("图层")) {
                mapStyle = (mapStyle + 1) % 3
            }
            Divider().frame(width: 44)
            mapButton("arrow.up.left.and.arrow.down.right", label: L("全部")) {
                controller.fit(points: points)
            }
            Divider().frame(width: 44)
            mapButton("location", label: L("定位")) {
                controller.locateUser()
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.trailing, 12)
    }

    private func mapButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 17))
                Text(label).font(.system(size: 9))
            }
            .frame(width: 48, height: 48)
        }
    }

    private var bottomCard: some View {
        Button {
            guard !visibleIDs.isEmpty else { return }
            path.append(GridRoute(ids: visibleIDs, title: L("此区域的照片")))
        } label: {
            VStack(spacing: 4) {
                Capsule().fill(Color.secondary.opacity(0.5)).frame(width: 36, height: 4)
                Text(L("%@ 张照片", Fmt.count(visibleIDs.count)))
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                if !visibleRange.isEmpty {
                    Text(visibleRange).font(.subheadline).foregroundStyle(.secondary)
                }
                if points.isEmpty && !store.isLoading {
                    Text("没有带位置信息的照片").font(.footnote).foregroundStyle(.secondary)
                }
                IndexingBanner()
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    // MARK: Data

    private func rebuild() {
        var pts: [MKMapPoint] = []
        var pinList: [PhotoPin] = []
        pts.reserveCapacity(store.filtered.count)
        for p in store.filtered {
            if let c = p.coordinate {
                pts.append(MKMapPoint(c))
                pinList.append(PhotoPin(id: p.id, coordinate: c))
            }
        }
        var h = Hasher()
        h.combine(pts.count)
        h.combine(store.filter)
        h.combine(pinList.first?.id)
        h.combine(pinList.last?.id)
        let sig = h.finalize()
        if sig != signature {
            points = pts
            pins = pinList
            signature = sig
        }
        updateVisible()
        if !didFit && !pts.isEmpty {
            didFit = true
            controller.fit(points: pts, animated: false)
        }
    }

    private func updateVisible() {
        guard let rect = visibleRect else { return }
        var ids: [String] = []
        var lo: Date?
        var hi: Date?
        for p in store.filtered {
            guard let c = p.coordinate, rect.contains(MKMapPoint(c)) else { continue }
            ids.append(p.id)
            if let d = p.date {
                if lo == nil || d < lo! { lo = d }
                if hi == nil || d > hi! { hi = d }
            }
        }
        visibleIDs = ids
        visibleRange = Fmt.range(lo, hi)
    }
}

struct PlaceSearchBar: View {
    let controller: MapController
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索地点", text: $query)
                    .submitLabel(.search)
                    .focused($focused)
                    .onSubmit { search() }
                if !query.isEmpty {
                    Button {
                        query = ""
                        results = []
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

            if !results.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(results, id: \.self) { item in
                        Button { select(item) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name ?? L("未命名地点")).foregroundStyle(.primary)
                                if let sub = item.placemark.title, sub != item.name {
                                    Text(sub).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        }
                        Divider()
                    }
                }
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = q
        if let region = controller.mapView?.region { request.region = region }
        Task { @MainActor in
            do {
                let response = try await MKLocalSearch(request: request).start()
                let items = Array(response.mapItems.prefix(5))
                if items.count == 1 {
                    select(items[0])
                } else {
                    results = items
                }
            } catch {
                results = []
            }
        }
    }

    private func select(_ item: MKMapItem) {
        controller.show(coordinate: item.placemark.coordinate, meters: 4000)
        results = []
        focused = false
    }
}
