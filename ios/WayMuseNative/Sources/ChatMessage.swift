import Foundation
import UIKit

/// 文档附件：只存文件名与正文，不存原始文件。
/// 正文上限由 StudyFile 控制在 12,000 字，切成若干段发送。
struct DocAttachment: Codable, Hashable {
    var name: String
    var text: String
    /// 当前发出去的是第几段（1 起），segments 是总段数
    var segment: Int = 1
    var segments: Int = 1

    var charCount: Int { text.count }
    var segmentLabel: String { segments > 1 ? "第 \(segment)/\(segments) 段" : "" }
}

struct ChatMessage: Identifiable, Codable {
    enum Role: String, Codable { case user, assistant }
    let id: UUID
    let role: Role
    var text: String
    /// 服务端命中的学长经验条数（来自响应头 x-waymuse-kb）
    var kbCount: Int?
    /// 参考方向标签（来自 x-waymuse-kb-tags）
    var kbTags: [String]?
    /// 文档附件（渲染成卡片，不把正文铺在气泡里）
    var doc: DocAttachment?

    init(
        role: Role,
        text: String,
        kbCount: Int? = nil,
        kbTags: [String]? = nil,
        doc: DocAttachment? = nil
    ) {
        id = UUID()
        self.role = role
        self.text = text
        self.kbCount = kbCount
        self.kbTags = kbTags
        self.doc = doc
    }
}
