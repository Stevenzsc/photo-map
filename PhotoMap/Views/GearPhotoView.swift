import SwiftUI
import PhotosUI

/// Real photo of the gear when one is available, otherwise the drawn icon.
struct GearPhotoView: View {
    let stat: GearStat
    @ObservedObject private var images = GearImageStore.shared

    var body: some View {
        Group {
            if images.records[stat.id]?.file != nil, let img = images.image(for: stat.id) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
            } else {
                stat.icon
            }
        }
        .onAppear { images.ensure(stat) }
    }
}

/// Credit line for a downloaded picture.
struct GearPhotoCredit: View {
    let stat: GearStat
    @ObservedObject private var images = GearImageStore.shared

    var body: some View {
        if let rec = images.records[stat.id], rec.file != nil {
            switch rec.source {
            case .wikimedia:
                let parts = [rec.author, rec.license].compactMap { $0 }.filter { !$0.isEmpty }
                let text = L("图片来自维基共享资源") + (parts.isEmpty ? "" : " · " + parts.joined(separator: " · "))
                if let page = rec.pageURL, let url = URL(string: page) {
                    Link(destination: url) {
                        Text(text).font(.caption2).multilineTextAlignment(.center).lineLimit(3)
                    }
                } else {
                    Text(text).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            case .custom:
                Text(L("你选择的照片")).font(.caption2).foregroundStyle(.secondary)
            default:
                EmptyView()
            }
        }
    }
}

/// Menu to replace, refresh or remove the gear picture.
struct GearPhotoMenu: View {
    let stat: GearStat
    @State private var pick: PhotosPickerItem?
    @State private var working = false

    var body: some View {
        Menu {
            PhotosPicker(selection: $pick, matching: .images) {
                Label(L("从照片中选择图片"), systemImage: "photo")
            }
            Button {
                GearImageStore.shared.retry(stat)
            } label: {
                Label(L("重新联网查找照片"), systemImage: "arrow.clockwise")
            }
            Button {
                GearImageStore.shared.useIcon(stat)
            } label: {
                Label(L("改用示意图"), systemImage: "camera")
            }
        } label: {
            if working {
                ProgressView()
            } else {
                Image(systemName: "photo.badge.plus")
            }
        }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            working = true
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self) {
                    _ = await GearImageStore.shared.setCustom(stat, data: data)
                }
                working = false
                pick = nil
            }
        }
    }
}
