import SwiftUI

/// 隐私与数据说明页（原生版）。
///
/// 内容照 `src/pages/PrivacyPage.tsx` 移植，并按原生实现校正过：
/// - 本机存的是 UserDefaults（称呼、开关、学业资料）+ Documents 下的 JSON（课程/任务/记忆/日记）
/// - 账号令牌在 Keychain（SecureAccount）
/// - 健康模块当前未启用（entitlement 未接），所以不宣称已读取健康数据
/// - 学习搜索开启时会直接请求 zh.wikipedia.org
struct PrivacyPage: View {
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(short) (\(build))"
    }

    private struct Block: Identifiable {
        let id = UUID()
        let symbol: String
        let title: String
        let body: String
    }

    private var blocks: [Block] {
        [
            Block(symbol: "internaldrive",
                  title: "数据保存在何处",
                  body: "称呼、助理头像、学业资料、课程、任务、记忆和日记都只保存在这台设备上：偏好类信息在系统偏好存储里，课程/任务/记忆/日记在 App 沙盒内的 JSON 文件里。没有云端副本。"),
            Block(symbol: "key.fill",
                  title: "账号与令牌",
                  body: "登录令牌保存在系统钥匙串（Keychain）中，用于向 WayMuse 服务端证明身份。你可以在设置里重新登录，卸载 App 会一并清除。"),
            Block(symbol: "graduationcap",
                  title: "头像与学业档案",
                  body: "助理头像由你主动选择，裁成 256px 后只存本机。学校、专业、年级只存本机；只有你打开「允许聊天参考课表、待办和记忆」时，这些内容才会作为上下文随消息发送。"),
            Block(symbol: "mic",
                  title: "文件、图片与录音",
                  body: "导入的文件只在本机读出文字用于本次消息，原文不落盘、不上传。语音输入与通话需要麦克风与语音识别权限，音频用于当次识别与合成，不会作为录音长期保存在本机。"),
            Block(symbol: "sparkles",
                  title: "聊天会经过 WayMuse 的服务器",
                  body: "模型由 WayMuse 统一提供，你不需要填写任何 API Key。你发送的消息、随消息带入的本机资料（课表、待办、记忆）以及图片会经 WayMuse 服务器转发给模型服务，仅用于生成这次回复。服务器按账号记录 token 用量用于配额，聊天正文保存在这台设备上。"),
            Block(symbol: "magnifyingglass",
                  title: "学习搜索",
                  body: "在聊天里开启搜索时，App 会把你的查询发给维基百科（zh.wikipedia.org）并取回摘要与链接。除此之外没有第三方数据接收方。"),
            Block(symbol: "heart.text.square",
                  title: "健康数据",
                  body: "当前版本未启用健康数据读取。若将来启用，会在使用前单独请求授权，只在本机读取步数、静息心率与睡眠，用于展示，不上传服务端。"),
            Block(symbol: "cloud.off",
                  title: "默认没有连接什么",
                  body: "没有广告 SDK，没有行为分析 SDK，没有第三方登录。除了你主动使用的聊天与学习搜索，没有其他外部数据接收方。"),
            Block(symbol: "shield.checkerboard",
                  title: "你的控制",
                  body: "你可以随时在计划页删除任务、在记忆页删除记忆与日记、在设置里更换或清除头像。卸载 App 会删除本机全部数据并回到首次进入。"),
            Block(symbol: "trash",
                  title: "未来接入服务时",
                  body: "如果以后接入云端同步、日历、健康或正式 AI 服务，我们会在上线前更新这份说明，并在读取新数据前重新征求你的授权。")
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "shield.checkerboard")
                            .font(.system(size: 26))
                            .foregroundStyle(wayGreen)
                        Text("资料默认保存在本机。外部连接需要你主动开启。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(blocks) { block in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Image(systemName: block.symbol)
                                    .foregroundStyle(wayGreen)
                                Text(block.title).font(.headline)
                            }
                            Text(block.body)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("联系开发者").font(.headline)
                        Text("上架后可通过 App Store 产品页的「App 支持」链接联系开发者。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Text("最后更新：2026-11-30 · 版本 \(version)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(wayPaper)
            .navigationTitle("隐私与数据")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } } }
        }
    }
}
