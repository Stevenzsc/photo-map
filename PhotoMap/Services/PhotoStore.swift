import Foundation
import Photos
import SwiftUI

@MainActor
final class IndexingStatus: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var done = 0
    @Published private(set) var total = 0

    func begin(total: Int) {
        self.total = total
        done = 0
        isRunning = true
    }

    func progress(_ d: Int) { done = d }

    func finish() {
        done = total
        isRunning = false
    }
}

@MainActor
final class MetaCache {
    private(set) var entries: [String: PhotoMeta] = [:]
    private var loaded = false
    private var saveTask: Task<Void, Never>?

    private static func fileURL() -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("photo-meta-v1.json")
    }

    func loadIfNeeded() async {
        guard !loaded else { return }
        loaded = true
        let url = Self.fileURL()
        let decoded: [String: PhotoMeta] = await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url) else { return [:] }
            return (try? JSONDecoder().decode([String: PhotoMeta].self, from: data)) ?? [:]
        }.value
        entries = decoded
    }

    subscript(id: String) -> PhotoMeta? { entries[id] }

    func merge(_ batch: [String: PhotoMeta]) {
        entries.merge(batch) { _, new in new }
        scheduleSave()
    }

    func clear() {
        entries = [:]
        scheduleSave()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if Task.isCancelled { return }
            let snapshot = self.entries
            let url = Self.fileURL()
            await Task.detached(priority: .utility) {
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                if let data = try? JSONEncoder().encode(snapshot) {
                    try? data.write(to: url, options: .atomic)
                }
            }.value
        }
    }
}

struct FetchResult: @unchecked Sendable {
    var items: [PhotoItem]
    var assets: [String: PHAsset]
}

@MainActor
final class PhotoStore: NSObject, ObservableObject {
    enum Access { case unknown, denied, authorized, limited }

    @Published private(set) var access: Access = .unknown
    @Published private(set) var items: [PhotoItem] = []
    @Published private(set) var filtered: [PhotoItem] = []
    @Published private(set) var filteredVersion = 0
    @Published private(set) var cameras: [GearStat] = []
    @Published private(set) var lenses: [GearStat] = []
    @Published private(set) var indexedCount = 0
    @Published private(set) var isLoading = false
    @Published var selectedTab: AppTab = .map
    @Published var filter = PhotoFilter() {
        didSet { if filter != oldValue { applyFilter() } }
    }

    let indexing = IndexingStatus()

    private var indexByID: [String: Int] = [:]
    private let cache = MetaCache()
    private var unavailable = Set<String>()
    private var indexTask: Task<Void, Never>?
    private var reloadTask: Task<Void, Never>?
    private var observing = false

    // MARK: Lookup

    func item(_ id: String) -> PhotoItem? {
        guard let i = indexByID[id], i < items.count else { return nil }
        return items[i]
    }

    func stat(_ kind: GearStat.Kind, _ name: String) -> GearStat? {
        (kind == .camera ? cameras : lenses).first { $0.name == name }
    }

    // MARK: Loading

    func start() async {
        var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
        switch status {
        case .authorized: access = .authorized
        case .limited: access = .limited
        default:
            access = .denied
            return
        }
        if !observing {
            PHPhotoLibrary.shared().register(self)
            observing = true
        }
        await cache.loadIfNeeded()
        await reload()
    }

    func reload() async {
        isLoading = true
        let hide = UserDefaults.standard.object(forKey: Prefs.hideScreenshots) as? Bool ?? true
        let result = await Task.detached(priority: .userInitiated) {
            PhotoStore.fetchAll(hideScreenshots: hide)
        }.value
        AssetRegistry.shared.replace(result.assets)
        var list = result.items
        for i in list.indices {
            if let m = cache[list[i].id] { list[i].apply(meta: m) }
        }
        setItems(list)
        isLoading = false
        startIndexing()
    }

    nonisolated static func fetchAll(hideScreenshots: Bool) -> FetchResult {
        let opts = PHFetchOptions()
        opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let res = PHAsset.fetchAssets(with: .image, options: opts)
        var items: [PhotoItem] = []
        var assets: [String: PHAsset] = [:]
        items.reserveCapacity(res.count)
        assets.reserveCapacity(res.count)
        res.enumerateObjects { asset, _, _ in
            if hideScreenshots && asset.mediaSubtypes.contains(.photoScreenshot) { return }
            var lat: Double? = nil
            var lon: Double? = nil
            if let c = asset.location?.coordinate, CLLocationCoordinate2DIsValid(c), !(c.latitude == 0 && c.longitude == 0) {
                lat = c.latitude
                lon = c.longitude
            }
            let id = asset.localIdentifier
            items.append(PhotoItem(id: id, latitude: lat, longitude: lon, date: asset.creationDate,
                                   isFavorite: asset.isFavorite, pixelWidth: asset.pixelWidth, pixelHeight: asset.pixelHeight))
            assets[id] = asset
        }
        return FetchResult(items: items, assets: assets)
    }

