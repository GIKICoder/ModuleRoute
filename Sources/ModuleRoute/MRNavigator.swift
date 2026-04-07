//
//  Navigator.swift
//  ModuleRoute
//
//  Created by GIKI on 2025/2/13.
//

import UIKit

public class MRNavigator {

    // MARK: - Global Default Instance

    /// 全局共享实例，在 AppDelegate 中通过 MRNavigator.setup() 初始化
    public private(set) static var `default`: MRNavigator = MRNavigator(serviceLocator: ServiceLocator())

    /// 使用指定的 ServiceLocator 初始化并替换全局默认实例
    /// 应在 AppDelegate.didFinishLaunching 中调用
    @discardableResult
    public static func setup(serviceLocator: ServiceLocator) -> MRNavigator {
        let navigator = MRNavigator(serviceLocator: serviceLocator)
        Self.`default` = navigator
        return navigator
    }

    // MARK: - Properties

    public let serviceLocator: ServiceLocator

    private var middlewares: [MRMiddleware] = []
    private var interceptors: [MRInterceptor] = []
    internal var deepLinkParser = DeepLinkParser()
    private var logger: MRLogger = DefaultLogger()
    private var permissionChecker: MRPermissionChecker = DefaultPermissionChecker()

    /// 路由类型 → 模块工厂的映射表
    private var routeToModuleTypeMap: [ObjectIdentifier: (ServiceLocator) -> MRModule] = [:]

    // MARK: - Init

    public init(serviceLocator: ServiceLocator) {
        self.serviceLocator = serviceLocator
        MRNavigatorLocator.shared.serviceLocator = serviceLocator
        serviceLocator.register {
            self
        }
        buildServiceLocator()
    }

    // MARK: - Registration

    /// 注册模块及其支持的路由
    ///
    /// 自动完成两件事：
    /// 1. 将 routes 中实现了 `MRURLRoutable` 的类型注册到 URL 匹配引擎（Deep Link / Universal Link）
    /// 2. 将所有 routes 绑定到该 module，供 `navigate` / `resolve` 调用
    ///
    /// - Parameters:
    ///   - type: 模块类型（须遵循 MRModule）
    ///   - routes: 该模块处理的路由类型列表
    ///   - factory: 模块工厂闭包
    public func register<T: MRModule>(_ type: T.Type = T.self, routes: [MRRoute.Type], _ factory: @escaping () -> T) {
        serviceLocator.single(type, factory)
        routes.forEach { routeType in
            // 绑定路由类型 → 模块工厂
            let key = ObjectIdentifier(routeType)
            routeToModuleTypeMap[key] = { locator in
                guard let instance = try? locator.resolve() as T else {
                    fatalError("Failed to resolve type \(T.self)")
                }
                return instance
            }
            // 若 Route 实现了 MRURLRoutable，自动注册到 URL 匹配引擎
            if let routableType = routeType as? any MRURLRoutable.Type {
                deepLinkParser.registerRoutable(routableType)
            }
        }
        buildServiceLocator()
    }

    // MARK: - Middleware & Interceptor

    public func addMiddleware(_ middleware: MRMiddleware) {
        middlewares.append(middleware)
    }

    public func addInterceptor(_ interceptor: MRInterceptor) {
        interceptors.append(interceptor)
    }

    // MARK: - Navigation

    /// 导航到指定路由，自动查找 topViewController 作为来源
    public func navigate(to route: MRRoute,
                         navigationType: NavigationType = .push,
                         animated: Bool = true,
                         completion: (() -> Void)? = nil) {
        navigate(to: route, from: nil, navigationType: navigationType, animated: animated, completion: completion)
    }

    /// 导航到指定路由，明确指定来源控制器
    public func navigate(to route: MRRoute,
                         from viewController: UIViewController?,
                         navigationType: NavigationType = .push,
                         animated: Bool = true,
                         completion: (() -> Void)? = nil) {
        if let permissionResult = checkPermission(for: route) {
            handleResult(permissionResult, from: viewController, navigationType: navigationType, animated: animated, completion: completion)
            return
        }

        let result = processMiddlewares(route: route)
        handleResult(result, from: viewController, navigationType: navigationType, animated: animated, completion: completion)
    }

    /// 同步解析路由并返回结果，不执行 UI 跳转
    /// 适用于跨模块服务调用场景（返回 .service / .value / .handler）
    public func resolve(_ route: MRRoute) -> RouteResult {
        if let permissionResult = checkPermission(for: route) {
            return permissionResult
        }
        return processMiddlewares(route: route)
    }

    // MARK: - Deep Link / Universal Link

    /// 注册兜底解析 handler，在自动路由匹配失败时触发
    ///
    /// **通常不需要调用此方法**——实现了 `MRURLRoutable` 的 Route 在 `register(module:routes:)` 时自动注册。
    /// 仅在以下场景使用：
    /// - 需要异步鉴权才能决定跳转目标
    /// - pattern 无法描述的复杂匹配逻辑
    ///
    /// - Parameters:
    ///   - scheme: URL scheme，如 "myapp"、"https"
    ///   - handler: 接收 URL，返回对应 Route 或 nil
    public func registerFallbackDeepLinkHandler(scheme: String, handler: @escaping (URL) -> MRRoute?) {
        deepLinkParser.registerFallback(scheme: scheme, handler: handler)
    }

    /// 处理 Deep Link / Universal Link
    ///
    /// 调用时机：
    /// - `application(_:open:options:)` — 处理 Custom URL Scheme
    /// - `scene(_:continue:)` — 处理 Universal Link
    ///
    /// - Returns: 是否成功解析并发起导航
    @discardableResult
    public func handleDeepLink(_ url: URL) -> Bool {
        guard let route = deepLinkParser.parse(url: url) else {
            logger.log(level: .warning, message: "No route matched for URL: \(url)", metadata: nil)
            return false
        }
        navigate(to: route)
        return true
    }

