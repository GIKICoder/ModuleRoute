//
//  MRURLRoutable.swift
//  ModuleRoute
//
//  Created by GIKI on 2025/2/15.
//

import Foundation

// MARK: - MRURLComponents

/// URL 解析结果，提供类型安全的参数读取接口
/// - pathParams：URL path 中的具名参数，如 /user/:userId 匹配后 "userId" → "123"
/// - queryParams：URL query string 中的参数，如 ?keyword=swift → "keyword" → "swift"
public struct MRURLComponents {
    public let url: URL
    /// Path 具名参数（来自 pattern 中的 :key 占位符）
    public let pathParams: [String: String]
    /// Query string 参数
    public let queryParams: [String: String]
    /// URL fragment（# 之后的部分）
    public let fragment: String?

    public init(url: URL,
                pathParams: [String: String],
                queryParams: [String: String],
                fragment: String?) {
        self.url = url
        self.pathParams = pathParams
        self.queryParams = queryParams
        self.fragment = fragment
    }

    // MARK: - Typed Accessors

    /// 先从 pathParams 取，取不到再从 queryParams 取
    public func string(_ key: String) -> String? {
        pathParams[key] ?? queryParams[key]
    }

    public func int(_ key: String) -> Int? {
        string(key).flatMap { Int($0) }
    }

    public func double(_ key: String) -> Double? {
        string(key).flatMap { Double($0) }
    }

    public func bool(_ key: String) -> Bool? {
        guard let value = string(key) else { return nil }
        switch value.lowercased() {
        case "true", "1", "yes": return true
        case "false", "0", "no": return false
        default: return nil
        }
    }
}

// MARK: - MRURLRoutable

/// Route 遵循此协议后，可自动参与 Deep Link / Universal Link 的 URL 路由匹配。
///
/// 无需在 AppDelegate 手动注册解析 handler，只需：
/// 1. 声明 `urlPattern`（支持具名参数 `:key` 和通配符 `*`）
/// 2. 实现 `init?(urlComponents:)` 从解析结果构造自身
///
/// 注册 Module 时，框架自动扫描 supportedRoutes 中实现此协议的 Route，将其加入 URL 路由表。
///
/// **Pattern 语法示例：**
/// ```
/// "myapp://user/:userId"                  → path 具名参数
/// "https://example.com/article/:id"       → Universal Link
/// "myapp://search"                        → 纯 query 参数（从 queryParams 取）
/// "myapp://item/:categoryId/:itemId"      → 多段具名参数
/// ```
public protocol MRURLRoutable: MRRoute {
    /// URL 匹配模式。支持 scheme://host/path/:param/* 格式
    static var urlPattern: String { get }

    /// 从 URL 解析结果构造路由实例。
    /// 返回 nil 表示虽然 pattern 匹配但参数不完整，框架将继续尝试下一个匹配项。
    init?(urlComponents: MRURLComponents)
}
