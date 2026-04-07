import Testing
import Foundation
@testable import ModuleRoute

// MARK: - Test Routes

struct PushRoute: MRRoute {
    static var name: String { "push" }
}

struct ServiceRoute: MRRoute {
    static var name: String { "service" }
    let value: String
}

struct ParamRoute: MRRoute {
    static var name: String { "param" }
    var params: [String: Any] { ["key": "hello"] }
}

struct UnregisteredRoute: MRRoute {
    static var name: String { "unregistered" }
}

// MARK: - Test Modules

class ServiceModule: MRModule {
    static var supportedRoutes: [MRRoute.Type] { [ServiceRoute.self] }

    func handle(route: MRRoute) -> RouteResult {
        guard let r = route as? ServiceRoute else { return .none }
        return .value(r.value)
    }
}

class HandlerModule: MRModule {
    static var supportedRoutes: [MRRoute.Type] { [PushRoute.self] }
    var handleCalled = false

    func handle(route: MRRoute) -> RouteResult {
        handleCalled = true
        return .handler {}
    }
}

// MARK: - MRRoute Protocol Tests

@Test func routeDefaultParams() {
    let route = PushRoute()
    #expect(route.params.isEmpty)
    #expect(route.callback == nil)
}

@Test func routeCustomParams() {
    let route = ParamRoute()
    #expect(route.params["key"] as? String == "hello")
}

@Test func routeStaticName() {
    #expect(PushRoute.name == "push")
    #expect(ServiceRoute.name == "service")
}

@Test func routeCallbackDefault() {
    let route = PushRoute()
    var called = false
    if let cb = route.callback {
        cb(nil)
        called = true
    }
    #expect(!called) // callback 默认为 nil，不应被调用
}

// MARK: - ServiceLocator Tests

@Test func serviceLocatorSingletonResolution() async throws {
    let locator = ServiceLocator()
    locator.single(ServiceModule.self) { ServiceModule() }
    await locator.build()
    let a = try locator.resolve() as ServiceModule
    let b = try locator.resolve() as ServiceModule
    #expect(a === b)
}

@Test func serviceLocatorResolutionFailure() {
    let locator = ServiceLocator()
    #expect(throws: (any Error).self) {
        let _: ServiceModule = try locator.resolve()
    }
}

@Test func serviceLocatorReset() async throws {
    let locator = ServiceLocator()
    locator.single(ServiceModule.self) { ServiceModule() }
    await locator.build()
    locator.reset()
    #expect(throws: (any Error).self) {
        let _: ServiceModule = try locator.resolve()
    }
}

// MARK: - MRNavigator Registration & Resolve Tests

@Test func navigatorResolvesHandlerRoute() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)
    navigator.register(HandlerModule.self, routes: [PushRoute.self]) { HandlerModule() }

    let result = navigator.resolve(PushRoute())
    if case .handler(_) = result {
        // pass
    } else {
        Issue.record("Expected .handler result, got \(result)")
    }
}

@Test func navigatorReturnsNoneForUnregisteredRoute() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)

    let result = navigator.resolve(UnregisteredRoute())
    if case .none = result { } else {
        Issue.record("Expected .none for unregistered route, got \(result)")
    }
}

@Test func navigatorResolveReturnsValue() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)
    navigator.register(ServiceModule.self, routes: [ServiceRoute.self]) { ServiceModule() }

    let result = navigator.resolve(ServiceRoute(value: "hello"))
    if case .value(let v as String) = result {
        #expect(v == "hello")
    } else {
        Issue.record("Expected .value(\"hello\"), got \(result)")
    }
}

@Test func navigatorMultipleModulesResolveCorrectly() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)
    navigator.register(HandlerModule.self, routes: [PushRoute.self]) { HandlerModule() }
    navigator.register(ServiceModule.self, routes: [ServiceRoute.self]) { ServiceModule() }

    let pushResult = navigator.resolve(PushRoute())
    if case .handler(_) = pushResult { } else {
        Issue.record("PushRoute should resolve to .handler")
    }

    let serviceResult = navigator.resolve(ServiceRoute(value: "test"))
    if case .value(_) = serviceResult { } else {
        Issue.record("ServiceRoute should resolve to .value")
    }
}

