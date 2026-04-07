# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
# Build
swift build

# Run all tests
swift test

# Run a single test
swift test --filter ModuleRouteTests/<TestName>
```

## Architecture

ModuleRoute is a Swift Package (iOS 14+) providing a modular routing framework. It has three main concerns: **routing**, **navigation**, and **dependency injection**.

### Core Protocols (`Sources/ModuleRoute/ModuleRoute.swift`)

- **`MRRoute`** — A route definition. Each concrete route is a struct with a static `name`, a `params: [String: Any]` dict, and an optional `callback`.
- **`MRModule`** — A feature module. Declares `supportedRoutes` (the route types it handles) and implements `handle(route:) -> RouteResult`.
- **`RouteResult`** — What a module returns: `.navigator(UIViewController)` triggers UI navigation; `.handler(() -> Void)` executes a closure; `.service(Any)` / `.value(Any)` return data; `.none` is a no-op.
- **`NavigationType`** — How to navigate: `.push`, `.present`, `.modal`, `.replace`, or `.custom((UIViewController, UIViewController) -> Void)`.

### Navigator (`Sources/ModuleRoute/MRNavigator.swift`)

`MRNavigator` is the central coordinator. It holds the `ServiceLocator` and an internal `[ObjectIdentifier: (ServiceLocator) -> MRModule]` map linking route types to their module factories.

Route processing pipeline (in order):
1. **Permission check** via `MRPermissionChecker` — can short-circuit the entire flow.
2. **Middleware chain** (`MRMiddleware`) — each middleware calls `next(route)` to continue; can short-circuit by returning a result directly.
3. **Interceptors** (`MRInterceptor`) — checked after all middlewares pass; the first interceptor whose `shouldIntercept` returns `true` handles the route.
4. **Module dispatch** — looks up the registered module for the route type and calls `handle(route:)`.

Modules are registered on the navigator (not directly on the service locator):
```swift
navigator.register(MyModule.self, routes: [MyRoute.self]) { MyModule() }
```
This registers the module as a singleton in the `ServiceLocator` and maps each route type to that module.

### Service Locator (`Sources/ModuleRoute/ServiceLocator/`)

Thread-safe DI container with two registration modes:
- `single(_:factory:)` — eager singleton; built during `await serviceLocator.build()`.
- `factory(_:factory:)` — creates a new instance on each `resolve()`.

`ServiceLocatorModule` is an open class to group registrations; override `build()` and pass it to `startServiceLocator { MyModule() }`.

Dependency injection via property wrappers:
- `@Inject<T>` (from `ServiceLocator/Inject.swift`) — resolves `T` from the locator passed at init.
- `@MRInject<T>` (from `MRInject.swift`) — resolves `T` from the global `MRNavigatorLocator.shared.serviceLocator`, which is set automatically when `MRNavigator` is initialized.

### Middleware vs. Interceptors

| | `MRMiddleware` | `MRInterceptor` |
|---|---|---|
| Position in pipeline | Before module dispatch | After all middlewares |
| Receives `next` closure | Yes — must call it to continue | No |
| Use case | Auth gates, logging, route transformation | Conditional overrides (A/B, feature flags) |

A built-in `LoggingMiddleware` is provided.

### Deep Linking (`Sources/ModuleRoute/MRDeepLinkParser.swift`)

Register URL scheme handlers on the navigator; incoming URLs are parsed into `MRRoute` instances and dispatched normally:
```swift
navigator.registerDeepLinkHandler(scheme: "myapp") { url in ... }
navigator.handleDeepLink(url) // call from application(_:open:options:)
```
