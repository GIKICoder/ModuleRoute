//
//  MRURLMatcher.swift
//  ModuleRoute
//
//  Created by GIKI on 2025/2/15.
//

import Foundation

// MARK: - MRURLPattern

/// 编译后的 URL pattern，用于高效匹配
struct MRURLPattern {
    let rawPattern: String
    let scheme: String?
    let host: String?
    /// path 被 "/" 分割后的 segment 列表
    let pathSegments: [Segment]
    /// 对应的 Route 工厂（接收解析结果，返回 MRRoute 实例）
    let factory: (MRURLComponents) -> MRURLRoutable?

    enum Segment {
        case literal(String)       // 固定字符串，必须完全匹配
        case parameter(String)     // :key，匹配任意非空字符串并捕获
        case wildcard              // *，匹配任意内容（贪婪，消耗剩余所有 segments）
    }
}

// MARK: - MRURLMatcher

/// URL pattern 匹配引擎
///
/// 负责：
/// 1. 将 pattern 字符串编译为 `MRURLPattern`
/// 2. 对输入 URL 依次尝试所有已注册 pattern，返回第一个匹配成功的 Route
///
/// 匹配优先级（从高到低）：
/// - 完全字面量 pattern 优先于含参数的 pattern
/// - 含参数的 pattern 优先于含通配符的 pattern
/// - 注册顺序作为同优先级的最终决胜
struct MRURLMatcher {

    // MARK: - Storage

    /// 已注册的 pattern 列表，按优先级排序（字面量 > 参数 > 通配符）
    private var patterns: [MRURLPattern] = []

    // MARK: - Registration

    /// 编译并注册一个 URL pattern
    mutating func register<T: MRURLRoutable>(_ routeType: T.Type) {
        guard let pattern = compile(routeType.urlPattern, factory: { components in
            T(urlComponents: components)
        }) else {
            return
        }
        insert(pattern)
    }

    // MARK: - Matching

    /// 尝试将 URL 匹配到已注册的某个 Route
    func match(url: URL) -> MRURLRoutable? {
        let queryParams = extractQueryParams(from: url)
        let fragment = url.fragment
        let inputSegments = pathSegments(from: url)

        for pattern in patterns {
            // scheme 检查（大小写不敏感）
            if let patternScheme = pattern.scheme,
               patternScheme.lowercased() != url.scheme?.lowercased() {
                continue
            }
            // host 检查（大小写不敏感）
            if let patternHost = pattern.host,
               patternHost.lowercased() != url.host?.lowercased() {
                continue
            }

            // path segment 匹配，提取具名参数
            guard let pathParams = matchSegments(pattern.pathSegments,
                                                  against: inputSegments) else {
                continue
            }

            let components = MRURLComponents(url: url,
                                             pathParams: pathParams,
                                             queryParams: queryParams,
                                             fragment: fragment)

            if let route = pattern.factory(components) {
                return route
            }
        }
        return nil
    }

    // MARK: - Private: Compile

    private func compile(_ rawPattern: String,
                         factory: @escaping (MRURLComponents) -> MRURLRoutable?) -> MRURLPattern? {
        guard let url = URL(string: rawPattern) else { return nil }

        let scheme = url.scheme
        // 对于 myapp://path 格式，host 是第一个 path component
        // 对于 https://example.com/path 格式，host 是 example.com
        let host = url.host

        let segments = pathSegments(from: url).map { raw -> MRURLPattern.Segment in
            if raw == "*" {
                return .wildcard
            } else if raw.hasPrefix(":") {
                return .parameter(String(raw.dropFirst()))
            } else {
                return .literal(raw)
            }
        }

        return MRURLPattern(rawPattern: rawPattern,
                            scheme: scheme,
                            host: host,
                            pathSegments: segments,
                            factory: factory)
    }

    /// 按优先级插入 pattern（字面量权重最高，通配符最低）
    private mutating func insert(_ pattern: MRURLPattern) {
        let score = self.priority(of: pattern)
        let index = patterns.firstIndex { self.priority(of: $0) < score } ?? patterns.endIndex
        patterns.insert(pattern, at: index)
    }

    private func priority(of pattern: MRURLPattern) -> Int {
        // 分段计分：literal=2, parameter=1, wildcard=0
        return pattern.pathSegments.reduce(0) { score, seg in
            switch seg {
            case .literal:    return score + 2
            case .parameter:  return score + 1
            case .wildcard:   return score + 0
            }
        }
    }

    // MARK: - Private: Matching

    /// 将 pattern segments 与 URL segments 逐一比对，成功返回具名参数字典，失败返回 nil
    private func matchSegments(_ patternSegs: [MRURLPattern.Segment],
                                against inputSegs: [String]) -> [String: String]? {
        var params: [String: String] = [:]
        var pi = 0  // pattern index
        var ii = 0  // input index

        while pi < patternSegs.count {
            let seg = patternSegs[pi]
            switch seg {
            case .literal(let expected):
                guard ii < inputSegs.count, inputSegs[ii] == expected else { return nil }
                pi += 1
                ii += 1

            case .parameter(let key):
                guard ii < inputSegs.count, !inputSegs[ii].isEmpty else { return nil }
                params[key] = inputSegs[ii]
                pi += 1
                ii += 1

            case .wildcard:
                // 通配符消耗剩余所有输入 segments，直接结束
                pi += 1
                ii = inputSegs.count
            }
        }

        // pattern 消耗完后，输入也必须消耗完（通配符已提前设 ii = count）
        guard ii == inputSegs.count else { return nil }
        return params
    }

    // MARK: - Private: URL Parsing Helpers

    /// 提取 URL 的 path segments（过滤空字符串）
    private func pathSegments(from url: URL) -> [String] {
        url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
    }

    /// 提取 URL query 参数为字典
    private func extractQueryParams(from url: URL) -> [String: String] {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
            return [:]
        }
        return items.reduce(into: [:]) { dict, item in
            if let value = item.value {
                dict[item.name] = value
            }
        }
    }
}