// MARK: - Middleware Tests

@Test func middlewareIsCalledBeforeModule() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)
    navigator.register(HandlerModule.self, routes: [PushRoute.self]) { HandlerModule() }

    class TestMiddleware: MRMiddleware {
        var called = false
        func process(route: MRRoute, navigator: MRNavigator, next: @escaping (MRRoute) -> RouteResult) -> RouteResult {
            called = true
            return next(route)
        }
    }
    let mw = TestMiddleware()
    navigator.addMiddleware(mw)
    _ = navigator.resolve(PushRoute())
    #expect(mw.called)
}

@Test func middlewareCanShortCircuit() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)
    navigator.register(HandlerModule.self, routes: [PushRoute.self]) { HandlerModule() }

    class BlockMiddleware: MRMiddleware {
        func process(route: MRRoute, navigator: MRNavigator, next: @escaping (MRRoute) -> RouteResult) -> RouteResult {
            return .none
        }
    }
    navigator.addMiddleware(BlockMiddleware())
    let result = navigator.resolve(PushRoute())
    if case .none = result { } else {
        Issue.record("Middleware should have short-circuited to .none")
    }
}

@Test func middlewareChainOrder() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)
    navigator.register(HandlerModule.self, routes: [PushRoute.self]) { HandlerModule() }

    var order: [Int] = []
    class OrderMiddleware: MRMiddleware {
        let index: Int
        var log: ([Int]) -> Void
        init(_ index: Int, log: @escaping ([Int]) -> Void) {
            self.index = index
            self.log = log
        }
        func process(route: MRRoute, navigator: MRNavigator, next: @escaping (MRRoute) -> RouteResult) -> RouteResult {
            log([index])
            return next(route)
        }
    }
    navigator.addMiddleware(OrderMiddleware(1) { order += $0 })
    navigator.addMiddleware(OrderMiddleware(2) { order += $0 })
    _ = navigator.resolve(PushRoute())
    #expect(order == [1, 2])
}

// MARK: - Interceptor Tests

@Test func interceptorCanHandleRoute() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)
    navigator.register(HandlerModule.self, routes: [PushRoute.self]) { HandlerModule() }

    class AlwaysInterceptor: MRInterceptor {
        func shouldIntercept(route: MRRoute) -> Bool { true }
        func handleInterception(route: MRRoute) -> RouteResult { .none }
    }
    navigator.addInterceptor(AlwaysInterceptor())
    let result = navigator.resolve(PushRoute())
    if case .none = result { } else {
        Issue.record("Interceptor should have returned .none")
    }
}

@Test func interceptorSkipsWhenShouldInterceptFalse() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)
    navigator.register(HandlerModule.self, routes: [PushRoute.self]) { HandlerModule() }

    class NeverInterceptor: MRInterceptor {
        func shouldIntercept(route: MRRoute) -> Bool { false }
        func handleInterception(route: MRRoute) -> RouteResult { .none }
    }
    navigator.addInterceptor(NeverInterceptor())
    let result = navigator.resolve(PushRoute())
    if case .handler(_) = result { } else {
        Issue.record("Route should pass through interceptor to module")
    }
}

// MARK: - MRNavigator.default Tests

@Test func navigatorSetupReplacesDefault() {
    let locator = ServiceLocator()
    let navigator = MRNavigator.setup(serviceLocator: locator)
    #expect(MRNavigator.default === navigator)
}

// MARK: - Deep Link / DeepLinkParser Tests

@Test func deepLinkParserReturnsNilForUnknownScheme() {
    let parser = DeepLinkParser()
    let url = URL(string: "unknown://some/path")!
    #expect(parser.parse(url: url) == nil)
}

@Test func deepLinkParserFallbackHandler() {
    var parser = DeepLinkParser()
    parser.registerFallback(scheme: "myapp") { _ in BasicRoute() }
    let url = URL(string: "myapp://some/path")!
    #expect(parser.parse(url: url) != nil)
}

