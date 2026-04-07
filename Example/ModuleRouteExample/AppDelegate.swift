//
//  AppDelegate.swift
//  ModuleRouteExample
//
//  Created by GIKI on 2025/2/14.
//

import UIKit
import ModuleRoute

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        setupNavigator()
        return true
    }

    private func setupNavigator() {
        let navigator = MRNavigator.setup(serviceLocator: startServiceLocator())

        // 注册模块——同时自动注册 DetailRoute、ChatRoute 的 URL pattern
        // DetailRoute.urlPattern = "myapp://detail/:detailId"
        // ChatRoute.urlPattern   = "myapp://chat/:chatId"
        navigator.register(DetailModule.self, routes: DetailModule.supportedRoutes) {
            DetailModule()
        }
        navigator.register(ChatModule.self, routes: ChatModule.supportedRoutes) {
            ChatModule()
        }

        // 兜底 handler：仅在自动路由匹配失败时触发
        // 适用于无法用 pattern 描述的逻辑，如需要鉴权再决定跳转目标
        navigator.registerFallbackDeepLinkHandler(scheme: "myapp") { url in
            // 自定义兜底逻辑，返回 nil 则放弃处理
            return nil
        }
    }

    // MARK: - Custom URL Scheme (Deep Link)

    func application(_ app: UIApplication,
                     open url: URL,
                     options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        // 一行处理所有 Deep Link，MRURLRoutable 路由自动匹配
        return MRNavigator.default.handleDeepLink(url)
    }

    // MARK: - Universal Link (NSUserActivity)

    func application(_ application: UIApplication,
                     continue userActivity: NSUserActivity,
                     restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        // 一行处理所有 Universal Link
        return MRNavigator.default.handleUniversalLink(userActivity)
    }

    // MARK: UISceneSession Lifecycle

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication,
                     didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
    }
}
