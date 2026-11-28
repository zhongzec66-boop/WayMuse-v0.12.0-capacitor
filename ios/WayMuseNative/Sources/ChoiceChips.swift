import SwiftUI

/// 自动换行的横向布局（需要 iOS 16+）。
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, used: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil))
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            used = max(used, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: used, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: size.width, height: size.height))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// 助手给出的选择题：小气泡，点一下把该选项当作用户的回答发出去。
struct ChoiceChips: View {
    let choices: [String]
    let onPick: (String) -> Void
    private let brand = Color(red: 3.0 / 255, green: 111.0 / 255, blue: 59.0 / 255)

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                Button { onPick(choice) } label: {
                    Text(choice)
                        .font(.system(size: 14.5))
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(brand)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(brand.opacity(0.10), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(brand.opacity(0.28), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
