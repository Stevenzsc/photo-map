import SwiftUI
import MapKit

struct PhotoPagerView: View {
    let route: PagerRoute
    @EnvironmentObject var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    @State private var current: String?
    @State private var shareImage: UIImage?
    @State private var confirmDelete = false

    init(route: PagerRoute) {
        self.route = route
        _current = State(initialValue: route.start)
    }

    private var currentID: String { current ?? route.start }

    var body: some View {
        let item = store.item(currentID)
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(route.ids, id: \.self) { id in
                        PhotoPage(id: id)
                            .containerRelativeFrame(.horizontal)
                            .id(id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollPosition(id: $current)
            .onAppear { proxy.scrollTo(route.start) }
        }
        .navigationTitle(item?.date.map(Fmt.day) ?? L("照片"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let shareImage {
                    ShareLink(item: Image(uiImage: shareImage), preview: SharePreview("照片", image: Image(uiImage: shareImage))) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                Button {
                    store.toggleFavorite(currentID)
                } label: {
                    Image(systemName: item?.isFavorite == true ? "heart.fill" : "heart")
                        .foregroundStyle(item?.isFavorite == true ? Color.pink : Color.accentColor)
                }
                Menu {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("删除照片", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog("删除这张照片？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                let id = currentID
                Task { @MainActor in
                    if await store.delete(id), route.ids.count == 1 { dismiss() }
                }
            }
        } message: {
            Text("照片会移到“最近删除”。")
        }
        .task(id: currentID) {
            shareImage = nil
            shareImage = await ImageLoader.load(id: currentID, maxPixel: 2400)
        }
    }
}

struct PhotoPage: View {
    let id: String
    @EnvironmentObject var store: PhotoStore
    @State private var image: UIImage?
    @State private var place: String?
    @State private var showViewer = false

    var body: some View {
        let item = store.item(id)
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 16) {
                ZStack {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 380)
                .background(Color(.secondarySystemBackground))
                .contentShape(Rectangle())
                .onTapGesture { if image != nil { showViewer = true } }

                if let item {
                    PhotoInfoView(item: item, place: place)
                        .padding(.horizontal)
                } else {
                    Text("这张照片已不在图库中。").foregroundStyle(.secondary).padding()
                }
            }
            .padding(.bottom, 24)
        }
        .task(id: id) {
            image = await ImageLoader.load(id: id, maxPixel: 1600)
            place = await Geo.place(for: item?.coordinate)
        }
        .fullScreenCover(isPresented: $showViewer) {
            ZoomViewer(id: id, placeholder: image)
        }
    }
}

struct PhotoInfoView: View {
    let item: PhotoItem
    let place: String?
    @EnvironmentObject var store: PhotoStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.date.map(Fmt.full) ?? L("未知拍摄时间")).font(.headline)
                if let place {
                    Label(place, systemImage: "mappin.and.ellipse")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if item.coordinate == nil {
                    Label("没有位置信息", systemImage: "location.slash")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if let meta = item.meta, meta.hasExposure {
                ExposureRow(meta: meta)
            }

            if let camera = item.camera {
                let stat = store.stat(.camera, camera)
                GearCard(title: L("相机"), name: camera, subtitle: stat.map { L("%@ · 共 %@ 张", $0.cameraKind.label, Fmt.count($0.count)) },
                         route: GearRoute(kind: .camera, name: camera)) {
                    if let stat {
                        GearPhotoView(stat: stat)
                    } else {
                        CameraIcon(kind: GearNaming.cameraKind(brand: item.cameraBrand, name: camera), brand: item.cameraBrand)
                    }
                }
            }
            if let lens = item.lens {
                let stat = store.stat(.lens, lens)
                GearCard(title: L("镜头"), name: lens, subtitle: stat.map { L("%@ · 共 %@ 张", $0.lensKind.label, Fmt.count($0.count)) },
                         route: GearRoute(kind: .lens, name: lens)) {
                    if let stat {
                        GearPhotoView(stat: stat)
                    } else {
                        LensIcon(kind: .unknown, brand: item.lensBrand, focal: nil)
                    }
                }
            }
            if item.meta == nil {
                Label("还没读到这张照片的相机信息。原图可能存在 iCloud 里，可以在“设置”里允许从 iCloud 下载。", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if item.camera == nil {
                Label("这张照片没有记录相机和镜头信息。", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let c = item.coordinate {
                Map(initialPosition: .region(MKCoordinateRegion(center: c, latitudinalMeters: 1500, longitudinalMeters: 1500)),
                    interactionModes: []) {
                    Marker("", coordinate: c)
                }
                .frame(height: 160)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            Text(L("%@ × %@ 像素", String(item.pixelWidth), String(item.pixelHeight)))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct ExposureRow: View {
    let meta: PhotoMeta

    var body: some View {
        HStack(spacing: 8) {
            if let f = meta.focalLength {
                cell(L("焦距"), "\(Fmt.number(f))mm", meta.focal35.map { L("等效 %@mm", Fmt.number($0)) })
            }
            if let a = meta.fNumber {
                cell(L("光圈"), "f/\(Fmt.number(a))", nil)
            }
            if let t = meta.exposureTime {
                cell(L("快门"), Fmt.shutter(t), nil)
            }
            if let iso = meta.iso {
                cell("ISO", "\(iso)", nil)
            }
        }
    }

    private func cell(_ title: String, _ value: String, _ extra: String?) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            if let extra {
                Text(extra).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct GearCard<Icon: View>: View {
    let title: String
    let name: String
    let subtitle: String?
    let route: GearRoute
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 12) {
                icon()
                    .frame(width: 96, height: 64)
                    .padding(4)
                    .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.caption).foregroundStyle(.secondary)
                    Text(name).font(.headline).foregroundStyle(.primary).lineLimit(2)
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

struct ZoomViewer: View {
    let id: String
    let placeholder: UIImage?
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let shown = image ?? placeholder {
                ZoomableImage(image: shown)
                    .ignoresSafeArea()
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
            }
            .padding()
        }
        .task {
            image = await ImageLoader.load(id: id, maxPixel: 4096)
        }
    }
}

struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIScrollView {
        let sv = UIScrollView()
        sv.delegate = context.coordinator
        sv.minimumZoomScale = 1
        sv.maximumZoomScale = 6
        sv.showsVerticalScrollIndicator = false
        sv.showsHorizontalScrollIndicator = false
        sv.backgroundColor = .black
        let iv = UIImageView(image: image)
        iv.contentMode = .scaleAspectFit
        iv.translatesAutoresizingMaskIntoConstraints = false
        sv.addSubview(iv)
        NSLayoutConstraint.activate([
            iv.widthAnchor.constraint(equalTo: sv.frameLayoutGuide.widthAnchor),
            iv.heightAnchor.constraint(equalTo: sv.frameLayoutGuide.heightAnchor),
            iv.leadingAnchor.constraint(equalTo: sv.contentLayoutGuide.leadingAnchor),
            iv.trailingAnchor.constraint(equalTo: sv.contentLayoutGuide.trailingAnchor),
            iv.topAnchor.constraint(equalTo: sv.contentLayoutGuide.topAnchor),
            iv.bottomAnchor.constraint(equalTo: sv.contentLayoutGuide.bottomAnchor),
        ])
        context.coordinator.imageView = iv
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTap(_:)))
        tap.numberOfTapsRequired = 2
        sv.addGestureRecognizer(tap)
        return sv
    }

    func updateUIView(_ sv: UIScrollView, context: Context) {
        context.coordinator.imageView?.image = image
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            guard let sv = g.view as? UIScrollView else { return }
            if sv.zoomScale > 1.01 {
                sv.setZoomScale(1, animated: true)
            } else {
                let p = g.location(in: imageView)
                let size = CGSize(width: sv.bounds.width / 3, height: sv.bounds.height / 3)
                sv.zoom(to: CGRect(x: p.x - size.width / 2, y: p.y - size.height / 2, width: size.width, height: size.height), animated: true)
            }
        }
    }
}
