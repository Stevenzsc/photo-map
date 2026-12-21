import SwiftUI

struct SettingsScreen: View {
    @EnvironmentObject var store: PhotoStore
    @EnvironmentObject var indexing: IndexingStatus
    @AppStorage(Prefs.hideScreenshots) private var hideScreenshots = true
    @AppStorage(Prefs.allowICloud) private var allowICloud = false
    @AppStorage(Prefs.heatRadius) private var heatRadius = 22.0
    @AppStorage(Prefs.mapStyle) private var mapStyle = 0
    @AppStorage(Prefs.autoGearPhotos) private var autoGearPhotos = true
    @State private var confirmRescan = false

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("地图") {
                    Picker("地图样式", selection: $mapStyle) {
                        Text("标准").tag(0)
                        Text("混合").tag(1)
                        Text("卫星").tag(2)
                    }
                    VStack(alignment: .leading) {
                        Text(L("热度点大小：%@", String(Int(heatRadius))))
                        Slider(value: $heatRadius, in: 10...40, step: 1)
                    }
                }
                Section {
                    Toggle("隐藏截屏", isOn: $hideScreenshots)
                    Toggle("从 iCloud 下载原图读取器材信息", isOn: $allowICloud)
                } header: {
                    Text("照片")
                } footer: {
                    Text("打开后，存在 iCloud 里的原图会被下载下来读取相机和镜头信息，可能会用掉一些流量。")
                }
                Section {
                    Toggle("自动下载器材照片", isOn: $autoGearPhotos)
                } header: {
                    Text("器材照片")
                } footer: {
                    Text("打开后，会把相机和镜头的型号发给维基百科和维基共享资源，查找可自由使用的器材照片，并在手机上自动去掉背景。也可以在器材详情页换成你自己的照片。")
                }
                Section("器材信息") {
                    LabeledContent("照片总数", value: Fmt.count(store.items.count))
                    LabeledContent("已读取", value: Fmt.count(store.indexedCount))
                    if indexing.isRunning {
                        ProgressView(value: Double(indexing.done), total: Double(max(indexing.total, 1))) {
                            Text(L("正在读取 %@/%@", String(indexing.done), String(indexing.total))).font(.caption)
                        }
                    }
                    Button("重新读取全部器材信息") { confirmRescan = true }
                }
                Section("关于") {
                    LabeledContent("版本", value: version)
                    Text("影踪只在你的手机上读取照片，不会上传任何照片。查找器材照片时只会发送器材型号。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .confirmationDialog("重新读取全部照片的相机和镜头信息？", isPresented: $confirmRescan, titleVisibility: .visible) {
                Button("重新读取") { store.rescan() }
            }
            .onChange(of: hideScreenshots) {
                Task { await store.reload() }
            }
            .onChange(of: allowICloud) { _, on in
                if on { store.retryUnavailable() }
            }
        }
    }
}
