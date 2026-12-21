import SwiftUI
import Photos

struct AssetThumbnail: View {
    let id: String
    var pointSize: CGFloat = 130
    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID?

    var body: some View {
        Color(.secondarySystemBackground)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .onAppear { load() }
            .onDisappear {
                ThumbnailLoader.shared.cancel(requestID)
                requestID = nil
            }
    }

    private func load() {
        guard image == nil else { return }
        requestID = ThumbnailLoader.shared.request(id: id, pointSize: CGSize(width: pointSize, height: pointSize)) { img in
            if let img { image = img }
        }
    }
}

struct GridCell: View {
    let item: PhotoItem

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { AssetThumbnail(id: item.id) }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                if item.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.caption2)
                        .foregroundStyle(.white)
                        .shadow(radius: 2)
                        .padding(4)
                }
            }
            .contentShape(Rectangle())
    }
}

struct PhotoGrid: View {
    let items: [PhotoItem]
    var allIDs: [String]? = nil
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        let ids = allIDs ?? items.map(\.id)
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(items) { item in
                NavigationLink(value: PagerRoute(ids: ids, start: item.id)) {
                    GridCell(item: item)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct FilterChips: View {
    @EnvironmentObject var store: PhotoStore

    var body: some View {
        if store.filter.isActive {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if let c = store.filter.camera {
                        chip("camera", c) { store.filter.camera = nil }
                    }
                    if let l = store.filter.lens {
                        chip("camera.aperture", l) { store.filter.lens = nil }
                    }
                    if store.filter.favoritesOnly {
                        chip("heart.fill", L("收藏")) { store.filter.favoritesOnly = false }
                    }
                    if store.filter.startDate != nil || store.filter.endDate != nil {
                        chip("calendar", dateText) {
                            store.filter.startDate = nil
                            store.filter.endDate = nil
                        }
                    }
                }
            }
        }
    }

    private var dateText: String {
        let a = store.filter.startDate.map(Fmt.day) ?? L("最早")
        let b = store.filter.endDate.map(Fmt.day) ?? L("现在")
        return "\(a) - \(b)"
    }

    private func chip(_ icon: String, _ text: String, clear: @escaping () -> Void) -> some View {
        Button(action: clear) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text(text).lineLimit(1)
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct IndexingBanner: View {
    @EnvironmentObject var indexing: IndexingStatus

    var body: some View {
        if indexing.isRunning && indexing.total > 0 {
            HStack(spacing: 8) {
                ProgressView(value: Double(indexing.done), total: Double(max(indexing.total, 1)))
                    .frame(width: 60)
                Text(L("正在读取器材信息 %@/%@", String(indexing.done), String(indexing.total)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}
