import SwiftUI

/// 首次进入的三步引导（原生版）。
///
/// 相对 web 的 7 步做了收敛：原生首版只需要「知道这是什么 → 填学业资料（可跳过）→ 起个称呼」。
/// 完成后写 `onboardingDone`，之后不再出现；资料字段与设置页共用同一批 AppStorage 键。
struct OnboardingView: View {
    @EnvironmentObject private var session: ChatSession
    @Environment(\.dismiss) private var dismiss

    @AppStorage("onboardingDone") private var onboardingDone = false
    @AppStorage("studentSchool") private var school = ""
    @AppStorage("studentMajor") private var major = ""
    @AppStorage("studentYear") private var year = ""

    @State private var step = 0
    @State private var callName = ""

    private let total = 3

    var body: some View {
        VStack(spacing: 0) {
            header

            TabView(selection: $step) {
                welcome.tag(0)
                studentInfo.tag(1)
                naming.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.easeInOut, value: step)

            footer
        }
        .background(wayPaper.ignoresSafeArea())
    }

    private var header: some View {
        HStack(spacing: 12) {
            if step > 0 {
                Button { step -= 1 } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("上一步")
            } else {
                Color.clear.frame(width: 20)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.16))
                    Capsule().fill(wayGreen)
                        .frame(width: geo.size.width * CGFloat(step + 1) / CGFloat(total))
                }
            }
            .frame(height: 4)
            Button("跳过") { finish(skip: true) }
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }

    private var welcome: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            Image(systemName: "graduationcap.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(wayGreen)
            Text("WayMuse").font(.largeTitle.weight(.bold))
            Text("会记住你学业节奏的学习搭子")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text("不用注册，资料只存在这台手机上。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer(minLength: 0)
        }
    }

    private var studentInfo: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("学业情况").font(.title2.weight(.semibold))
                Text("选填，只存在本机。填了之后今日简报和课表会更贴合你。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                field("学校", text: $school, placeholder: "例如：江南大学")
                field("专业", text: $major, placeholder: "例如：计算机科学与技术")
                field("年级", text: $year, placeholder: "例如：大二")
            }
            .padding(20)
        }
    }

    private var naming: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("怎么称呼你").font(.title2.weight(.semibold))
                Text("助理会用这个称呼跟你说话。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                field("称呼", text: $callName, placeholder: "例如：小陈")

                VStack(alignment: .leading, spacing: 8) {
                    Label("资料保存在本机", systemImage: "internaldrive")
                    Label("聊天会经过 WayMuse 服务器，聊天正文留在本机", systemImage: "sparkles")
                    Label("没有广告与行为分析 SDK", systemImage: "cloud.off")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 6)
            }
            .padding(20)
        }
    }

    private var footer: some View {
        Button {
            if step == total - 1 { finish(skip: false) } else { step += 1 }
        } label: {
            Text(step == total - 1 ? "开始使用" : "继续")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(wayGreen, in: Capsule())
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote).foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.never)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func finish(skip: Bool) {
        if !skip {
            let name = callName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty { session.displayName = name }
        }
        onboardingDone = true
        dismiss()
    }
}
