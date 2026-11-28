import SwiftUI

/// A declarative plot. Replies provide coordinates, never executable expressions.
struct LearningPlot: Decodable {
    struct Point: Decodable { let x: Double; let y: Double; let label: String? }
    let title: String
    let lines: [[Point]]
    var points: [Point] { lines.flatMap { $0 } }
    static func extract(_ reply: String) -> LearningPlot? {
        guard let start = reply.range(of: "<plot>"), let end = reply.range(of: "</plot>", range: start.upperBound..<reply.endIndex) else { return nil }
        let raw = reply[start.upperBound..<end.lowerBound]
        guard raw.utf8.count <= 64_000, let value = try? JSONDecoder().decode(Self.self, from: Data(raw.utf8)), !value.points.isEmpty, value.points.count <= 600,
              value.points.allSatisfy({ abs($0.x) <= 1e8 && abs($0.y) <= 1e8 }) else { return nil }
        return value
    }
}

struct LearningPlotView: View {
    let plot: LearningPlot
    @State private var zoom = 1.0
    var body: some View {
        VStack(alignment: .leading) {
            Text(plot.title).font(.headline)
            Canvas { context, size in
                let points = plot.points
                let xs = points.map(\.x), ys = points.map(\.y)
                let left = min(xs.min() ?? 0, 0), right = max(xs.max() ?? 1, 0)
                let low = min(ys.min() ?? 0, 0), high = max(ys.max() ?? 1, 0)
                let scale = min((size.width-36)/max(1,right-left), (size.height-36)/max(1,high-low)) * zoom
                func position(_ x: Double, _ y: Double) -> CGPoint {
                    CGPoint(x: size.width/2 + (x-(left+right)/2)*scale, y: size.height/2 - (y-(low+high)/2)*scale)
                }
                let origin = position(0,0)
                var axes = Path()
                axes.move(to: CGPoint(x: 0,y: origin.y)); axes.addLine(to: CGPoint(x: size.width,y: origin.y))
                axes.move(to: CGPoint(x: origin.x,y: 0)); axes.addLine(to: CGPoint(x: origin.x,y: size.height))
                context.stroke(axes, with: .color(.secondary.opacity(0.5)), lineWidth: 1)
                for (index,line) in plot.lines.enumerated() {
                    var path = Path()
                    for (i,p) in line.enumerated() {
                        let pos = position(p.x,p.y)
                        if i == 0 { path.move(to: pos) } else { path.addLine(to: pos) }
                        if let label = p.label { context.draw(Text(String(label.prefix(12))).font(.caption), at: CGPoint(x: pos.x,y: pos.y-8)) }
                    }
                    context.stroke(path, with: .color([Color.green,.blue,.orange][index % 3]), lineWidth: 2)
                }
            }.frame(height: 220).clipped()
            Slider(value: $zoom, in: 0.7...2).accessibilityLabel("图形缩放")
        }.padding(12)
    }
}