@Test func deepLinkParserMultipleSchemes() {
    var parser = DeepLinkParser()
    parser.registerFallback(scheme: "scheme1") { _ in BasicRoute(params: ["scheme": "1"]) }
    parser.registerFallback(scheme: "scheme2") { _ in BasicRoute(params: ["scheme": "2"]) }

    #expect(parser.parse(url: URL(string: "scheme1://path")!) != nil)
    #expect(parser.parse(url: URL(string: "scheme2://path")!) != nil)
    #expect(parser.parse(url: URL(string: "other://path")!) == nil)
}

// MARK: - MRURLComponents Tests

@Test func urlComponentsTypedAccessors() {
    let components = MRURLComponents(
        url: URL(string: "myapp://test")!,
        pathParams: ["id": "42", "flag": "true"],
        queryParams: ["name": "hello", "count": "7"],
        fragment: "section1"
    )

    // string — path 优先于 query
    #expect(components.string("id") == "42")
    #expect(components.string("name") == "hello")
    #expect(components.string("missing") == nil)

    // int
    #expect(components.int("id") == 42)
    #expect(components.int("count") == 7)
    #expect(components.int("name") == nil)

    // bool
    #expect(components.bool("flag") == true)

    // fragment
    #expect(components.fragment == "section1")
}

@Test func urlComponentsPathParamTakesPrecedenceOverQuery() {
    let components = MRURLComponents(
        url: URL(string: "myapp://test")!,
        pathParams: ["id": "path-value"],
        queryParams: ["id": "query-value"],
        fragment: nil
    )
    // path 优先
    #expect(components.string("id") == "path-value")
}

// MARK: - MRURLMatcher Tests

// Test routes for URL matching
struct UserRoute: MRRoute, MRURLRoutable {
    static var name: String { "user" }
    static var urlPattern: String { "myapp://user/:userId" }
    let userId: String
    init(userId: String) { self.userId = userId }
    init?(urlComponents: MRURLComponents) {
        guard let id = urlComponents.string("userId"), !id.isEmpty else { return nil }
        self.userId = id
    }
}

struct SearchRoute: MRRoute, MRURLRoutable {
    static var name: String { "search" }
    static var urlPattern: String { "myapp://search" }
    let keyword: String
    init(keyword: String) { self.keyword = keyword }
    init?(urlComponents: MRURLComponents) {
        guard let kw = urlComponents.string("keyword"), !kw.isEmpty else { return nil }
        self.keyword = kw
    }
}

struct ArticleRoute: MRRoute, MRURLRoutable {
    static var name: String { "article" }
    static var urlPattern: String { "https://example.com/article/:articleId" }
    let articleId: String
    let preview: Bool
    init(articleId: String, preview: Bool = false) {
        self.articleId = articleId
        self.preview = preview
    }
    init?(urlComponents: MRURLComponents) {
        guard let id = urlComponents.string("articleId"), !id.isEmpty else { return nil }
        self.articleId = id
        self.preview = urlComponents.bool("preview") ?? false
    }
}

struct MultiSegmentRoute: MRRoute, MRURLRoutable {
    static var name: String { "item" }
    static var urlPattern: String { "myapp://category/:categoryId/item/:itemId" }
    let categoryId: String
    let itemId: String
    init(categoryId: String, itemId: String) {
        self.categoryId = categoryId
        self.itemId = itemId
    }
    init?(urlComponents: MRURLComponents) {
        guard let cat = urlComponents.string("categoryId"),
              let item = urlComponents.string("itemId") else { return nil }
        self.categoryId = cat
        self.itemId = item
    }
}

struct WildcardRoute: MRRoute, MRURLRoutable {
    static var name: String { "wildcard" }
    static var urlPattern: String { "myapp://files/*" }
    let url: URL
    init(url: URL) { self.url = url }
    init?(urlComponents: MRURLComponents) {
        self.url = urlComponents.url
    }
}

@Test func urlMatcherPathParameter() {
    var matcher = MRURLMatcher()
    matcher.register(UserRoute.self)

    let url = URL(string: "myapp://user/123")!
    let route = matcher.match(url: url) as? UserRoute
    #expect(route?.userId == "123")
}

@Test func urlMatcherNoMatchForDifferentPath() {
    var matcher = MRURLMatcher()
    matcher.register(UserRoute.self)

    let url = URL(string: "myapp://profile/123")!
    #expect(matcher.match(url: url) == nil)
}

