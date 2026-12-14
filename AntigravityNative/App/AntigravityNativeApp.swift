import SwiftUI

@main
struct AntigravityNativeApp: App {
    @StateObject private var store = RemoteBridgeStore()
    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw = AppearanceMode.system.rawValue

    private var appearanceMode: AppearanceMode {
        AppearanceMode(rawValue: appearanceRaw) ?? .system
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                // Keep the headless WKWebView attached behind native SwiftUI so WebRTC Mesh stays live.
                HeadlessWebViewAnchor(
                    webView: store.webView,
                    isSheetActive: store.isShowingSignInSheet || store.isShowingLiveWebSheet
                )
                .frame(width: 1, height: 1)
                .opacity(0.001)
                .allowsHitTesting(false)

                HomeView(store: store)
            }
            .preferredColorScheme(appearanceMode.preferredColorScheme)
            .onAppear {
                store.startIfNeeded()
            }
            .sheet(isPresented: $store.isShowingSignInSheet) {
                WebPortalSheet(store: store, title: "Sign In to Antigravity")
            }
            .sheet(isPresented: $store.isShowingLiveWebSheet) {
                WebPortalSheet(store: store, title: "Antigravity Web Portal")
            }
        }
    }
}
