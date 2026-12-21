import SwiftUI
import Photos

@main
struct PhotoMapApp: App {
    @StateObject private var store = PhotoStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(store.indexing)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: PhotoStore

    var body: some View {
        switch store.access {
        case .unknown:
            ProgressView("正在打开照片图库…")
                .task { await store.start() }
        case .denied:
            ContentUnavailableView {
                Label("需要照片访问权限", systemImage: "photo.badge.exclamationmark")
            } description: {
                Text("影踪需要读取照片的拍摄地点和相机信息。请在设置中允许访问照片。")
            } actions: {
                Button("打开设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        case .authorized, .limited:
            MainTabs()
        }
    }
}

struct MainTabs: View {
    @EnvironmentObject var store: PhotoStore

    var body: some View {
        TabView(selection: $store.selectedTab) {
            MapScreen()
                .tabItem { Label("地图", systemImage: "map") }
                .tag(AppTab.map)
            PhotosScreen()
                .tabItem { Label("照片", systemImage: "photo.on.rectangle") }
                .tag(AppTab.photos)
            GearScreen()
                .tabItem { Label("器材", systemImage: "camera") }
                .tag(AppTab.gear)
            SettingsScreen()
                .tabItem { Label("设置", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
    }
}

extension View {
    func appDestinations() -> some View {
        self
            .navigationDestination(for: PagerRoute.self) { PhotoPagerView(route: $0) }
            .navigationDestination(for: GridRoute.self) { PhotoGridPage(route: $0) }
            .navigationDestination(for: GearRoute.self) { GearDetailView(route: $0) }
    }
}
