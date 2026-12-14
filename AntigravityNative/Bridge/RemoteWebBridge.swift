import Foundation
import WebKit
import SwiftUI

/// Headless-first WKWebView bridge to Google Antigravity Remote Control (`antigravity.google.com`).
/// Maintains persistent Google cookies in `WKWebsiteDataStore.default()`, keeps the official
/// WebRTC Mesh connection alive, and publishes diffed `RemoteBridgeSnapshot` updates to native SwiftUI.
@MainActor
final class RemoteBridgeStore: NSObject, ObservableObject {
    static let portalURL = URL(string: "https://antigravity.google.com/")!
    private static let mobileUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"

    @Published private(set) var authState: RemoteAuthState = .loading
    @Published private(set) var snapshot: RemoteBridgeSnapshot = .empty
    @Published var isShowingSignInSheet: Bool = false
    @Published var isShowingLiveWebSheet: Bool = false
    @Published var statusError: String?

    let webView: WKWebView
    private var hasLoadedInitialURL = false

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true

        let contentController = WKUserContentController()
        let script = WKUserScript(
            source: RemoteBridgeScript.source,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
        contentController.addUserScript(script)
        config.userContentController = contentController

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: config)
        wv.customUserAgent = Self.mobileUserAgent
        wv.allowsBackForwardNavigationGestures = true
        self.webView = wv

        super.init()

        contentController.add(WeakScriptMessageHandler(delegate: self), name: RemoteBridgeScript.messageHandlerName)
        wv.navigationDelegate = self
    }

    func startIfNeeded() {
        guard !hasLoadedInitialURL else { return }
        hasLoadedInitialURL = true
        authState = .loading
        webView.load(URLRequest(url: Self.portalURL))
    }

    func reload() {
        statusError = nil
        evalInAppFrame("window.__agyBridge && window.__agyBridge.reloadApp()")
        if authState != .connected {
            webView.load(URLRequest(url: Self.portalURL))
        }
    }

    func openConversation(_ conversation: RemoteConversation) {
        let escaped = Self.jsStringLiteral(conversation.href)
        evalInAppFrame("window.__agyBridge && window.__agyBridge.openConversation(\(escaped))")
    }

    func navigateHome() {
        evalInAppFrame("window.__agyBridge && window.__agyBridge.goHome()")
    }

    func startNewConversation(in project: RemoteProject?) {
        let escaped = Self.jsStringLiteral(project?.newChatHref ?? "")
        evalInAppFrame("window.__agyBridge && window.__agyBridge.newConversation(\(escaped))")
    }

    func sendMessage(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let escaped = Self.jsStringLiteral(trimmed)
        evalInAppFrame("window.__agyBridge && window.__agyBridge.sendMessage(\(escaped))")
    }

    func triggerLiveAction(_ action: RemoteActionButton) {
        let escaped = Self.jsStringLiteral(action.id)
        evalInAppFrame("window.__agyBridge && window.__agyBridge.triggerLiveAction(\(escaped))")
    }

    func signOutAndResetSession() {
        let dataTypes = WKWebsiteDataStore.allWebsiteDataTypes()
        WKWebsiteDataStore.default().removeData(ofTypes: dataTypes, modifiedSince: .distantPast) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.snapshot = .empty
                self.authState = .signedOut
                self.isShowingSignInSheet = true
                self.webView.load(URLRequest(url: Self.portalURL))
            }
        }
    }

    private func evalInAppFrame(_ js: String) {
        // Evaluate across frames: WKWebView's callAsyncJavaScript / evaluateJavaScript targets main frame,
        // so we dispatch to contentWindow or let the iframe script handle it via WKContentWorld on iOS 17+.
        webView.evaluateJavaScript(js, in: nil, in: .page) { _, _ in }
        // Also forward via postMessage-safe lookup if needed, or find all frames via WKFrameInfo when received
        if let appFrame = lastAppFrameInfo {
            webView.evaluateJavaScript(js, in: appFrame, in: .page) { _, _ in }
        }
    }

    private var lastAppFrameInfo: WKFrameInfo?

    private static func jsStringLiteral(_ string: String) -> String {
        guard let data = try? JSONEncoder().encode(string),
              let encoded = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return encoded
    }
}

extension RemoteBridgeStore: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let host = webView.url?.host?.lowercased() else { return }
        if host.contains("accounts.google.com") {
            authState = .signedOut
            isShowingSignInSheet = true
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }
        statusError = error.localizedDescription
    }
}

extension RemoteBridgeStore: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == RemoteBridgeScript.messageHandlerName,
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else {
            return
        }

        switch type {
        case "authState":
            let state = body["state"] as? String ?? "loading"
            switch state {
            case "signedOut":
                authState = .signedOut
                isShowingSignInSheet = true
            case "connected":
                if authState != .connected {
                    authState = .connecting
                }
                if isShowingSignInSheet {
                    isShowingSignInSheet = false
                }
            default:
                if authState != .connected {
                    authState = .loading
                }
            }

        case "snapshot":
            lastAppFrameInfo = message.frameInfo
            guard let snapObj = body["snapshot"],
                  JSONSerialization.isValidJSONObject(snapObj),
                  let data = try? JSONSerialization.data(withJSONObject: snapObj),
                  let decoded = try? JSONDecoder().decode(RemoteBridgeSnapshot.self, from: data) else {
                return
            }
            if snapshot != decoded {
                snapshot = decoded
            }
            authState = .connected
            if isShowingSignInSheet {
                isShowingSignInSheet = false
            }

        default:
            break
        }
    }
}

/// Prevents retain cycle between `WKUserContentController` and `RemoteBridgeStore`.
private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}
