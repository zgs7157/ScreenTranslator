import SwiftUI

struct RootView: View {
    @StateObject private var pipeline = LivePipeline.shared
    @State private var tab = 0
    @AppStorage("uiLang") private var uiLang = "auto"

    var body: some View {
        TabView(selection: $tab) {
            LiveView()
                .tabItem { Label(L.t("实时", "Live", uiLang), systemImage: "dot.radiowaves.left.and.right") }
                .tag(0)
            TextTranslateView()
                .tabItem { Label(L.t("文本", "Text", uiLang), systemImage: "character.bubble") }
                .tag(1)
            PhotoTranslateView()
                .tabItem { Label(L.t("拍照", "Photo", uiLang), systemImage: "camera.viewfinder") }
                .tag(2)
            SettingsView()
                .tabItem { Label(L.t("设置", "Settings", uiLang), systemImage: "gearshape") }
                .tag(3)
        }
        .background(AppleHostBox())
        .onOpenURL { url in
            guard url.scheme?.lowercased() == "screentranslator" else { return }
            tab = 0
            pipeline.startAll(triggerBroadcast: true)
        }
    }
}

/// iOS 18+ 的设备端翻译宿主（挂在后台，提供 TranslationSession）
struct AppleHostBox: View {
    var body: some View {
        if #available(iOS 18.0, *) {
            AppleTranslationHost()
        } else {
            EmptyView()
        }
    }
}