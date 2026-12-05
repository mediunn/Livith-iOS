#if DEBUG
import CoreFoundation
import SwiftUI
import UIKit
import WebKit

import Analytics
import DIContainer
import Domain
import LivithDesignSystem

enum ConcertWebPage: String {
    case concert
    case md
}

enum ConcertWebDestination: Hashable {
    case setlist(Int)
    case md
}

private extension AmplitudeService.ClickEvent {
    init?(concertWebPayload payload: [String: Any]) {
        guard payload.count == 1, let name = payload["name"] as? String,
              let event = Self(rawValue: name) else { return nil }

        switch event {
        case .interestConcertDetail, .artistDetailSegment, .concertDetailSegment, .setlistSegmentDetail,
             .reportArtistInfo, .reportFanTips, .reportConcertInfo, .reportSchedule, .reportSetlistSection, .setlistCell:
            self = event
        default:
            return nil
        }
    }
}

private struct ConcertWebExternalLink: Identifiable {
    enum Kind: String {
        case ticket
        case report
        case instagram
        case twitter
    }

    let kind: Kind
    let url: URL
    let canSetInterest: Bool
    var id: URL { url }

    init?(payload: [String: Any]) {
        guard let rawKind = payload["kind"] as? String, let kind = Kind(rawValue: rawKind),
              let rawURL = payload["url"] as? String,
              let parts = URLComponents(string: rawURL),
              let scheme = parts.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = parts.host?.lowercased(), !host.isEmpty,
              parts.user == nil, parts.password == nil,
              let url = parts.url else { return nil }

        if kind == .ticket, let flag = payload["canSetInterest"] {
            guard payload.count == 3,
                  let value = flag as? NSNumber,
                  CFGetTypeID(value) == CFBooleanGetTypeID() else { return nil }
            canSetInterest = value.boolValue
        } else {
            guard payload.count == 2 else { return nil }
            canSetInterest = false
        }

        switch kind {
        case .ticket:
            break
        case .report:
            guard url == ConcertConstant.reportFormURL else { return nil }
        case .instagram:
            guard scheme == "https", parts.port == nil || parts.port == 443,
                  ["instagram.com", "www.instagram.com"].contains(host) else { return nil }
        case .twitter:
            guard scheme == "https", parts.port == nil || parts.port == 443,
                  ["x.com", "www.x.com", "twitter.com", "www.twitter.com", "mobile.twitter.com"].contains(host) else { return nil }
        }
        self.kind = kind
        self.url = url
    }
}

private enum ConcertWebNavigation {
    case destination(ConcertWebDestination)
    case external(ConcertWebExternalLink)
}

private struct ConcertTicketVisit {
    var opened = false
    var enteredBackground = false
    var returned = false
}

private struct WebCommentConfirmation {
    let action: WebCommentAction
    let confirm: (String) -> Void
    let cancel: () -> Void
}

struct ConcertWebView: View {
    let concertID: Int
    let initialTab: ConcertTab
    let initialSection: ConcertInfoSection?
    var page: ConcertWebPage = .concert
    let interestChangeCount: Int
    let onInterestChanged: () -> Void
    let onOpenDestination: (ConcertWebDestination) -> Void
    @Injected private var webConfig: SetlistWebConfig
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var title = ""
    @State private var failed = false
    @State private var attempt = 0
    @State private var commentConfirmation: WebCommentConfirmation?
    @State private var actionToast: (type: LivithToastType, message: String)?
    @StateObject private var communityStore = CommunityStore()
    @StateObject private var concertStore = ConcertStore()
    @State private var reportLink: ConcertWebExternalLink?
    @State private var ticketVisit: ConcertTicketVisit?
    @State private var showsTicketReturn = false
    @State private var isChangingInterest = false
    @State private var isCommentTabSelected = false
    @State private var commentCreationCount = 0
    @State private var isExceedingLineLimit = false
    @State private var isExceedingCharacterLimit = false