    /// 处理 Universal Link（NSUserActivity 场景）
    ///
    /// 调用时机：`scene(_:continue:userActivity:)` 或 `application(_:continue:restorationHandler:)`
    ///
    /// - Returns: 是否成功解析并发起导航
    @discardableResult
    public func handleUniversalLink(_ userActivity: NSUserActivity) -> Bool {
        guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
              let url = userActivity.webpageURL else {
            return false
        }
        return handleDeepLink(url)
    }

    // MARK: - Custom Components

    public func setLogger(_ logger: MRLogger) {
        self.logger = logger
    }

    public func setPermissionChecker(_ checker: MRPermissionChecker) {
        self.permissionChecker = checker
    }

    // MARK: - Private

    private func buildServiceLocator() {
        if #available(iOS 13.0, *) {
            Task {
                await serviceLocator.build()
            }
        }
    }

    private func processMiddlewares(route: MRRoute, index: Int = 0) -> RouteResult {
        if index >= middlewares.count {
            return handleRouteDirectly(route: route)
        }

        let middleware = middlewares[index]
        return middleware.process(route: route, navigator: self) { [weak self] route in
            guard let self = self else { return .none }
            return self.processMiddlewares(route: route, index: index + 1)
        }
    }

    private func handleRouteDirectly(route: MRRoute) -> RouteResult {
        for interceptor in interceptors {
            if interceptor.shouldIntercept(route: route) {
                return interceptor.handleInterception(route: route)
            }
        }

        let routeTypeKey = ObjectIdentifier(type(of: route))
        guard let moduleFactory = routeToModuleTypeMap[routeTypeKey] else {
            logger.log(level: .warning, message: "No module found for route: \(type(of: route))", metadata: nil)
            return .none
        }

        let module = moduleFactory(serviceLocator)
        let result = module.handle(route: route)
        logRoute(route, result: result)
        return result
    }

    private func handleResult(_ result: RouteResult,
                              from viewController: UIViewController?,
                              navigationType: NavigationType,
                              animated: Bool,
                              completion: (() -> Void)?) {
        switch result {
        case .navigator(let targetVC):
            perform(navigation: navigationType,
                    from: viewController,
                    to: targetVC,
                    animated: animated,
                    completion: completion)
        case .handler(let handler):
            handler()
            completion?()
        case .service(_), .value(_), .none:
            completion?()
        }
    }

    private func perform(navigation type: NavigationType,
                         from: UIViewController?,
                         to: UIViewController,
                         animated: Bool,
                         completion: (() -> Void)?) {
        let base = (from != nil) ? from : topViewController()
        guard let base = base else {
            completion?()
            return
        }
        switch type {
        case .push:
            if let navigationController = base.navigationController {
                navigationController.pushViewController(to, animated: animated)
                completion?()
            } else {
                let nav = UINavigationController(rootViewController: to)
                base.present(nav, animated: animated, completion: completion)
            }
        case .present:
            base.present(to, animated: animated, completion: completion)
        case .modal:
            to.modalPresentationStyle = .fullScreen
            base.present(to, animated: animated, completion: completion)
        case .replace:
            guard let navigationController = base.navigationController else {
                completion?()
                return
            }
            var viewControllers = navigationController.viewControllers
            viewControllers.removeLast()
            viewControllers.append(to)
            navigationController.setViewControllers(viewControllers, animated: animated)
            completion?()
        case .custom(let handler):
            handler(base, to)
            completion?()
        }
    }

    private func checkPermission(for route: MRRoute) -> RouteResult? {
        guard permissionChecker.hasPermission(for: route) else {
            return permissionChecker.handleUnauthorized(route: route)
        }
        return nil
    }

    private func logRoute(_ route: MRRoute, result: RouteResult) {
        logger.log(level: .info,
                   message: "Processing route: \(type(of: route))",
                   metadata: ["params": route.params, "result": String(describing: result)])
    }
}

// MARK: - UIViewController Helpers

public extension MRNavigator {

    /// 获取当前最顶层的 ViewController
    func topViewController(_ from: UIViewController? = nil) -> UIViewController? {
        let base = (from != nil) ? from : compatibleKeyWindow?.rootViewController
        if let nav = base as? UINavigationController {
            return topViewController(nav.visibleViewController)
        }
        if let tab = base as? UITabBarController {
            if let selected = tab.selectedViewController {
                return topViewController(selected)
            }
        }
        if let presented = base?.presentedViewController {
            return topViewController(presented)
        }
        return base
    }

    var compatibleKeyWindow: UIWindow? {
        if #available(iOS 13, *) {
            return UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow }
        } else {
            return UIApplication.shared.keyWindow
        }
    }

    /// 重置应用到根视图控制器
    func resetToRootViewController(_ animated: Bool = false) {
        guard let window = compatibleKeyWindow,
              let rootViewController = window.rootViewController else {
            return
        }

        if let presentedVC = rootViewController.presentedViewController {
            presentedVC.dismiss(animated: false) {
                self.resetToRootHelper(rootViewController, animated: animated)
            }
        } else {
            resetToRootHelper(rootViewController, animated: animated)
        }
    }

    private func resetToRootHelper(_ rootViewController: UIViewController, animated: Bool) {
        if let navigationController = rootViewController as? UINavigationController {
            navigationController.popToRootViewController(animated: animated)
        }

        if let tabBarController = rootViewController as? UITabBarController {
            tabBarController.viewControllers?.forEach { viewController in
                if let navigationController = viewController as? UINavigationController {
                    navigationController.popToRootViewController(animated: animated)
                }
            }
            tabBarController.selectedIndex = 0
        }
    }
}
