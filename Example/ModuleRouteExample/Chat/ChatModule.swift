//
//  ChatModule.swift
//  ModuleRouteExample
//
//  Created by GIKI on 2025/2/15.
//

import UIKit
import ModuleRoute

protocol ChatInterface: MRModule {
}

class ChatModule: ChatInterface {

    static var supportedRoutes: [MRRoute.Type] = [ChatRoute.self]

    public init() {}

    public func handle(route: MRRoute) -> RouteResult {
        switch route {
        case is ChatRoute:
            let chat = ChatViewController()
            return .navigator(chat)
        default:
            return .none
        }
    }
}
