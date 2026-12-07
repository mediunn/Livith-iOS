import SwiftUI

import DIContainer
import LivithFoundation
import LivithWebView

import FirebaseCore
import KakaoSDKCommon

@main
struct LivithApp: App {

    // MARK: - Properties

    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    private let rootView: AppRootView
    private let webConfig: WebConfig

    // MARK: - Initializer

    init() {
        let composition = AppComposition()
        rootView = composition.makeRootView(in: DIContainer.shared)
        webConfig = composition.makeWebConfig()
        initializeFirebase()
        initializeKakaoSDK()
    }

    // MARK: - Body

    var body: some Scene {
        WindowGroup {
            rootView
                .environment(\.webConfig, webConfig)
                .task {
                    await NotificationService.shared.requestAuthorization()
                    NotificationService.shared.registerForRemoteNotifications()
                }
                .onOpenURL { url in
                    DeepLinkService.shared.handle(url: url)
                }
        }
    }
}

// MARK: - Firebase

private extension LivithApp {
    func initializeFirebase() {
        FirebaseApp.configure()
    }
}

// MARK: - KakaoSDK

private extension LivithApp {
    func initializeKakaoSDK() {
        guard let kakaoAppKey = Bundle.main.infoDictionary?["NATIVE_APP_KEY"] as? String else { return }
        KakaoSDK.initSDK(appKey: kakaoAppKey)
    }
}
