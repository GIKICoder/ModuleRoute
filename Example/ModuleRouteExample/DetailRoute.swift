//
//  DetailRoute.swift
//  ModuleRouteExample
//
//  Created by GIKI on 2025/2/14.
//

import Foundation
import ModuleRoute

/// 详情页路由
/// - Deep Link:      myapp://detail/:detailId
/// - Universal Link: https://example.com/detail/:detailId
struct DetailRoute: MRRoute, MRURLRoutable {
    static var name: String { "detail" }

    // 支持两种 pattern，分别对应 Deep Link 和 Universal Link
    // 注册时选择其中一个；如需同时支持两种，可拆分为两个 Route
    static var urlPattern: String { "myapp://detail/:detailId" }

    let detailId: String

    init(detailId: String = "") {
        self.detailId = detailId
    }

    init?(urlComponents: MRURLComponents) {
        guard let id = urlComponents.string("detailId"), !id.isEmpty else { return nil }
        self.detailId = id
    }
}

/// 聊天页路由
/// - Deep Link: myapp://chat/:chatId?topic=xxx
struct ChatRoute: MRRoute, MRURLRoutable {
    static var name: String { "chat" }
    static var urlPattern: String { "myapp://chat/:chatId" }

    let chatId: String
    let topic: String?

    init(chatId: String = "", topic: String? = nil) {
        self.chatId = chatId
        self.topic = topic
    }

    init?(urlComponents: MRURLComponents) {
        guard let id = urlComponents.string("chatId"), !id.isEmpty else { return nil }
        self.chatId = id
        self.topic = urlComponents.string("topic")  // 来自 query string，可选
    }
}

/// Universal Link 示例路由（https scheme）
/// - Universal Link: https://example.com/article/:articleId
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