    private func setItems(_ list: [PhotoItem]) {
        items = list
        rebuildIndex()
        recomputeGear()
        applyFilter()
    }

    private func rebuildIndex() {
        var map: [String: Int] = [:]
        map.reserveCapacity(items.count)
        for (i, p) in items.enumerated() { map[p.id] = i }
        indexByID = map
    }

    private func applyFilter() {
        let match = filter.matcher()
        filtered = filter.isActive ? items.filter(match) : items
        filteredVersion += 1
    }

    private func recomputeGear() {
        var cams: [String: GearStat] = [:]
        var lens: [String: GearStat] = [:]
        var indexed = 0
        for p in items {
            if p.meta != nil { indexed += 1 }
            if let c = p.camera {
                cams[c, default: GearStat(kind: .camera, name: c, sample: p)].add(p)
            }
            if let l = p.lens {
                lens[l, default: GearStat(kind: .lens, name: l, sample: p)].add(p)
            }
        }
        cameras = cams.values.sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
        lenses = lens.values.sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
        indexedCount = indexed
    }

    // MARK: Metadata indexing

    func startIndexing() {
        indexTask?.cancel()
        let refs: [AssetRef] = items.compactMap { p in
            guard p.meta == nil, !unavailable.contains(p.id), let a = AssetRegistry.shared.asset(p.id) else { return nil }
            return AssetRef(asset: a)
        }
        guard !refs.isEmpty else {
            indexing.finish()
            return
        }
        let allowNetwork = UserDefaults.standard.bool(forKey: Prefs.allowICloud)
        indexing.begin(total: refs.count)
        indexTask = Task {
            var pending: [String: PhotoMeta] = [:]
            var missing: [String] = []
            var done = 0
            var lastFlush = Date()
            await withTaskGroup(of: (String, PhotoMeta?).self) { group in
                var iterator = refs.makeIterator()
                for _ in 0..<3 {
                    guard let ref = iterator.next() else { break }
                    group.addTask {
                        (ref.asset.localIdentifier, await MetadataReader.read(ref.asset, allowNetwork: allowNetwork))
                    }
                }
                while let result = await group.next() {
                    if Task.isCancelled {
                        group.cancelAll()
                        break
                    }
                    done += 1
                    if let meta = result.1 {
                        pending[result.0] = meta
                    } else {
                        missing.append(result.0)
                    }
                    if let ref = iterator.next() {
                        group.addTask {
                            (ref.asset.localIdentifier, await MetadataReader.read(ref.asset, allowNetwork: allowNetwork))
                        }
                    }
                    if done % 20 == 0 { self.indexing.progress(done) }
                    if pending.count >= 300 || (!pending.isEmpty && Date().timeIntervalSince(lastFlush) > 4) {
                        self.applyMeta(pending)
                        pending = [:]
                        lastFlush = Date()
                    }
                }
            }
            self.unavailable.formUnion(missing)
            if !pending.isEmpty { self.applyMeta(pending) }
            if !Task.isCancelled { self.indexing.finish() }
        }
    }

    private func applyMeta(_ batch: [String: PhotoMeta]) {
        cache.merge(batch)
        var list = items
        for (id, m) in batch {
            if let i = indexByID[id], i < list.count { list[i].apply(meta: m) }
        }
        items = list
        recomputeGear()
        applyFilter()
    }

    /// Retry photos whose originals were not on the device (e.g. after enabling iCloud download).
    func retryUnavailable() {
        unavailable.removeAll()
        startIndexing()
    }

    /// Forget all cached metadata and read everything again.
    func rescan() {
        indexTask?.cancel()
        cache.clear()
        unavailable.removeAll()
        Task { await reload() }
    }

    // MARK: Editing

    private func updateItem(_ id: String, _ change: (inout PhotoItem) -> Void) {
        guard let i = indexByID[id], i < items.count else { return }
        change(&items[i])
        applyFilter()
    }

    func toggleFavorite(_ id: String) {
        guard let asset = AssetRegistry.shared.asset(id) else { return }
        let newValue = !(item(id)?.isFavorite ?? asset.isFavorite)
        updateItem(id) { $0.isFavorite = newValue }
        PHPhotoLibrary.shared().performChanges({
            let req = PHAssetChangeRequest(for: asset)
            req.isFavorite = newValue
        }, completionHandler: { ok, _ in
            if !ok {
                Task { @MainActor in self.updateItem(id) { $0.isFavorite = !newValue } }
            }
        })
    }

    func delete(_ id: String) async -> Bool {
        guard let asset = AssetRegistry.shared.asset(id) else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets([asset] as NSArray)
            }
        } catch {
            return false
        }
        if let i = indexByID[id], i < items.count {
            var list = items
            list.remove(at: i)
            AssetRegistry.shared.remove(id)
            setItems(list)
        }
        return true
    }

    fileprivate func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if Task.isCancelled { return }
            await self.reload()
        }
    }
}

extension PhotoStore: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in self.scheduleReload() }
    }
}
