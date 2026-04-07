//
//  File.swift
//  ModuleRoute
//
//  Created by GIKI on 2025/2/15.
//

import Foundation
import UIKit

// MARK: - Core Protocols

/// 路由协议：只需声明 name，以及路由特有的强类型属性
/// params 和 callback 有默认实现，无需在每个路由中重复声明
public protocol MRRoute {
    static var name: String { get }
    var params: [String: Any] { get }
    var callback: ((Any?) -> Void)? { get }
}

// MARK: - MRRoute Default Implementations
public extension MRRoute {
    /// 默认返回空字典，路由无需重复声明此属性
    var params: [String: Any] { [:] }
    /// 默认返回 nil，路由无需重复声明此属性
    var callback: ((Any?) -> Void)? { nil }
}

public enum RouteResult {
    case navigator(UIViewController)
    case handler(() -> Void)
    case service(Any)
    case value(Any)
    case none
}

public protocol MRModule {
    static var supportedRoutes: [MRRoute.Type] { get }
    func handle(route: MRRoute) -> RouteResult
}

// MARK: - Basic Route Implementation
public struct BasicRoute: MRRoute {
    public static var name: String { "" }
    public let params: [String: Any]
    public let callback: ((Any?) -> Void)?

    public init(params: [String: Any] = [:], callback: ((Any?) -> Void)? = nil) {
        self.params = params
        self.callback = callback
    }
}

// MARK: - Navigation Types
public enum NavigationType {
    case push
    case present
    case modal
    case replace
    case custom((UIViewController, UIViewController) -> Void)
}
