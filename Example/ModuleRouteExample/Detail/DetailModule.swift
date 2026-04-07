//
//  DetailModule.swift
//  ModuleRouteExample
//
//  Created by GIKI on 2025/2/14.
//

import Foundation
import ModuleRoute
import UIKit

protocol DetailInterface: MRModule {
}

class DetailModule: DetailInterface {

    static var supportedRoutes: [MRRoute.Type] = [
        DetailRoute.self,
        ArticleRoute.self,   // Universal Link 路由也由 DetailModule 处理
    ]

    public init() {}

    public func handle(route: MRRoute) -> RouteResult {
        switch route {
        case let r as DetailRoute:
            let vc = DetailViewController()
            // vc.configure(detailId: r.detailId)
            return .navigator(vc)
        case let r as ArticleRoute:
            let vc = DetailViewController()
            // vc.configure(articleId: r.articleId, preview: r.preview)
            return .navigator(vc)
        default:
            return .none
        }
    }
}
