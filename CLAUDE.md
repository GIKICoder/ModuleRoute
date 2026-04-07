# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
# Build (must target iOS SDK)
xcodebuild -scheme ModuleRoute -destination "platform=iOS Simulator,name=iPhone 17" -sdk iphonesimulator build

# Run all tests
xcodebuild test -scheme ModuleRoute -destination "platform=iOS Simulator,name=iPhone 17" -sdk iphonesimulator

# Run a single test by name
xcodebuild test -scheme ModuleRoute -destination "platform=iOS Simulator,name=iPhone 17" -sdk iphonesimulator -only-testing:ModuleRouteTests/<TestFunctionName>
```

> Note: `swift build` / `swift test` will fail because UIKit is unavailable outside the iOS SDK.

## Architecture

ModuleRoute is a Swift Package (iOS 14+) providing a modular routing framework. It has three concerns: **routing**, **navigation**, and **dependency injection**.

### Core Protocols (`Sources/ModuleRoute/ModuleRoute.swift`)

**`MRRoute`** — Route definition. Declare only the static `name` and any strongly-typed properties specific to the route. `params` and `callback` have default implementations via protocol extension and do **not** need to be re-declared in concrete routes:

```swift
// Minimal route — params and callback come for free
struct DetailRoute: MRRoute {
    static var name: String { "detail" }
}

// Route with typed parameters
struct UserRoute: MRRoute {
    static var name: String { "user" }
    let userId: String
    let showEdit: Bool
}
```

**`MRModule`** — A feature module. Declares `supportedRoutes` and implements `handle(route:) -> RouteResult`. Modules can also carry a service protocol (`protocol DetailService: MRModule`) so they can be injected and called directly for non-navigation use cases.

**`RouteResult`** — What a module returns:
- `.navigator(UIViewController)` — triggers UI navigation
- `.handler(() -> Void)` — executes a closure (no navigation)
- `.value(Any)` / `.service(Any)` — returns data (use with `navigator.resolve()`)
- `.none` — no-op

**`NavigationType`** — `.push`, `.present`, `.modal`, `.replace`, `.custom((UIViewController, UIViewController) -> Void)`

### Navigator (`Sources/ModuleRoute/MRNavigator.swift`)

`MRNavigator` is the central coordinator. It holds the `ServiceLocator` and a `[ObjectIdentifier: (ServiceLocator) -> MRModule]` map linking route types to module factories.

#### Global instance

```swift
// AppDelegate — initialize once
let navigator = MRNavigator.setup(serviceLocator: startServiceLocator())

// Anywhere else — access the shared instance
MRNavigator.default.navigate(to: DetailRoute())
```

#### Module registration

```swift
navigator.register(DetailModule.self, routes: DetailModule.supportedRoutes) {
    DetailModule()
}
```

Registered modules are stored as singletons in the `ServiceLocator`. Resolution is lazy: singletons are built on first `resolve()` if `build()` hasn't been called yet.

#### Navigation

```swift
// With explicit source (for precise push/present context)
navigator.navigate(to: UserRoute(userId: "123"), from: self, navigationType: .push)

// Without source — navigator auto-finds topViewController
navigator.navigate(to: UserRoute(userId: "123"))

// Service call — resolves route synchronously, no UI side effect
let result = navigator.resolve(UserRoute(userId: "123"))
if case .value(let info) = result { ... }
```

#### Route processing pipeline (in order)

1. **Permission check** (`MRPermissionChecker`) — can short-circuit the entire flow
2. **Middleware chain** (`MRMiddleware`) — each calls `next(route)` to continue; returning early short-circuits
3. **Interceptors** (`MRInterceptor`) — first matching `shouldIntercept` wins
4. **Module dispatch** — looks up registered module by route type, calls `handle(route:)`

### Middleware vs. Interceptors

| | `MRMiddleware` | `MRInterceptor` |
|---|---|---|
| Position in pipeline | Before module dispatch | After all middlewares |
| Receives `next` closure | Yes — must call to continue | No |
| Use case | Auth gates, logging, route transformation | Conditional overrides (A/B, feature flags) |

A built-in `LoggingMiddleware` is provided.

### Service Locator (`Sources/ModuleRoute/ServiceLocator/`)

Thread-safe DI container. Two registration modes:
- `single(_:factory:)` — singleton; built lazily on first `resolve()` or eagerly via `await build()`
- `factory(_:factory:)` — new instance on each `resolve()`

Group registrations using `ServiceLocatorModule` (override `build()`):
```swift
class AppModule: ServiceLocatorModule {
    override func build() {
        single(MyService.self) { MyServiceImpl() }
    }
}
let locator = startServiceLocator { AppModule() }
```

#### Dependency injection

```swift
// Resolves from MRNavigator.default's ServiceLocator (set automatically on MRNavigator.setup)
@MRInject var navigator: MRNavigator
@MRInject var detail: DetailInterface  // DetailInterface: MRModule
```

`@Inject<T>` is the lower-level wrapper that takes an explicit `ServiceLocator` at init — prefer `@MRInject` in app code.

### Deep Linking & Universal Links (`Sources/ModuleRoute/MRURLRoutable.swift`, `MRURLMatcher.swift`, `MRDeepLinkParser.swift`)

Route 遵循 `MRURLRoutable` 后，**注册 Module 时自动加入 URL 路由表**，无需在 AppDelegate 手动注册解析 handler。

#### 让 Route 支持 URL 匹配

```swift
struct DetailRoute: MRRoute, MRURLRoutable {
    static var name: String { "detail" }
    // Deep Link pattern
    static var urlPattern: String { "myapp://detail/:detailId" }
    // Universal Link pattern（同一 Route 选择一种；两种都支持则拆成两个 Route）
    // static var urlPattern: String { "https://example.com/detail/:detailId" }

    let detailId: String

    // 从 URL 解析结果构造自身；返回 nil 表示参数不完整，框架继续尝试下一个 pattern
    init?(urlComponents: MRURLComponents) {
        guard let id = urlComponents.string("detailId"), !id.isEmpty else { return nil }
        self.detailId = id
    }
}
```

Pattern 语法：
- `:key` — 具名路径参数，匹配单段非空字符串
- `*` — 通配符，消耗剩余所有路径段
- query string 参数通过 `urlComponents.string("key")` 读取，无需在 pattern 中声明

优先级（高→低）：字面量段 > 具名参数段 > 通配符段

#### AppDelegate 接入

```swift
// Deep Link（Custom URL Scheme）
func application(_ app: UIApplication, open url: URL, ...) -> Bool {
    return MRNavigator.default.handleDeepLink(url)
}

// Universal Link（NSUserActivity）
func application(_ application: UIApplication, continue userActivity: NSUserActivity, ...) -> Bool {
    return MRNavigator.default.handleUniversalLink(userActivity)
}
```

#### MRURLComponents 类型安全读取

```swift
init?(urlComponents: MRURLComponents) {
    urlComponents.string("key")    // path 参数优先，其次 query 参数
    urlComponents.int("page")
    urlComponents.bool("preview")
    urlComponents.double("lat")
    urlComponents.fragment         // URL # 之后的部分
}
```

#### 兜底 handler（可选）

自动路由匹配失败时才触发，用于无法用 pattern 描述的场景：
```swift
navigator.registerFallbackDeepLinkHandler(scheme: "myapp") { url in
    // 返回 nil 则放弃处理
    return nil
}
```
