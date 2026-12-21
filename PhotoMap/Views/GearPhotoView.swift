import SwiftUI
import PhotosUI

/// Checked photo of the gear when there is one, otherwise the drawn icon.
struct GearPhotoView: View {
    let stat: GearStat
    @ObservedObject private var images = GearImageStore.shared

    var body: some View {
        switch images.picture(for: stat) {
        case .photo(let img, _):
            Image(uiImage: img)
                .resizable()
                .scaledToFit()
        case .drawing:
            stat.icon
        }
    }
}

/// Credit line for the picture shown.
struct GearPhotoCredit: View {
    let stat: GearStat
    @ObservedObject private var images = GearImageStore.shared

    var body: some View {
        switch images.picture(for: stat) {
        case .photo(_, let entry?):
            let parts = [entry.author, entry.license].compactMap { $0 }.filter { !$0.isEmpty }
            let text = L("图片来自维基共享资源") + (parts.isEmpty ? "" : " · " + parts.joined(separator: " · "))
            if let page = entry.page, let url = URL(string: page) {
                Link(destination: url) {
                    Text(text).font(.caption2).multilineTextAlignment(.center).lineLimit(3)
                }
            } else {
                Text(text).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        case .photo(_, nil):
            Text(L("你选择的照片")).font(.caption2).foregroundStyle(.secondary)
        case .drawing:
            EmptyView()
        }
    }
}

/// Menu to use your own picture, go back to the bundled one, or show the drawing.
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
                GearImageStore.shared.reset(stat)
            } label: {
                Label(L("恢复默认图片"), systemImage: "arrow.uturn.backward")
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

/// Credits for every bundled gear photo.
struct GearCreditsView: View {
    var body: some View {
        List {
            Section {
                Text(L("器材照片来自维基共享资源，按各自的许可使用。背景已去除，图片已缩小。"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(GearLibrary.entries, id: \.id) { e in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(e.brand) \(e.display)").font(.subheadline.weight(.medium))
                    Text([e.author, e.license].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let page = e.page, let url = URL(string: page) {
                        Link(e.title, destination: url).font(.caption)
                    }
                }
            }
        }
        .navigationTitle(L("图片来源"))
    }
}
