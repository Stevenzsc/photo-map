import SwiftUI
import Charts

struct GearScreen: View {
    @EnvironmentObject var store: PhotoStore
    @State private var kind: GearStat.Kind = .camera
    @State private var query = ""

    private var list: [GearStat] {
        let all = kind == .camera ? store.cameras : store.lenses
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("类型", selection: $kind) {
                        Text(L("相机 %@", String(store.cameras.count))).tag(GearStat.Kind.camera)
                        Text(L("镜头 %@", String(store.lenses.count))).tag(GearStat.Kind.lens)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    IndexingBanner()
                    NavigationLink {
                        StatsView()
                    } label: {
                        Label("拍摄统计", systemImage: "chart.bar.xaxis")
                    }
                }
                Section {
                    if list.isEmpty {
                        Text(store.indexedCount == 0 ? L("正在读取照片的相机和镜头信息…") : L("没有找到器材"))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(list) { stat in
                        NavigationLink(value: GearRoute(kind: stat.kind, name: stat.name)) {
                            GearRow(stat: stat)
                        }
                    }
                } header: {
                    Text(kind == .camera ? L("按使用次数排序的相机") : L("按使用次数排序的镜头"))
                }
            }
            .searchable(text: $query, prompt: kind == .camera ? L("搜索相机") : L("搜索镜头"))
            .navigationTitle("器材")
            .appDestinations()
        }
    }
}

struct GearRow: View {
    let stat: GearStat