@Test func urlMatcherQueryParameters() {
    var matcher = MRURLMatcher()
    matcher.register(SearchRoute.self)

    let url = URL(string: "myapp://search?keyword=swift")!
    let route = matcher.match(url: url) as? SearchRoute
    #expect(route?.keyword == "swift")
}

@Test func urlMatcherUniversalLink() {
    var matcher = MRURLMatcher()
    matcher.register(ArticleRoute.self)

    let url = URL(string: "https://example.com/article/456?preview=true")!
    let route = matcher.match(url: url) as? ArticleRoute
    #expect(route?.articleId == "456")
    #expect(route?.preview == true)
}

@Test func urlMatcherMultiSegmentPath() {
    var matcher = MRURLMatcher()
    matcher.register(MultiSegmentRoute.self)

    let url = URL(string: "myapp://category/electronics/item/iphone15")!
    let route = matcher.match(url: url) as? MultiSegmentRoute
    #expect(route?.categoryId == "electronics")
    #expect(route?.itemId == "iphone15")
}

@Test func urlMatcherWildcard() {
    var matcher = MRURLMatcher()
    matcher.register(WildcardRoute.self)

    let url = URL(string: "myapp://files/documents/report.pdf")!
    #expect(matcher.match(url: url) is WildcardRoute)
}

@Test func urlMatcherSchemeMismatch() {
    var matcher = MRURLMatcher()
    matcher.register(UserRoute.self)  // myapp scheme

    // https scheme 不匹配 myapp pattern
    let url = URL(string: "https://user/123")!
    #expect(matcher.match(url: url) == nil)
}

@Test func urlMatcherPriorityLiteralOverParameter() {
    struct ExactRoute: MRRoute, MRURLRoutable {
        static var name: String { "exact" }
        static var urlPattern: String { "myapp://user/profile" }
        init?(urlComponents: MRURLComponents) { }
    }

    var matcher = MRURLMatcher()
    matcher.register(UserRoute.self)    // myapp://user/:userId  (含参数)
    matcher.register(ExactRoute.self)   // myapp://user/profile  (全字面量)

    // 全字面量 pattern 优先级更高
    let url = URL(string: "myapp://user/profile")!
    #expect(matcher.match(url: url) is ExactRoute)
}

@Test func urlMatcherMultipleRoutesRegistered() {
    var matcher = MRURLMatcher()
    matcher.register(UserRoute.self)
    matcher.register(ArticleRoute.self)

    let userURL = URL(string: "myapp://user/42")!
    let articleURL = URL(string: "https://example.com/article/99")!

    #expect(matcher.match(url: userURL) is UserRoute)
    #expect(matcher.match(url: articleURL) is ArticleRoute)
}

// MARK: - MRNavigator Auto URL Registration Tests

class URLHandlerModule: MRModule {
    static var supportedRoutes: [MRRoute.Type] { [UserRoute.self, ArticleRoute.self] }
    func handle(route: MRRoute) -> RouteResult { .handler {} }
}

@Test func navigatorAutoRegistersURLRoutable() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)
    navigator.register(URLHandlerModule.self, routes: URLHandlerModule.supportedRoutes) {
        URLHandlerModule()
    }

    // Deep link 自动匹配，无需手动注册 handler
    let userURL = URL(string: "myapp://user/789")!
    #expect(navigator.handleDeepLink(userURL))
}

@Test func navigatorDeepLinkFallsBackToHandler() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)

    var fallbackCalled = false
    navigator.registerFallbackDeepLinkHandler(scheme: "myapp") { _ in
        fallbackCalled = true
        return BasicRoute()
    }

    // 没有注册任何 MRURLRoutable，走兜底 handler
    let url = URL(string: "myapp://unknown/path")!
    // 注意：BasicRoute 没有对应 module，navigate 会走 .none，但 parse 成功
    _ = navigator.deepLinkParser.parse(url: url)
    #expect(fallbackCalled)
}

@Test func navigatorDeepLinkReturnsFalseForUnmatchedURL() {
    let locator = ServiceLocator()
    let navigator = MRNavigator(serviceLocator: locator)

    let url = URL(string: "unknown://some/path")!
    #expect(!navigator.handleDeepLink(url))
}
