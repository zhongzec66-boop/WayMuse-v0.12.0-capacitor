import SwiftUI

/// 聊天流式的显示阶段：只描述「界面现在该显示什么」，
/// 不参与网络请求、结构化解析和会话保存——那三件事始终以完整正文为准。
enum ChatPhase: Equatable {
    /// 没有进行中的回复
    case idle
    /// 已发出，还没等到首段正文
    case waiting
    /// 正在接收网络流
    case receiving
    /// 网络已结束（收到 [DONE]），仍在逐字显示剩余文字
    case draining
    /// 全部显示完毕
    case done
    /// 失败（错误文案与重试入口由 ChatView 负责展示）
    case failed
}

/// 逐字显示的全部参数集中在这里，调速度只改这一个地方。
enum RevealConfig {
    /// 中文基准速度：每秒 30 字
    static let charsPerSecond: Double = 30
    /// 积压较多时的加速档
    static let burstCharsPerSecond: Double = 120
    /// 积压超过这个字数就切到加速档
    static let burstThreshold: Int = 60
    /// 显示循环的步长（毫秒）
    static let tickMilliseconds: Int = 33
    /// 积压超过这个字数时，露出「立即显示全部」
    static let showJumpButtonAt: Int = 40
}

/// 等待动画：三个依次轻轻亮起的小圆点 + 文案。
/// 遵循系统「减弱动态效果」：开启后不再闪动，只留一行静态状态。
struct WaitingBubble: View {
    let text: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    var body: some View {
        HStack(spacing: 8) {
            if reduceMotion {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .fill(Color.secondary)
                            .frame(width: 6, height: 6)
                            .opacity(pulsing ? 0.9 : 0.22)
                            .animation(
                                .easeInOut(duration: 0.55)
                                    .repeatForever(autoreverses: true)
                                    .delay(Double(index) * 0.18),
                                value: pulsing
                            )
                    }
                }
                .frame(height: 10)
            }

            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .onAppear {
            guard !reduceMotion else { return }
            pulsing = true
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
    }
}