    var body: some View {
        HStack(spacing: 12) {
            GearPhotoView(stat: stat)
                .frame(width: 66, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(stat.name).font(.body.weight(.medium)).lineLimit(2)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text(Fmt.count(stat.count))
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var subtitle: String {
        let type = stat.kind == .camera ? stat.cameraKind.label : stat.lensKind.label
        if let last = stat.lastDate { return L("%@ · 最近 %@", type, Fmt.day(last)) }
        return type
    }
}

struct GearDetailView: View {
    let route: GearRoute
    @EnvironmentObject var store: PhotoStore
    @State private var items: [PhotoItem] = []
    @State private var partners: [(String, Int)] = []
    @State private var focals: [(String, Int)] = []

    var body: some View {
        let stat = store.stat(route.kind, route.name)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 10) {
                    Group {
                        if let stat {
                            GearPhotoView(stat: stat)
                        } else if route.kind == .camera {
                            CameraIcon(kind: .unknown, brand: nil)
                        } else {
                            LensIcon(kind: .unknown, brand: nil, focal: nil)
                        }
                    }
                    .frame(width: 210, height: 140)
                    .padding(12)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))

                    if let stat {
                        GearPhotoCredit(stat: stat)
                    }

                    Text(route.name).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                    if let stat {
                        Text(route.kind == .camera ? stat.cameraKind.label : stat.lensKind.label)
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)

                if let stat {
                    HStack(spacing: 8) {
                        statCell(L("照片"), Fmt.count(stat.count))
                        statCell(L("首次使用"), stat.firstDate.map(Fmt.month) ?? "-")
                        statCell(L("最近使用"), stat.lastDate.map(Fmt.month) ?? "-")
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        applyFilter()
                        store.selectedTab = .map
                    } label: {
                        Label("在地图上查看", systemImage: "map").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button {
                        applyFilter()
                        store.selectedTab = .photos
                    } label: {
                        Label("在照片中筛选", systemImage: "line.3.horizontal.decrease").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                if !partners.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(route.kind == .camera ? L("常搭配的镜头") : L("用过这支镜头的相机")).font(.headline)
                        ForEach(partners, id: \.0) { pair in
                            NavigationLink(value: GearRoute(kind: route.kind == .camera ? .lens : .camera, name: pair.0)) {
                                HStack {
                                    Text(pair.0).lineLimit(1)
                                    Spacer()
                                    Text(L("%@ 张", Fmt.count(pair.1))).foregroundStyle(.secondary).monospacedDigit()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                            Divider()
                        }
                    }
                }

                if focals.count > 1 {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("常用焦距").font(.headline)
                        Chart(focals, id: \.0) { pair in
                            BarMark(x: .value("焦距", pair.0), y: .value("张数", pair.1))
                                .foregroundStyle(Color.accentColor.gradient)
                        }
                        .frame(height: 150)
                    }
                }

                Text("全部照片").font(.headline)
            }
            .padding()

            PhotoGrid(items: items)
        }
        .navigationTitle(route.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let stat {
                ToolbarItem(placement: .topBarTrailing) { GearPhotoMenu(stat: stat) }
            }
        }
        .task(id: store.filteredVersion) { compute() }
    }

    private func applyFilter() {
        var f = store.filter
        if route.kind == .camera {
            f.camera = route.name
            f.lens = nil
        } else {
            f.lens = route.name
            f.camera = nil
        }
        store.filter = f
    }

    private func compute() {
        let matches = store.items.filter { route.kind == .camera ? $0.camera == route.name : $0.lens == route.name }
        items = matches
        var counts: [String: Int] = [:]
        var focalCounts: [Int: Int] = [:]
        for p in matches {
            if let other = route.kind == .camera ? p.lens : p.camera { counts[other, default: 0] += 1 }
            if let f = p.meta?.focalLength { focalCounts[Int(f.rounded()), default: 0] += 1 }
        }
        partners = counts.sorted { $0.value > $1.value }.prefix(6).map { ($0.key, $0.value) }
        focals = focalCounts.sorted { $0.value > $1.value }.prefix(8)
            .sorted { $0.key < $1.key }
            .map { ("\($0.key)mm", $0.value) }
    }

    private func statCell(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct StatsView: View {
    @EnvironmentObject var store: PhotoStore

    private struct Bucket: Identifiable {
        let id: String
        let count: Int
    }

    private var focalBuckets: [Bucket] {
        let edges: [(String, Double)] = [("≤16", 16), ("17-24", 24), ("25-35", 35), ("36-50", 50), ("51-85", 85), ("86-135", 135), ("136-200", 200), (">200", .infinity)]
        var counts = Array(repeating: 0, count: edges.count)
        for p in store.items {
            guard let m = p.meta, let f = m.focal35 ?? m.focalLength else { continue }
            if let i = edges.firstIndex(where: { f <= $0.1 }) { counts[i] += 1 }
        }
        return edges.enumerated().map { Bucket(id: $0.element.0, count: counts[$0.offset]) }
    }

    private var monthly: [(Date, Int)] {
        let cal = Calendar.current
        guard let start = cal.date(byAdding: .month, value: -23, to: cal.startOfMonth(Date())) else { return [] }
        var counts: [Date: Int] = [:]
        for p in store.items {
            guard let d = p.date, d >= start else { continue }
            counts[cal.startOfMonth(d), default: 0] += 1
        }
        return (0..<24).compactMap { (i: Int) -> (Date, Int)? in
            guard let m = cal.date(byAdding: .month, value: i, to: start) else { return nil }
            return (m, counts[m] ?? 0)
        }
    }

    var body: some View {
        let withLocation = store.items.filter { $0.coordinate != nil }.count
        List {
            Section("概览") {
                LabeledContent("照片总数", value: Fmt.count(store.items.count))
                LabeledContent("有拍摄地点", value: Fmt.count(withLocation))
                LabeledContent("已读取器材信息", value: Fmt.count(store.indexedCount))
                LabeledContent("相机", value: L("%@ 台", String(store.cameras.count)))
                LabeledContent("镜头", value: L("%@ 支", String(store.lenses.count)))
            }
            Section("等效焦距分布") {
                Chart(focalBuckets) { b in
                    BarMark(x: .value("焦距", b.id), y: .value("张数", b.count))
                        .foregroundStyle(Color.accentColor.gradient)
                }
                .frame(height: 180)
                .padding(.vertical, 6)
            }
            Section("近两年每月拍摄") {
                Chart(monthly, id: \.0) { pair in
                    BarMark(x: .value("月份", pair.0, unit: .month), y: .value("张数", pair.1))
                        .foregroundStyle(Color.orange.gradient)
                }
                .frame(height: 180)
                .padding(.vertical, 6)
            }
            Section("最常用的相机") {
                Chart(Array(store.cameras.prefix(6))) { s in
                    BarMark(x: .value("张数", s.count), y: .value("相机", s.name))
                        .foregroundStyle(Color.purple.gradient)
                }
                .frame(height: CGFloat(max(1, min(6, store.cameras.count))) * 36 + 20)
                .padding(.vertical, 6)
            }
        }
        .navigationTitle("拍摄统计")
    }
}

extension Calendar {
    func startOfMonth(_ d: Date) -> Date {
        date(from: dateComponents([.year, .month], from: d)) ?? d
    }
}
