#if DEBUG
import SwiftUI
import WebKit

import LivithDesignSystem

/// 로컬 웹 #428의 읽기 전용 연결을 검증하는 동안에만 활성화한다.
struct ConcertWebPreviewView: View {
    static var isEnabled: Bool {
        #if targetEnvironment(simulator)
        ProcessInfo.processInfo.arguments.contains("-LivithConcertWebViewPreview")
        #else
        false
        #endif
    }

    let concertID: Int
    let initialTab: ConcertTab
    let initialSection: ConcertInfoSection?
    @Environment(\.dismiss) private var dismiss
    @State private var title = "콘서트 상세"
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 0) {
            LivithNavigationView(type: .back(title: title, onBack: { dismiss() }))
                .padding(.horizontal, 16)

            if failed {
                VStack(spacing: 16) {
                    Text("콘서트 상세를 불러오지 못했어요.")
                    Button("다시 시도") {
                        failed = false
                        attempt += 1
                    }
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ConcertWebPreviewContent(
                    concertID: concertID,
                    initialTab: initialTab,
                    initialSection: initialSection,
                    title: $title,
                    failed: $failed
                )
                .id(attempt)
            }
        }
        .background(Color.livithColor(.black100).ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct ConcertWebPreviewContent: UIViewRepresentable {
    let concertID: Int
    let initialTab: ConcertTab
    let initialSection: ConcertInfoSection?
    @Binding var title: String
    @Binding var failed: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(
            concertID: concertID,
            initialTab: initialTab,
            initialSection: initialSection,
            title: $title,
            failed: $failed
        )
    }

    func makeUIView(context: Context) -> WKWebView {
        let coordinator = context.coordinator
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addScriptMessageHandler(
            coordinator, contentWorld: .page, name: "concertBridge"
        )
        configuration.userContentController.add(coordinator, name: "concertEvents")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = coordinator
        webView.isOpaque = false
        webView.backgroundColor = UIColor(Color.livithColor(.black100))
        webView.load(URLRequest(url: coordinator.entry))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.navigationDelegate = nil
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: "concertBridge", contentWorld: .page)
        controller.removeScriptMessageHandler(forName: "concertEvents")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler, WKScriptMessageHandlerWithReply {
        private let concertID: Int
        private let initialTab: ConcertTab
        private let initialSection: ConcertInfoSection?
        @Binding private var title: String
        @Binding private var failed: Bool
        let entry: URL

        init(concertID: Int, initialTab: ConcertTab, initialSection: ConcertInfoSection?, title: Binding<String>, failed: Binding<Bool>) {
            self.concertID = concertID
            self.initialTab = initialTab
            self.initialSection = initialSection
            self._title = title
            self._failed = failed
            // 이 프리뷰는 시뮬레이터의 로컬 웹 서버만 사용한다. 배포 URL과 기존 설정은 건드리지 않는다.
            self.entry = URL(string: "http://localhost:5173/app/concert/\(concertID)")!
        }

        private func isEntry(_ url: URL?) -> Bool {
            guard let url else { return false }
            return url.scheme == entry.scheme && url.host == entry.host && url.port == entry.port
                && url.path == entry.path && url.user == nil && url.password == nil && url.query == nil && url.fragment == nil
        }

        private func isTrusted(_ message: WKScriptMessage) -> Bool {
            let frame = message.frameInfo
            let origin = frame.securityOrigin
            return frame.isMainFrame && isEntry(frame.request.url)
                && origin.protocol == entry.scheme && origin.host == entry.host && origin.port == entry.port
        }

        private var tabName: String {
            switch initialTab {
            case .artistDetail: "artistDetail"
            case .concertInfo: "concertInfo"
            case .setlist: "setlist"
            case .community: "community"
            }
        }

        func userContentController(
            _ controller: WKUserContentController,
            didReceive message: WKScriptMessage,
            replyHandler: @escaping (Any?, String?) -> Void
        ) {
            guard message.name == "concertBridge", isTrusted(message),
                  concertID > 0, concertID <= 9_007_199_254_740_991,
                  let body = message.body as? [String: Any], body["action"] as? String == "ready",
                  let payload = body["payload"] as? [String: Any], payload.isEmpty else {
                replyHandler(["status": "error", "error": ["code": "INVALID_REQUEST"]], nil)
                return
            }
            let section: Any = initialSection.map { $0.rawValue as Any } ?? NSNull()
            let data: [String: Any] = ["concertId": concertID, "initialTab": tabName, "initialSection": section]
            replyHandler(["status": "success", "data": data], nil)
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "concertEvents", isTrusted(message),
                  let body = message.body as? [String: Any], body["action"] as? String == "setHeader",
                  let payload = body["payload"] as? [String: Any], let raw = payload["title"] as? String,
                  raw.utf16.count <= 500 else { return }
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { title = value }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(action.targetFrame?.isMainFrame == true && isEntry(action.request.url) ? .allow : .cancel)
        }

        func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if response.isForMainFrame && (!isEntry(response.response.url) || ((response.response as? HTTPURLResponse)?.statusCode ?? 200) >= 400) {
                failed = true
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { failed = true }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { failed = true }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            failed = true
        }
    }
}
#endif
