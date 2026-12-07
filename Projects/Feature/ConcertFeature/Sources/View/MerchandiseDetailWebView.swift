//
//  MerchandiseDetailWebView.swift
//  ConcertFeature
//

#if DEBUG
import SwiftUI
import UIKit
import WebKit

import DIContainer
import LivithDesignSystem

// MARK: - MerchandiseDetailWebView

struct MerchandiseDetailWebView: View {
    let concertID: Int

    @Injected private var webConfig: SetlistWebConfig
    @Environment(\.dismiss) private var dismiss
    @State private var didFailToLoad = false

    var body: some View {
        VStack(spacing: 0) {
            LivithNavigationView(type: .back(title: "MD 상세보기", onBack: { dismiss() }))
                .padding(.horizontal, 16)

            if didFailToLoad {
                LivithEmptyView(text: "MD 상세를 불러오지 못했어요")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                MerchandiseWebContent(concertID: concertID, webConfig: webConfig, didFailToLoad: $didFailToLoad)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .background(Color.livithColor(.black100).ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - MerchandiseBridgeChannel

private enum MerchandiseBridgeChannel {
    static let request = "mdBridge"
    static let event = "mdEvents"
}

// MARK: - MerchandiseWebContent

private struct MerchandiseWebContent: UIViewRepresentable {
    let concertID: Int
    let webConfig: SetlistWebConfig
    @Binding var didFailToLoad: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(concertID: concertID, webConfig: webConfig, didFailToLoad: $didFailToLoad)
    }

    func makeUIView(context: Context) -> WKWebView {
        let coordinator = context.coordinator
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.addScriptMessageHandler(
            coordinator, contentWorld: .page, name: MerchandiseBridgeChannel.request
        )
        configuration.userContentController.add(coordinator, name: MerchandiseBridgeChannel.event)

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.scrollView.delegate = coordinator
        webView.navigationDelegate = coordinator
        webView.isOpaque = false
        webView.backgroundColor = UIColor(Color.livithColor(.black100))
        if let entry = coordinator.entry {
            webView.load(URLRequest(url: entry))
        } else {
            Task { @MainActor in
                didFailToLoad = true
            }
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.stop()
        webView.stopLoading()
        webView.navigationDelegate = nil
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: MerchandiseBridgeChannel.request, contentWorld: .page)
        controller.removeScriptMessageHandler(forName: MerchandiseBridgeChannel.event)
    }

    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate, WKNavigationDelegate, WKScriptMessageHandler, WKScriptMessageHandlerWithReply {
        let entry: URL?

        private let concertID: Int
        private let webConfig: SetlistWebConfig
        @Binding private var didFailToLoad: Bool
        private var isActive = true
        private var isReady = false

        init(concertID: Int, webConfig: SetlistWebConfig, didFailToLoad: Binding<Bool>) {
            self.concertID = concertID
            self.webConfig = webConfig
            self._didFailToLoad = didFailToLoad
            self.entry = webConfig.baseURL?.appendingPathComponent("app/md/\(concertID)")
        }

        func stop() {
            isActive = false
        }

        func userContentController(
            _ controller: WKUserContentController,
            didReceive message: WKScriptMessage,
            replyHandler: @escaping (Any?, String?) -> Void
        ) {
            guard isActive, message.name == MerchandiseBridgeChannel.request, isTrusted(message),
                  (1...9_007_199_254_740_991).contains(concertID),
                  let body = message.body as? [String: Any],
                  body["action"] as? String == "ready",
                  let payload = body["payload"] as? [String: Any], payload.isEmpty
            else {
                replyHandler(["status": "error", "error": ["code": "INVALID_REQUEST"]], nil)
                return
            }

            isReady = true
            let data = ["concertId": concertID]
            replyHandler(["status": "success", "data": data], nil)
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard isActive, isReady, message.name == MerchandiseBridgeChannel.event, isTrusted(message),
                  let body = message.body as? [String: Any],
                  body["action"] as? String == "openExternal",
                  let payload = body["payload"] as? [String: Any],
                  let url = ticketURL(from: payload)
            else { return }

            UIApplication.shared.open(url)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor action: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            decisionHandler(action.targetFrame?.isMainFrame == true && isEntry(action.request.url) ? .allow : .cancel)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor response: WKNavigationResponse,
            decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
        ) {
            let statusCode = (response.response as? HTTPURLResponse)?.statusCode ?? 200
            if response.isForMainFrame && (!isEntry(response.response.url) || statusCode >= 400) {
                didFailToLoad = true
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }

        func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
            scrollView.pinchGestureRecognizer?.isEnabled = false
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { didFailToLoad = true }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { didFailToLoad = true }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            stop()
            didFailToLoad = true
        }
    }
}

private extension MerchandiseWebContent.Coordinator {
    func isEntry(_ url: URL?) -> Bool {
        guard let entry, let url, let scheme = url.scheme, let host = url.host else { return false }
        return webConfig.allowsOrigin(scheme: scheme, host: host, port: url.port)
            && url.path == entry.path && url.user == nil && url.password == nil && url.query == nil && url.fragment == nil
    }

    func isTrusted(_ message: WKScriptMessage) -> Bool {
        let frame = message.frameInfo
        let origin = frame.securityOrigin
        return frame.isMainFrame && isEntry(frame.request.url)
            && webConfig.allowsOrigin(scheme: origin.protocol, host: origin.host, port: origin.port)
    }

    func ticketURL(from payload: [String: Any]) -> URL? {
        guard payload.count == 2,
              payload["kind"] as? String == "ticket",
              let rawURL = payload["url"] as? String,
              let parts = URLComponents(string: rawURL),
              let scheme = parts.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil
        else { return nil }

        return parts.url
    }
}
#endif
