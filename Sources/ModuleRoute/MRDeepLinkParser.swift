//
//  MRDeepLinkParser.swift
//  ModuleRoute
//
//  Created by GIKI on 2025/2/15.
//

import Foundation

// MARK: - DeepLinkParser

/// URL → MRRoute 解析器
///
/// 解析优先级：
/// 1. **自动路由**：遍历所有已注册的 `MRURLRoutable` pattern，使用 `MRURLMatcher` 匹配
/// 2. **兜底 handler**：按 scheme 注册的自定义解析闭包，用于无法用 pattern 描述的场景
///
/// 通常只需使用自动路由，兜底 handler 用于：
/// - 需要异步鉴权的路由
/// - pattern 无法描述的复杂匹配逻辑
/// - 第三方 SDK 强制要求特定解析格式
public struct DeepLinkParser {

    /// URL pattern 自动匹配引擎（由 MRNavigator 在注册 module 时自动填充）
    internal var matcher = MRURLMatcher()

    /// scheme 粒度的兜底解析 handler
    private var fallbackHandlers: [String: (URL) -> MRRoute?] = [:]

    public init() {}

    // MARK: - Registration

    /// 注册某个遵循 MRURLRoutable 的 Route 类型到自动匹配引擎
    internal mutating func registerRoutable<T: MRURLRoutable>(_ routeType: T.Type) {
        matcher.register(routeType)
    }

    /// 注册兜底解析 handler（当自动路由无法匹配时触发）
    /// - Parameters:
    ///   - scheme: URL scheme，如 "myapp"、"https"
    ///   - handler: 接收 URL，返回对应 Route 或 nil
    public mutating func registerFallback(scheme: String, handler: @escaping (URL) -> MRRoute?) {
        fallbackHandlers[scheme.lowercased()] = handler
    }

    // MARK: - Parsing

    /// 尝试将 URL 解析为 MRRoute
    /// 先走自动匹配，失败则尝试 scheme 对应的兜底 handler
    public func parse(url: URL) -> MRRoute? {
        // 1. 自动路由匹配
        if let route = matcher.match(url: url) {
            return route
        }
        // 2. 兜底 handler
        guard let scheme = url.scheme?.lowercased() else { return nil }
        return fallbackHandlers[scheme]?(url)
    }
}

// MARK: - MRRoute URL Convenience

public extension MRRoute {
    /// 从 URL 提取 query 参数构造 BasicRoute（向后兼容的便捷方法）
    static func from(url: URL) -> MRRoute? {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
            return BasicRoute()
        }
        let params = items.reduce(into: [String: Any]()) { dict, item in
            dict[item.name] = item.value ?? ""
        }
        return BasicRoute(params: params)
    }
}
