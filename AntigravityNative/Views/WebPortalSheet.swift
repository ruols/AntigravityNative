import SwiftUI
import WebKit

/// Keeps the headless `WKWebView` attached to the window hierarchy when no modal web sheet
/// is active so iOS WebKit maintains the official WebRTC Mesh connection and DOM observer.
struct HeadlessWebViewAnchor: UIViewRepresentable {
    let webView: WKWebView
    let isSheetActive: Bool

    func makeUIView(context: Context) -> UIView {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        host.isUserInteractionEnabled = false
        host.backgroundColor = .clear
        attachIfNeeded(to: host)
        return host
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if !isSheetActive {
            attachIfNeeded(to: uiView)
        }
    }

    private func attachIfNeeded(to host: UIView) {
        guard webView.superview !== host else { return }
        webView.removeFromSuperview()
        webView.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(webView)
    }
}

/// Interactive `WKWebView` container presented inside a native `.sheet` for Google Sign-In
/// or optional direct access to the official web interface.
struct LiveWebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView {
        let container = UIView(frame: .zero)
        container.backgroundColor = .systemBackground
        attach(to: container)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        attach(to: uiView)
    }

    private func attach(to container: UIView) {
        guard webView.superview !== container else { return }
        webView.removeFromSuperview()
        webView.frame = container.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(webView)
    }
}

struct WebPortalSheet: View {
    @ObservedObject var store: RemoteBridgeStore
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LiveWebViewContainer(webView: store.webView)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            store.webView.reload()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("Reload")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
        }
    }
}
