import SwiftUI

struct MonthSection: Identifiable {
    let id: String
    var items: [PhotoItem]

    static func build(_ items: [PhotoItem]) -> [MonthSection] {
        var out: [MonthSection] = []
        let cal = Calendar.current
        var lastKey: DateComponents?
        for p in items {
            let comps = p.date.map { cal.dateComponents([.year, .month], from: $0) }
            if out.isEmpty || comps != lastKey {
                let title = p.date.map(Fmt.month) ?? L("未知日期")
                out.append(MonthSection(id: "\(out.count)-\(title)", items: [p]))
                lastKey = comps
            } else {
                out[out.count - 1].items.append(p)
            }
        }
        return out
    }

    var title: String {
        String(id.split(separator: "-", maxSplits: 1).last ?? "")
    }
}

struct PhotosScreen: View {
    @EnvironmentObject var store: PhotoStore
    @State private var sections: [MonthSection] = []
    @State private var allIDs: [String] = []
    @State private var showFilter = false
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    FilterChips().padding(.horizontal)
                    IndexingBanner().padding(.horizontal)
                }
                if sections.isEmpty && !store.isLoading {
                    ContentUnavailableView("没有照片", systemImage: "photo.on.rectangle",
                                           description: Text(store.filter.isActive ? L("当前筛选条件下没有照片。") : L("照片图库里还没有照片。")))
                        .padding(.top, 60)
                }
                LazyVGrid(columns: columns, spacing: 2, pinnedViews: [.sectionHeaders]) {
                    ForEach(sections) { section in
                        Section {
                            ForEach(section.items) { item in
                                NavigationLink(value: PagerRoute(ids: allIDs, start: item.id)) {
                                    GridCell(item: item)
                                }
                                .buttonStyle(.plain)
                            }
                        } header: {
                            HStack {
                                Text(section.title).font(.headline)
                                Spacer()
                                Text(L("%@ 张", Fmt.count(section.items.count))).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal)
                            .padding(.vertical, 6)
                            .background(.bar)
                        }
                    }
                }
            }
            .navigationTitle("照片")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showFilter = true } label: {
                        Image(systemName: store.filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                }
            }
            .sheet(isPresented: $showFilter) { FilterSheet(filter: store.filter) }
            .task(id: store.filteredVersion) {
                sections = MonthSection.build(store.filtered)
                allIDs = store.filtered.map(\.id)
            }
            .appDestinations()
        }
    }
}

struct PhotoGridPage: View {
    let route: GridRoute
    @EnvironmentObject var store: PhotoStore

    var body: some View {
        let items = route.ids.compactMap { store.item($0) }
        ScrollView {
            PhotoGrid(items: items, allIDs: route.ids)
        }
        .navigationTitle(route.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