    var body: some View {
        VStack(spacing: 0) {
            LivithNavigationView(type: .back(title: title, onBack: { dismiss() }))
                .padding(.horizontal, 16)

            if failed {
                VStack(spacing: 16) {
                    Text(page == .md ? "MD 상세를 불러오지 못했어요." : "콘서트 상세를 불러오지 못했어요.")
                    Button("다시 시도") {
                        isCommentTabSelected = false
                        failed = false
                        attempt += 1
                    }
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ConcertWebViewContent(
                    concertID: concertID,
                    initialTab: initialTab,
                    initialSection: initialSection,
                    page: page,
                    webConfig: webConfig,
                    communityStore: communityStore,
                    concertStore: concertStore,
                    commentCreationCount: commentCreationCount,
                    interestChangeCount: interestChangeCount,
                    onNavigation: handleNavigation,
                    title: $title,
                    failed: $failed,
                    isCommentTabSelected: $isCommentTabSelected,
                    commentConfirmation: $commentConfirmation,
                    actionToast: $actionToast
                )
                .id(attempt)
                .ignoresSafeArea(.container, edges: isCommentTabSelected ? [] : .bottom)

                if isCommentTabSelected {
                    CommentInputView(
                        text: Binding(
                            get: { communityStore.state.commentText },
                            set: { communityStore.send(.updateCommentText($0)) }
                        ),
                        isExceedingLineLimit: $isExceedingLineLimit,
                        isExceedingCharacterLimit: $isExceedingCharacterLimit,
                        isSubmitting: communityStore.state.isSubmitting,
                        onSubmit: {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                            communityStore.send(.submit(concertID: concertID) { commentCreationCount += 1 })
                        }
                    )
                    .disabled(communityStore.state.isSubmitting)
                }
            }
        }
        .background(Color.livithColor(.black100).ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $reportLink) { link in
            SafariView(url: link.url)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                ticketVisit?.enteredBackground = true
            } else if phase == .active, ticketVisit?.enteredBackground == true {
                ticketVisit?.returned = true
                showTicketNoticeIfReady()
            }
        }
        .overlay(alignment: .bottom) {
            if showsTicketReturn {
                LivithSnackBar(
                    message: "웹사이트를 보셨나요?\n관심 콘서트 설정하고 공연 알림을 받으세요",
                    actionTitle: "콘서트 설정",
                    onActionTapped: {
                        showsTicketReturn = false
                        isChangingInterest = true
                    },
                    onDismiss: { showsTicketReturn = false }
                )
                .padding([.horizontal, .bottom], 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: showsTicketReturn)
        .task(id: isChangingInterest) {
            guard isChangingInterest else { return }
            await changeInterestFromTicketNotice()
        }
        .onChange(of: isCommentTabSelected) { _, isSelected in
            if !isSelected {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
        }
        .onChange(of: isExceedingLineLimit) { _, isOverLimit in
            if isOverLimit { actionToast = (.failure, "댓글은 15줄을 초과할 수 없어요") }
        }
        .onChange(of: isExceedingCharacterLimit) { _, isOverLimit in
            if isOverLimit { actionToast = (.failure, "댓글은 400자를 초과할 수 없어요") }
        }
        .livithToast(
            isPresented: Binding(
                get: { displayedToast != nil },
                set: {
                    if !$0 {
                        actionToast = nil
                        communityStore.send(.dismissToast)
                    }
                }
            ),
            type: displayedToast?.type ?? .failure,
            message: displayedToast?.message ?? ""
        )
        .crossDissolve(
            isPresented: Binding(
                get: { commentConfirmation != nil },
                set: { if !$0 { commentConfirmation?.cancel() } }
            ),
            dismissOnTapOutside: true
        ) {
            if let confirmation = commentConfirmation {
                let isReport = confirmation.action == .report
                LivithDangerModal(
                    message: isReport ? "댓글을 신고하시겠어요?" : "댓글을 삭제하시겠어요?",
                    confirmTitle: isReport ? "신고할래요" : "지금은 삭제할래요",
                    cancelTitle: "잘못 눌렀어요",
                    type: isReport ? .report(onConfirm: confirmation.confirm) : .confirm {
                        confirmation.confirm("")
                    },
                    onCancel: confirmation.cancel
                )
                .padding(.horizontal, 24)
                .livithModalLayout(avoidsKeyboard: isReport)
            }
        }
    }

    private func handleNavigation(_ navigation: ConcertWebNavigation) {
        switch navigation {
        case .destination(let destination):
            onOpenDestination(destination)
        case .external(let link):
            switch link.kind {
            case .report:
                guard reportLink == nil else { return }
                reportLink = link
            case .instagram, .twitter:
                UIApplication.shared.open(link.url)
            case .ticket:
                guard page == .concert, link.canSetInterest else {
                    UIApplication.shared.open(link.url)
                    return
                }
                guard ticketVisit == nil else { return }
                ticketVisit = ConcertTicketVisit()
                UIApplication.shared.open(link.url, options: [:]) { didOpen in
                    guard didOpen else {
                        ticketVisit = nil
                        return
                    }
                    ticketVisit?.opened = true
                    showTicketNoticeIfReady()
                }
            }
        }
    }

    private func showTicketNoticeIfReady() {
        guard ticketVisit?.opened == true, ticketVisit?.returned == true else { return }
        ticketVisit = nil
        showsTicketReturn = true
    }

    private func changeInterestFromTicketNotice() async {
        defer { isChangingInterest = false }
        do {
            let isInterested = try await concertStore.toggleWebInterest(concertID: concertID)
            try Task<Never, Never>.checkCancellation()
            onInterestChanged()
            actionToast = (.success, isInterested ? "소식을 받을 공연이 추가되었어요" : "소식을 받을 공연이 해제되었어요")
        } catch {
            guard !Task.isCancelled else { return }
            actionToast = (.failure, "소식을 받을 공연 설정에 실패했어요")
        }
    }

    private var displayedToast: (type: LivithToastType, message: String)? {
        switch communityStore.state.toastState {
        case .success(let message): (.success, message)
        case .failure(let message): (.failure, message)
        case .none: actionToast
        }
    }
}

private struct ConcertWebViewContent: UIViewRepresentable {
    let concertID: Int
    let initialTab: ConcertTab
    let initialSection: ConcertInfoSection?
    let page: ConcertWebPage
    let webConfig: SetlistWebConfig
    let communityStore: CommunityStore
    let concertStore: ConcertStore
    let commentCreationCount: Int
    let interestChangeCount: Int
    let onNavigation: (ConcertWebNavigation) -> Void
    @Binding var title: String
    @Binding var failed: Bool
    @Binding var isCommentTabSelected: Bool
    @Binding var commentConfirmation: WebCommentConfirmation?
    @Binding var actionToast: (type: LivithToastType, message: String)?

    func makeCoordinator() -> Coordinator {
        Coordinator(
            concertID: concertID,
            initialTab: initialTab,
            initialSection: initialSection,
            page: page,
            webConfig: webConfig,
            communityStore: communityStore,
            concertStore: concertStore,
            commentCreationCount: commentCreationCount,
            interestChangeCount: interestChangeCount,
            onNavigation: onNavigation,
            title: $title,
            failed: $failed,
            isCommentTabSelected: $isCommentTabSelected,
            commentConfirmation: $commentConfirmation,
            actionToast: $actionToast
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
        if let entry = coordinator.entry {
            webView.load(URLRequest(url: entry))
        } else {
            Task { @MainActor in
                failed = true
            }
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.publishCommentCreated(commentCreationCount, in: webView)
        context.coordinator.publishInterestChanged(interestChangeCount, in: webView)
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.stop()
        webView.stopLoading()
        webView.navigationDelegate = nil
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: "concertBridge", contentWorld: .page)
        controller.removeScriptMessageHandler(forName: "concertEvents")
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler, WKScriptMessageHandlerWithReply {
        private let concertID: Int
        private let initialTab: ConcertTab
        private let initialSection: ConcertInfoSection?
        private let page: ConcertWebPage
        private let webConfig: SetlistWebConfig
        private let communityStore: CommunityStore
        private let concertStore: ConcertStore
        private let onNavigation: (ConcertWebNavigation) -> Void
        @Binding private var title: String
        @Binding private var failed: Bool
        @Binding private var isCommentTabSelected: Bool
        @Binding private var commentConfirmation: WebCommentConfirmation?
        @Binding private var actionToast: (type: LivithToastType, message: String)?
        let entry: URL?
        private var isActive = true
        private var isReady = false
        private var publishedCommentCreationCount: Int
        private var publishedInterestChangeCount: Int
        private var commentsTask: Task<Void, Never>?
        private var commentsReply: ((Any?, String?) -> Void)?
        private var commentOwnership: [Int: Bool] = [:]
        private var interestTask: Task<Void, Never>?
        private var interestReply: ((Any?, String?) -> Void)?

        init(
            concertID: Int,
            initialTab: ConcertTab,
            initialSection: ConcertInfoSection?,
            page: ConcertWebPage,
            webConfig: SetlistWebConfig,
            communityStore: CommunityStore,
            concertStore: ConcertStore,
            commentCreationCount: Int,
            interestChangeCount: Int,
            onNavigation: @escaping (ConcertWebNavigation) -> Void,
            title: Binding<String>,
            failed: Binding<Bool>,
            isCommentTabSelected: Binding<Bool>,
            commentConfirmation: Binding<WebCommentConfirmation?>,
            actionToast: Binding<(type: LivithToastType, message: String)?>
        ) {
            self.concertID = concertID
            self.initialTab = initialTab
            self.initialSection = initialSection
            self.page = page
            self.webConfig = webConfig
            self.communityStore = communityStore
            self.concertStore = concertStore
            self.publishedCommentCreationCount = commentCreationCount
            self.publishedInterestChangeCount = interestChangeCount
            self.onNavigation = onNavigation
            self._title = title
            self._failed = failed
            self._isCommentTabSelected = isCommentTabSelected
            self._commentConfirmation = commentConfirmation
            self._actionToast = actionToast
            self.entry = webConfig.baseURL?.appendingPathComponent("app/\(page.rawValue)/\(concertID)")
        }

        private func isEntry(_ url: URL?) -> Bool {
            guard let entry, let url, let scheme = url.scheme, let host = url.host else { return false }
            return webConfig.allowsOrigin(scheme: scheme, host: host, port: url.port)
                && url.path == entry.path && url.user == nil && url.password == nil && url.query == nil && url.fragment == nil
        }

        private func isTrusted(_ message: WKScriptMessage) -> Bool {
            let frame = message.frameInfo
            let origin = frame.securityOrigin
            return frame.isMainFrame && isEntry(frame.request.url)
                && webConfig.allowsOrigin(scheme: origin.protocol, host: origin.host, port: origin.port)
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
            guard isActive, message.name == "concertBridge", isTrusted(message),
                  concertID > 0, concertID <= 9_007_199_254_740_991,
                  let body = message.body as? [String: Any], let action = body["action"] as? String,
                  let payload = body["payload"] as? [String: Any] else {
                replyHandler(Self.errorReply("INVALID_REQUEST"), nil)
                return
            }

            switch action {
            case "ready" where payload.isEmpty:
                isReady = true
                isCommentTabSelected = false
                let section: Any = initialSection.map { $0.rawValue as Any } ?? NSNull()
                let data: [String: Any] = ["concertId": concertID, "initialTab": tabName, "initialSection": section]
                replyHandler(["status": "success", "data": data], nil)
            case "getComments" where isReady && page == .concert:
                getComments(payload, replyHandler: replyHandler)
            default:
                guard isReady, page == .concert else {
                    replyHandler(Self.errorReply("INVALID_REQUEST"), nil)
                    return
                }
                if let commentAction = WebCommentAction(rawValue: action) {
                    requestConfirmation(commentAction, payload: payload, replyHandler: replyHandler)
                } else if let interestAction = WebConcertInterestAction(rawValue: action) {
                    requestInterest(interestAction, payload: payload, replyHandler: replyHandler)
                } else {
                    replyHandler(Self.errorReply("INVALID_REQUEST"), nil)
                }
            }
        }

        private func getComments(_ payload: [String: Any], replyHandler: @escaping (Any?, String?) -> Void) {
            guard let request = WebCommentPageRequest(payload: payload, concertID: concertID) else {
                replyHandler(Self.errorReply("INVALID_REQUEST"), nil)
                return
            }
            guard commentsReply == nil else {
                replyHandler(Self.errorReply("BUSY"), nil)
                return
            }

            commentsReply = replyHandler
            commentsTask = Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    let page = try await communityStore.send(request)
                    // 재조회가 중간에 실패하면 웹은 이전 페이지를 계속 표시할 수 있다.
                    for comment in page["data"] as? [[String: Any]] ?? [] {
                        if let id = comment["id"] as? Int, let isMine = comment["isMine"] as? Bool {
                            commentOwnership[id] = isMine
                        }
                    }
                    finishComments(["status": "success", "data": page])
                } catch {
                    finishComments(Self.failureReply(error))
                }
            }
        }

        private func requestConfirmation(
            _ action: WebCommentAction,
            payload: [String: Any],
            replyHandler: @escaping (Any?, String?) -> Void
        ) {
            guard payload.count == 2, positiveBridgeInteger(payload["concertId"]) == concertID,
                  let id = positiveBridgeInteger(payload["commentId"]),
                  commentOwnership[id] == (action == .delete) else {
                actionToast = (.failure, "댓글을 다시 불러온 뒤 시도해 주세요")
                replyHandler(Self.errorReply("INVALID_REQUEST"), nil)
                return
            }
            guard commentsReply == nil else {
                replyHandler(Self.errorReply("BUSY"), nil)
                return
            }

            commentsReply = replyHandler
            commentConfirmation = WebCommentConfirmation(
                action: action,
                confirm: { [weak self] reason in
                    self?.changeComment(action, id: id, reason: reason)
                },
                cancel: { [weak self] in
                    guard let self, commentConfirmation != nil else { return }
                    finishComments(["status": "cancelled"])
                }
            )
        }

        private func changeComment(_ action: WebCommentAction, id: Int, reason: String) {
            guard isActive, commentConfirmation != nil else { return }
            commentConfirmation = nil

            commentsTask = Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try await communityStore.send(action, commentID: id, reason: reason)
                    if action == .delete { commentOwnership.removeValue(forKey: id) }
                    actionToast = (.success, action == .delete ? "댓글이 삭제되었어요" : "신고 접수가 완료되었어요")
                    finishComments(["status": "success"])
                } catch {
                    let response = Self.failureReply(error)
                    if response["status"] as? String != "cancelled" {
                        actionToast = (.failure, action == .delete ? "댓글 삭제에 실패했어요" : "신고 접수에 실패했어요")
                    }
                    finishComments(response)
                }
            }
        }

        private func requestInterest(
            _ action: WebConcertInterestAction,
            payload: [String: Any],
            replyHandler: @escaping (Any?, String?) -> Void
        ) {
            guard payload.count == 1, positiveBridgeInteger(payload["concertId"]) == concertID else {
                replyHandler(Self.errorReply("INVALID_REQUEST"), nil)
                return
            }
            guard interestReply == nil else {
                replyHandler(Self.errorReply("BUSY"), nil)
                return
            }

            interestReply = replyHandler
            interestTask = Task { @MainActor [weak self] in
                guard let self, !Task.isCancelled else { return }
                do {
                    let isInterested = try await concertStore.send(action, concertID: concertID)
                    guard !Task.isCancelled else { return }
                    switch action {
                    case .get: break
                    case .add: actionToast = (.success, "소식을 받을 공연이 추가되었어요")
                    case .remove: actionToast = (.success, "소식을 받을 공연이 해제되었어요")
                    }
                    finishInterest(["status": "success", "data": ["isInterested": isInterested]])
                } catch {
                    guard !Task.isCancelled else { return }
                    let response = Self.failureReply(error)
                    if response["status"] as? String != "cancelled" {
                        switch action {
                        case .get: break
                        case .add: actionToast = (.failure, "소식을 받을 공연 추가에 실패했어요")
                        case .remove: actionToast = (.failure, "소식을 받을 공연 해제에 실패했어요")
                        }
                    }
                    finishInterest(response)
                }
            }
        }

        private func finishInterest(_ response: [String: Any]) {
            let reply = interestReply
            interestReply = nil
            interestTask = nil
            reply?(response, nil)
        }

        func stop() {
            isActive = false
            commentsTask?.cancel()
            finishComments(["status": "cancelled"])
            interestTask?.cancel()
            finishInterest(["status": "cancelled"])
            communityStore.send(.cancelSubmission)
        }

        func publishCommentCreated(_ count: Int, in webView: WKWebView) {
            guard publishedCommentCreationCount != count, isActive, isReady, isEntry(webView.url) else { return }
            publishedCommentCreationCount = count
            webView.evaluateJavaScript(
                "window.dispatchEvent(new CustomEvent('livith:concert', { detail: { event: 'commentCreated', payload: { concertId: \(concertID) } } }));"
            )
        }

        func publishInterestChanged(_ count: Int, in webView: WKWebView) {
            guard page == .concert, publishedInterestChangeCount != count,
                  isActive, isReady, isEntry(webView.url) else { return }
            publishedInterestChangeCount = count
            webView.evaluateJavaScript(
                "window.dispatchEvent(new CustomEvent('livith:concert', { detail: { event: 'interestChanged', payload: { concertId: \(concertID) } } }));"
            )
        }

        private func finishComments(_ response: [String: Any]) {
            let reply = commentsReply
            commentsReply = nil
            commentsTask = nil
            if commentConfirmation != nil { commentConfirmation = nil }
            reply?(response, nil)
        }

        private static func errorReply(_ code: String) -> [String: Any] {
            ["status": "error", "error": ["code": code]]
        }

        private static func failureReply(_ error: Error) -> [String: Any] {
            switch error {
            case is CancellationError, CommentError.cancelled, UserError.cancelled:
                ["status": "cancelled"]
            case CommentError.noConnection, UserError.noConnection:
                errorReply("NETWORK_ERROR")
            case CommentError.invalidID, CommentError.invalidSize, CommentError.invalidCursor:
                errorReply("INVALID_REQUEST")
            case CommentError.serverError, UserError.serverError:
                errorReply("SERVER_ERROR")
            default:
                errorReply("UNKNOWN_ERROR")
            }
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard isActive, isReady, message.name == "concertEvents", isTrusted(message),
                  let body = message.body as? [String: Any],
                  let payload = body["payload"] as? [String: Any] else { return }
            switch body["action"] as? String {
            case "setHeader":
                guard let raw = payload["title"] as? String, raw.utf16.count <= 500 else { return }
                let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { title = value }
            case "selectTab" where page == .concert:
                guard payload.count == 1, let tab = payload["tab"] as? String else { return }
                switch tab {
                case "community": isCommentTabSelected = true
                case "artistDetail", "concertInfo", "setlist": isCommentTabSelected = false
                default: break
                }
            case "track" where page == .concert:
                guard let event = AmplitudeService.ClickEvent(concertWebPayload: payload) else { return }
                AmplitudeService.shared.trackEvent(tag: .click(event))
            case "openSetlist" where page == .concert:
                guard payload.count == 2, positiveBridgeInteger(payload["concertId"]) == concertID,
                      let setlistID = positiveBridgeInteger(payload["setlistId"]) else { return }
                onNavigation(.destination(.setlist(setlistID)))
            case "openMD" where page == .concert:
                guard payload.count == 1, positiveBridgeInteger(payload["concertId"]) == concertID else { return }
                onNavigation(.destination(.md))
            case "openExternal":
                guard let link = ConcertWebExternalLink(payload: payload),
                      page == .concert || link.kind == .ticket else { return }
                onNavigation(.external(link))
            default:
                break
            }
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
            stop()
            failed = true
        }
    }
}

private extension WebCommentPageRequest {
    init?(payload: [String: Any], concertID: Int) {
        guard payload.count == 3,
              positiveBridgeInteger(payload["concertId"]) == concertID,
              let size = positiveBridgeInteger(payload["size"]), size <= 15,
              let rawCursor = payload["cursor"] else { return nil }

        let cursor: (createdAt: String, id: Int)?
        if rawCursor is NSNull {
            cursor = nil
        } else {
            guard let fields = rawCursor as? [String: Any], fields.count == 2,
                  let id = positiveBridgeInteger(fields["id"]),
                  let createdAt = fields["createdAt"] as? String, createdAt.utf8.count <= 64,
                  (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(createdAt)) != nil
                    || (try? Date.ISO8601FormatStyle().parse(createdAt)) != nil else { return nil }
            cursor = (createdAt, id)
        }
        self.init(concertID: concertID, cursor: cursor, size: size)
    }

}

private func positiveBridgeInteger(_ value: Any?) -> Int? {
    guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
          let integer = Int(exactly: number.doubleValue),
          (1...9_007_199_254_740_991).contains(integer) else { return nil }
    return integer
}
#endif
